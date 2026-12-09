//
//  LabelStore.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  Persistence and editor state:
//   • LabelStore: the print history, one .ptlabel file per label in
//     ~/Library/Application Support/PT-1230PC Suite/History
//   • EditorModel: the label being edited, plus New / Open / Save handling
//
//  .ptlabel files are pretty-printed JSON containing a SavedLabel.
//

import AppKit
import CryptoKit
import UniformTypeIdentifiers

/// Print history: every printed label is kept as a .ptlabel file in
/// ~/Library/Application Support/PT-1230PC Suite/History, newest first.
final class LabelStore: ObservableObject {
    @Published var history: [SavedLabel] = []

    /// Oldest entries beyond this are deleted.
    static let maxEntries = 500
    /// Folder holding one .ptlabel file per history entry.
    let directory: URL

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let appFolder = base.appendingPathComponent("PT-1230PC Suite", isDirectory: true)
        directory = appFolder.appendingPathComponent("History", isDirectory: true)

        // One-time move of history saved by earlier builds, which used the folder "PTouchLabeler".
        let legacy = base.appendingPathComponent("PTouchLabeler/History", isDirectory: true)
        if !fm.fileExists(atPath: directory.path), fm.fileExists(atPath: legacy.path) {
            try? fm.createDirectory(at: appFolder, withIntermediateDirectories: true)
            try? fm.moveItem(at: legacy, to: directory)
            // Remove the old "PTouchLabeler" folder only if nothing else is left in it.
            let oldFolder = legacy.deletingLastPathComponent()
            if let rest = try? fm.contentsOfDirectory(atPath: oldFolder.path),
               rest.allSatisfy({ $0 == ".DS_Store" }) {
                try? fm.removeItem(at: oldFolder)
            }
        }

        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        reload()
    }

    // MARK: Encoding

    /// Encoder for files on disk: readable, with stable key order and ISO 8601 dates.
    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Identifies identical designs so reprinting a label updates its entry instead of duplicating it.
    static func fingerprint(_ design: LabelDesign) -> String {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        guard let data = try? e.encode(design) else { return UUID().uuidString }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    // MARK: History

    /// Reads every history file, skipping any that can't be decoded, newest first.
    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        let dec = Self.decoder()
        history = files
            .filter { $0.pathExtension == "ptlabel" }
            .compactMap { url in (try? Data(contentsOf: url)).flatMap { try? dec.decode(SavedLabel.self, from: $0) } }
            .sorted { ($0.lastPrinted ?? $0.created) > ($1.lastPrinted ?? $1.created) }
    }

    /// Called after a successful print. Updates the matching entry (moving it to the top)
    /// or adds a new one, then trims the history to `maxEntries`.
    func recordPrint(_ design: LabelDesign, copies: Int) {
        let fp = Self.fingerprint(design)
        var entry: SavedLabel
        if let i = history.firstIndex(where: { $0.fingerprint == fp }) {
            entry = history.remove(at: i)
        } else {
            entry = SavedLabel(fingerprint: fp, design: design)
        }
        entry.lastPrinted = Date()
        entry.printCount += copies
        history.insert(entry, at: 0)
        write(entry)

        while history.count > Self.maxEntries, let old = history.popLast() {
            try? FileManager.default.removeItem(at: fileURL(for: old))
        }
    }

    /// Removes one entry and its file.
    func delete(_ entry: SavedLabel) {
        history.removeAll { $0.id == entry.id }
        try? FileManager.default.removeItem(at: fileURL(for: entry))
    }

    /// Removes every history entry. Label files saved elsewhere are not touched.
    func clearHistory() {
        for e in history { try? FileManager.default.removeItem(at: fileURL(for: e)) }
        history = []
    }

    private func fileURL(for entry: SavedLabel) -> URL {
        directory.appendingPathComponent(entry.id.uuidString).appendingPathExtension("ptlabel")
    }

    private func write(_ entry: SavedLabel) {
        if let data = try? Self.encoder().encode(entry) {
            try? data.write(to: fileURL(for: entry), options: .atomic)
        }
    }

    // MARK: Label files

    /// Writes a label to a user-chosen .ptlabel file.
    static func save(_ design: LabelDesign, to url: URL) throws {
        let entry = SavedLabel(fingerprint: fingerprint(design), design: design)
        try encoder().encode(entry).write(to: url, options: .atomic)
    }

    /// Reads a .ptlabel file. Also accepts a bare LabelDesign JSON.
    static func open(_ url: URL) throws -> LabelDesign {
        let data = try Data(contentsOf: url)
        let dec = decoder()
        if let entry = try? dec.decode(SavedLabel.self, from: data) { return entry.design }
        return try dec.decode(LabelDesign.self, from: data)
    }
}

/// Holds the editor's state. (Used instead of @State so the app builds with the
/// Command Line Tools alone; newer SDKs implement @State as a macro that only ships with Xcode.)
final class EditorModel: ObservableObject {
    @Published var design = LabelDesign()
    @Published var copies = 1
    @Published var showImporter = false
    @Published var showHistory = false
    @Published var errorMessage: String?
    /// The .ptlabel file the current label was opened from or saved to.
    @Published var fileURL: URL?

    /// Starts a blank label (⌘N).
    func newLabel() {
        let tape = design.tapeMM          // keep the loaded tape width
        design = LabelDesign()
        design.tapeMM = tape
        fileURL = nil
    }

    /// Loads a saved design. The tape width follows the printer if one is connected.
    func load(_ d: LabelDesign, from url: URL? = nil, currentTapeMM: Int?) {
        design = d
        if let t = currentTapeMM { design.tapeMM = t }
        fileURL = url
        showHistory = false
    }

    /// Shows an Open panel and loads the chosen label (⌘O).
    func openWithPanel(currentTapeMM: Int?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.ptLabel, .json]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a saved label"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            load(try LabelStore.open(url), from: url, currentTapeMM: currentTapeMM)
        } catch {
            errorMessage = "Couldn't open “\(url.lastPathComponent)”: \(error.localizedDescription)"
        }
    }

    /// Saves to the current file (⌘S), or asks for a location if there isn't one or
    /// `asNew` is true (⌘⇧S).
    func save(asNew: Bool) {
        if !asNew, let url = fileURL {
            write(to: url)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.ptLabel]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Self.safeFileName(design.title) + ".ptlabel"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        write(to: url)
    }

    private func write(to url: URL) {
        do {
            try LabelStore.save(design, to: url)
            fileURL = url
        } catch {
            errorMessage = "Couldn't save the label: \(error.localizedDescription)"
        }
    }

    /// Turns a label title into a usable default file name.
    private static func safeFileName(_ s: String) -> String {
        let cleaned = s.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return String(cleaned.prefix(60)).isEmpty ? "Label" : String(cleaned.prefix(60))
    }
}
