//
//  LabelDesign.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  The label model (everything the user can set) and how it is saved.
//  Labels are stored as JSON with the image embedded as base64 PNG, in `.ptlabel`
//  files and in the print history. Decoding is tolerant: fields missing from older
//  files keep their defaults, so new options can be added without breaking old labels.
//

import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Horizontal alignment of a text line (or of the image) within the content area.
enum TextAlignmentOption: String, CaseIterable, Identifiable, Codable {
    case left = "Left", center = "Center", right = "Right"
    var id: String { rawValue }
    /// SF Symbol shown in the alignment pickers.
    var symbol: String {
        switch self {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }
}

/// Border drawn around the whole label.
enum FrameStyle: String, CaseIterable, Identifiable, Codable {
    case none = "None", square = "Square", rounded = "Rounded"
    var id: String { rawValue }
}

/// Whether the label shows text or an imported image.
enum ContentMode: String, CaseIterable, Identifiable, Codable {
    case text = "Text", image = "Image"
    var id: String { rawValue }
}

/// Everything needed to reproduce a label. Saved as JSON (the image is embedded as PNG).
struct LabelDesign {
    var mode: ContentMode = .text
    /// Label text; newlines separate lines.
    var text: String = "Hello"
    var fontFamily: String = "Helvetica Neue"
    var bold = true
    var italic = false
    /// When true, the font size is chosen to fill the tape height and `fontSize` is ignored.
    var autoSize = true
    /// Manual font size in points (1 pt = 1 printer dot).
    var fontSize: Double = 40
    /// Default alignment, used for any line without its own setting (and for images).
    var alignment: TextAlignmentOption = .center
    /// Per-line alignment overrides; index = line number.
    var lineAlignments: [TextAlignmentOption] = []
    /// Image for image mode (already downscaled on import). Saved as PNG.
    var image: CGImage?
    /// File name of the imported image, for display and history titles.
    var imageName: String?
    /// Tape width the label is laid out for, as the printer reports it (4 = 3.5 mm).
    var tapeMM: Int = 12
    /// Blank space at each end of the label, inside any fixed length.
    var marginMM: Double = 2
    /// Print white on black.
    var invert = false

    // Frame
    var frameStyle: FrameStyle = .none
    var frameThickness: Int = 2      // dots (1 dot ≈ 0.14 mm)
    var frameGap: Int = 3            // dots between frame and content

    // Fixed length
    var fixedLength = false
    /// Total printed length when `fixedLength` is on. Content is shrunk to fit.
    var lengthMM: Double = 50

    // MARK: Lines & alignment

    /// The text split into lines (always at least one).
    var lines: [String] {
        let l = text.components(separatedBy: .newlines)
        return l.isEmpty ? [""] : l
    }

    /// Alignment for line `i`: its own setting if it has one, otherwise the default.
    func alignment(forLine i: Int) -> TextAlignmentOption {
        i < lineAlignments.count ? lineAlignments[i] : alignment
    }

    /// Sets line `i`'s alignment, filling in the default for any earlier lines without one.
    mutating func setAlignment(_ a: TextAlignmentOption, forLine i: Int) {
        while lineAlignments.count <= i { lineAlignments.append(alignment) }
        lineAlignments[i] = a
    }

    /// Sets every line (and the default) to one alignment.
    mutating func setAllAlignments(_ a: TextAlignmentOption) {
        alignment = a
        lineAlignments = []
    }

    /// True when the lines don't all share the default alignment.
    var hasMixedAlignment: Bool {
        (0..<lines.count).contains { alignment(forLine: $0) != alignment }
    }

    /// A short name for lists: the first non-empty line of text, or the image's file name.
    var title: String {
        switch mode {
        case .text:
            let first = lines.map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
            return first ?? "(empty label)"
        case .image:
            return imageName ?? "Image label"
        }
    }
}

// MARK: - Saving

extension LabelDesign: Codable {
    enum CodingKeys: String, CodingKey {
        case mode, text, fontFamily, bold, italic, autoSize, fontSize, alignment, lineAlignments
        case imagePNG, imageName, tapeMM, marginMM, invert
        case frameStyle, frameThickness, frameGap, fixedLength, lengthMM
    }

    /// Tolerant decoding: any missing or unreadable field keeps its default,
    /// so label files keep opening as new options are added.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        mode = value(.mode, mode)
        text = value(.text, text)
        fontFamily = value(.fontFamily, fontFamily)
        bold = value(.bold, bold)
        italic = value(.italic, italic)
        autoSize = value(.autoSize, autoSize)
        fontSize = value(.fontSize, fontSize)
        alignment = value(.alignment, alignment)
        lineAlignments = value(.lineAlignments, lineAlignments)
        imageName = value(.imageName, imageName)
        tapeMM = value(.tapeMM, tapeMM)
        marginMM = value(.marginMM, marginMM)
        invert = value(.invert, invert)
        frameStyle = value(.frameStyle, frameStyle)
        frameThickness = value(.frameThickness, frameThickness)
        frameGap = value(.frameGap, frameGap)
        fixedLength = value(.fixedLength, fixedLength)
        lengthMM = value(.lengthMM, lengthMM)
        if let png = try? c.decodeIfPresent(Data.self, forKey: .imagePNG) {
            image = Self.decodePNG(png)
        }
    }

    /// Writes every field. The image is only written in image mode, so text labels stay small.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(text, forKey: .text)
        try c.encode(fontFamily, forKey: .fontFamily)
        try c.encode(bold, forKey: .bold)
        try c.encode(italic, forKey: .italic)
        try c.encode(autoSize, forKey: .autoSize)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(alignment, forKey: .alignment)
        try c.encode(lineAlignments, forKey: .lineAlignments)
        try c.encodeIfPresent(imageName, forKey: .imageName)
        try c.encode(tapeMM, forKey: .tapeMM)
        try c.encode(marginMM, forKey: .marginMM)
        try c.encode(invert, forKey: .invert)
        try c.encode(frameStyle, forKey: .frameStyle)
        try c.encode(frameThickness, forKey: .frameThickness)
        try c.encode(frameGap, forKey: .frameGap)
        try c.encode(fixedLength, forKey: .fixedLength)
        try c.encode(lengthMM, forKey: .lengthMM)
        if mode == .image, let image, let png = Self.encodePNG(image) {
            try c.encode(png, forKey: .imagePNG)
        }
    }

    /// PNG data for an image, for saving.
    static func encodePNG(_ img: CGImage) -> Data? {
        NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])
    }

    /// Image from saved PNG (or any format ImageIO reads).
    static func decodePNG(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }
}

/// A label kept in the print history or a .ptlabel file.
struct SavedLabel: Codable, Identifiable {
    var id = UUID()
    var created = Date()
    /// Most recent successful print (nil for labels saved but never printed).
    var lastPrinted: Date?
    /// Total copies printed from history.
    var printCount = 0
    /// SHA-256 of the design's JSON, used to spot reprints of the same label.
    var fingerprint = ""
    var design: LabelDesign
}

extension UTType {
    /// PT-1230PC Suite label file (.ptlabel, JSON inside).
    static let ptLabel = UTType(filenameExtension: "ptlabel", conformingTo: .json) ?? .json
}
