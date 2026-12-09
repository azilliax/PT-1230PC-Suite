//
//  HistoryView.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  The Print History sheet (⌘Y): every label printed so far, newest first, with a
//  thumbnail rendered from the saved design. Search, reuse (Use / double-click),
//  remove one entry, or clear all.
//

import SwiftUI
import AppKit

/// Sheet listing previously printed labels, with search, reuse and delete.
struct HistoryView: View {
    @EnvironmentObject private var store: LabelStore
    @EnvironmentObject private var editor: EditorModel
    @EnvironmentObject private var printer: PrinterManager

    @StateObject private var search = SearchText()
    @StateObject private var confirm = ConfirmFlag()

    /// History entries whose text or image name contains the search text.
    private var filtered: [SavedLabel] {
        let q = search.text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.history }
        return store.history.filter {
            $0.design.text.lowercased().contains(q) || ($0.design.imageName ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Print History").font(.title2.bold())
                Spacer()
                TextField("Search", text: $search.text)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
            }
            .padding(14)
            Divider()

            if filtered.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "clock.arrow.circlepath").font(.largeTitle).foregroundStyle(.secondary)
                    Text(store.history.isEmpty ? "Labels you print will appear here." : "No labels match your search.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(filtered) { entry in
                            HistoryRow(entry: entry,
                                       onOpen: { open(entry) },
                                       onDelete: { store.delete(entry) })
                            Divider()
                        }
                    }
                }
            }

            Divider()
            HStack {
                Button("Clear History…", role: .destructive) { confirm.isOn = true }
                    .disabled(store.history.isEmpty)
                Spacer()
                Text("\(store.history.count) saved label\(store.history.count == 1 ? "" : "s")")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Done") { editor.showHistory = false }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .frame(minWidth: 640, idealWidth: 720, minHeight: 440, idealHeight: 560)
        .confirmationDialog("Delete all saved labels from the history?", isPresented: $confirm.isOn) {
            Button("Delete All", role: .destructive) { store.clearHistory() }
        } message: {
            Text("Label files you saved yourself with Save are not affected.")
        }
    }

    /// Loads the entry into the editor (laid out for the currently loaded tape) and closes the sheet.
    private func open(_ entry: SavedLabel) {
        editor.load(entry.design, currentTapeMM: printer.status?.mediaWidthMM)
    }
}

/// One history entry: thumbnail, title, details, and its buttons.
private struct HistoryRow: View {
    let entry: SavedLabel
    let onOpen: () -> Void
    let onDelete: () -> Void

    private static let dateFormat: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    var body: some View {
        let bmp = LabelRenderer.render(entry.design)
        HStack(spacing: 14) {
            // Thumbnail, scaled to fit a fixed box.
            ZStack {
                if let cg = bmp.cgImage() {
                    let scale = min(260 / CGFloat(max(bmp.width, 1)), 44 / CGFloat(max(bmp.height, 1)))
                    Image(decorative: cg, scale: 1)
                        .interpolation(.medium)
                        .resizable()
                        .frame(width: CGFloat(bmp.width) * scale, height: CGFloat(bmp.height) * scale)
                        .background(Color.white)
                        .overlay(Rectangle().stroke(Color.gray.opacity(0.4)))
                }
            }
            .frame(width: 264, height: 50, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.design.title).font(.body.weight(.medium)).lineLimit(1)
                Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button("Use", action: onOpen).buttonStyle(.borderedProminent)
            Button(action: onDelete) { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .help("Remove from history")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onOpen)
    }

    /// "8 Dec 2026, 14:05 · 12 mm · printed 3×"
    private var details: String {
        var parts: [String] = []
        if let d = entry.lastPrinted { parts.append(Self.dateFormat.string(from: d)) }
        parts.append(PT1230PC.tapeName(entry.design.tapeMM))
        parts.append(entry.printCount == 1 ? "printed once" : "printed \(entry.printCount)×")
        return parts.joined(separator: " · ")
    }
}

// Small observable holders (avoids @State, which needs Xcode's macro plugin on newer SDKs).
final class SearchText: ObservableObject { @Published var text = "" }
final class ConfirmFlag: ObservableObject { @Published var isOn = false }
