//
//  ContentView.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  The main window: printer status bar and toolbar at the top, the label editor
//  (a grouped Form) on the left, and the live preview with the Print button on the right.
//

import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// The main window.
struct ContentView: View {
    @EnvironmentObject private var printer: PrinterManager
    @EnvironmentObject private var editor: EditorModel
    @EnvironmentObject private var store: LabelStore
    /// Opens the Help window from the toolbar button.
    @Environment(\.openWindow) private var openWindow

    /// Every font family installed on this Mac, for the Font menu.
    private let fontFamilies = NSFontManager.shared.availableFontFamilies.sorted()
    /// Tape widths the PT-1230PC takes, as the printer reports them (4 = 3.5 mm).
    private let tapeOptions = [4, 6, 9, 12]

    /// The label as it will print. Re-rendered whenever the design changes.
    private var bitmap: LabelBitmap { LabelRenderer.render(editor.design) }

    var body: some View {
        VStack(spacing: 0) {
            statusBar
            Divider()
            HStack(alignment: .top, spacing: 0) {
                Form { contentSection; layoutSection; frameSection }
                    .formStyle(.grouped)
                    .frame(width: 330)
                Divider()
                previewPane
            }
        }
        // Image mode: pick a file, shrink it to a sensible size, and keep its name for display.
        .fileImporter(isPresented: $editor.showImporter, allowedContentTypes: [.image]) { result in
            if case .success(let url) = result, let ns = NSImage(contentsOf: url),
               let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                editor.design.image = LabelRenderer.downscaled(cg)
                editor.design.imageName = url.lastPathComponent
            }
        }
        // Follow the tape that's actually loaded, so the preview matches what will print.
        .onReceive(printer.$state) { state in
            if case .ready(let s) = state, PT1230PC.printableDots[s.mediaWidthMM] != nil, editor.design.tapeMM != s.mediaWidthMM {
                editor.design.tapeMM = s.mediaWidthMM
            }
        }
        .navigationTitle(editor.fileURL?.deletingPathExtension().lastPathComponent ?? "PT-1230PC Suite")
        .sheet(isPresented: $editor.showHistory) {
            HistoryView()
                .environmentObject(store)
                .environmentObject(editor)
                .environmentObject(printer)
        }
        .alert("PT-1230PC Suite", isPresented: Binding(get: { printer.alertMessage != nil },
                                               set: { if !$0 { printer.alertMessage = nil } })) {
            Button("OK") { printer.alertMessage = nil }
        } message: {
            Text(printer.alertMessage ?? "")
        }
    }

    // MARK: Status

    /// Printer status (coloured dot, title, detail line) and the toolbar buttons.
    private var statusBar: some View {
        HStack(spacing: 10) {
            Circle().fill(statusColor).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle).font(.headline)
                if let detail = statusDetail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button { editor.newLabel() } label: { Label("New", systemImage: "doc") }
                .help("New label (⌘N)")
            Button { editor.openWithPanel(currentTapeMM: printer.status?.mediaWidthMM) } label: {
                Label("Open", systemImage: "folder")
            }
            .help("Open a saved label file (⌘O)")
            Button { editor.save(asNew: false) } label: { Label("Save", systemImage: "square.and.arrow.down") }
                .help("Save this label to a file (⌘S)")
            Button { editor.showHistory = true } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                .help("Previously printed labels (⌘Y)")
            Button { openWindow(id: HelpView.windowID) } label: { Label("Help", systemImage: "questionmark.circle") }
                .help("PT-1230PC Suite Help (⌘?)")
            Divider().frame(height: 20)
            Button { printer.refresh() } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .disabled(printer.isPrinting)
                .help("Re-check the printer")
        }
        .labelStyle(.iconOnly)
        .padding(12)
        .alert("PT-1230PC Suite", isPresented: Binding(get: { editor.errorMessage != nil },
                                                       set: { if !$0 { editor.errorMessage = nil } })) {
            Button("OK") { editor.errorMessage = nil }
        } message: {
            Text(editor.errorMessage ?? "")
        }
    }

    /// Green = ready, blue = printing, orange = needs attention, red = not usable.
    private var statusColor: Color {
        switch printer.state {
        case .ready(let s): return s.blockingErrors.isEmpty ? .green : .orange
        case .printing: return .blue
        case .searching: return .gray
        case .pliteMode: return .orange
        case .notFound, .error: return .red
        }
    }

    private var statusTitle: String {
        switch printer.state {
        case .searching: return "Looking for PT-1230PC…"
        case .notFound: return "PT-1230PC not connected"
        case .pliteMode: return "Printer is in Editor Lite (EL) mode"
        case .ready(let s): return s.blockingErrors.first ?? "PT-1230PC ready"
        case .printing(let msg): return msg
        case .error: return "Printer problem"
        }
    }

    private var statusDetail: String? {
        switch printer.state {
        case .notFound: return "Connect it by USB and turn it on, with the mode switch set to E."
        case .pliteMode: return "Turn the printer off, move the switch on the back from EL to E, and turn it back on."
        case .ready(let s): return ([s.mediaDescription] + s.warnings).joined(separator: " · ")
        case .error(let msg): return msg
        default: return nil
        }
    }

    // MARK: Editor

    /// Text or image content, font and alignment.
    private var contentSection: some View {
        Section("Content") {
            Picker("Type", selection: $editor.design.mode) {
                ForEach(ContentMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            if editor.design.mode == .text {
                TextEditor(text: $editor.design.text)
                    .font(.system(size: 14))
                    .frame(height: 64)
                Picker("Font", selection: $editor.design.fontFamily) {
                    ForEach(fontFamilies, id: \.self) { Text($0).tag($0) }
                }
                HStack {
                    Toggle("Bold", isOn: $editor.design.bold)
                    Toggle("Italic", isOn: $editor.design.italic)
                }
                alignmentControls
                Toggle("Fit text to tape height", isOn: $editor.design.autoSize)
                if !editor.design.autoSize {
                    HStack {
                        Slider(value: $editor.design.fontSize, in: 6...120)
                        Text("\(Int(editor.design.fontSize)) pt").monospacedDigit().frame(width: 48, alignment: .trailing)
                    }
                }
            } else {
                HStack {
                    Button("Choose Image…") { editor.showImporter = true }
                    Text(editor.design.imageName ?? "No image").foregroundStyle(.secondary).lineLimit(1)
                }
                Picker("Align", selection: Binding(
                    get: { editor.design.alignment },
                    set: { editor.design.setAllAlignments($0) })) {
                    ForEach(TextAlignmentOption.allCases) { Image(systemName: $0.symbol).help($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("Images are scaled to the tape height and converted to black and white.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// One alignment control for all lines, plus a control per line when there are several.
    @ViewBuilder private var alignmentControls: some View {
        let lines = editor.design.lines
        Picker(lines.count > 1 ? "Align all" : "Align", selection: Binding(
            get: { editor.design.alignment },
            set: { editor.design.setAllAlignments($0) })) {
            ForEach(TextAlignmentOption.allCases) { Image(systemName: $0.symbol).help($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)

        if lines.count > 1 {
            ForEach(0..<lines.count, id: \.self) { i in
                HStack {
                    Text(lines[i].isEmpty ? "Line \(i + 1) (empty)" : lines[i])
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(lines[i].isEmpty ? HierarchicalShapeStyle.secondary : HierarchicalShapeStyle.primary)
                    Spacer(minLength: 8)
                    Picker("Line \(i + 1)", selection: Binding(
                        get: { editor.design.alignment(forLine: i) },
                        set: { editor.design.setAlignment($0, forLine: i) })) {
                        ForEach(TextAlignmentOption.allCases) { Image(systemName: $0.symbol).help($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                .font(.callout)
            }
        }
    }

    /// Tape width, fixed length, margins, inversion and copies.
    private var layoutSection: some View {
        Section("Tape & Layout") {
            Picker("Tape width", selection: $editor.design.tapeMM) {
                ForEach(tapeOptions, id: \.self) { Text(PT1230PC.tapeName($0)).tag($0) }
            }
            Toggle("Fixed label length", isOn: $editor.design.fixedLength)
            if editor.design.fixedLength {
                HStack {
                    Slider(value: $editor.design.lengthMM, in: 10...200, step: 1)
                    Stepper("", value: $editor.design.lengthMM, in: 10...200, step: 1).labelsHidden()
                    Text(String(format: "%.0f mm", editor.design.lengthMM)).monospacedDigit().frame(width: 56, alignment: .trailing)
                }
                Text("Content is shrunk to fit if it's too long for this length.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text("End margins")
                Slider(value: $editor.design.marginMM, in: 0...15, step: 0.5)
                Text(String(format: "%.1f mm", editor.design.marginMM)).monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            Toggle("Invert (white on black)", isOn: $editor.design.invert)
            Stepper("Copies: \(editor.copies)", value: $editor.copies, in: 1...20)
        }
    }

    /// Optional border around the label.
    private var frameSection: some View {
        Section("Frame") {
            Picker("Style", selection: $editor.design.frameStyle) {
                ForEach(FrameStyle.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            if editor.design.frameStyle != .none {
                Stepper("Line thickness: \(editor.design.frameThickness) dots (\(String(format: "%.2f", Double(editor.design.frameThickness) / PT1230PC.dpi * 25.4)) mm)",
                        value: $editor.design.frameThickness, in: 1...8)
                Stepper("Gap to content: \(editor.design.frameGap) dots", value: $editor.design.frameGap, in: 0...10)
            }
        }
    }

    // MARK: Preview

    /// The preview, scaled to fit the pane, plus the length readout and the Print button.
    private var previewPane: some View {
        let bmp = bitmap
        return VStack(alignment: .leading, spacing: 12) {
            Text("Preview").font(.headline)
            GeometryReader { geo in
                let pad: CGFloat = 10
                let maxW = max(geo.size.width - 2 * pad, 10)
                let maxH = max(geo.size.height - 2 * pad, 10)
                // Fit the whole label into the available space, never larger than 4 screen points per dot.
                let scale = min(maxW / CGFloat(max(bmp.width, 1)), maxH / CGFloat(max(bmp.height, 1)), 4)
                ZStack {
                    if let cg = bmp.cgImage() {
                        Image(decorative: cg, scale: 1)
                            .interpolation(scale >= 1 ? Image.Interpolation.none : Image.Interpolation.medium)
                            .resizable()
                            .frame(width: CGFloat(bmp.width) * scale, height: CGFloat(bmp.height) * scale)
                            .padding(.vertical, 4)
                            .background(Color.white)
                            .overlay(Rectangle().stroke(Color.gray.opacity(0.4)))
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .frame(minHeight: 80, maxHeight: 220)
            Text(String(format: "Label length ≈ %.0f mm (%d × %d dots at 180 dpi). The printer adds a fixed blank lead-in before each label.",
                        bmp.lengthMM, bmp.width, bmp.height))
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack {
                Spacer()
                Button {
                    // Capture the design now; it's recorded in the history only if printing succeeds.
                    let printed = editor.design
                    let copies = editor.copies
                    printer.print(bmp, copies: copies, designedForTapeMM: printed.tapeMM) {
                        store.recordPrint(printed, copies: copies)
                    }
                } label: {
                    Label(editor.copies > 1 ? "Print \(editor.copies) Labels" : "Print", systemImage: "printer")
                        .frame(minWidth: 110)
                }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .keyboardShortcut("p", modifiers: .command)
                .disabled(!canPrint)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Print needs a ready printer with no errors, and an image if in image mode.
    private var canPrint: Bool {
        guard case .ready(let s) = printer.state, s.blockingErrors.isEmpty else { return false }
        if editor.design.mode == .image && editor.design.image == nil { return false }
        return true
    }
}
