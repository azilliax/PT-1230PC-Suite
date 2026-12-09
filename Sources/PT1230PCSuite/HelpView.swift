//
//  HelpView.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  The Help window (Help → PT-1230PC Suite Help, ⌘?). Its content isn't written in code:
//  it comes from Resources/Help.md, which build-app.sh copies into the app bundle.
//  To change the help, edit that file and rebuild.
//
//  Help.md is plain Markdown. This file renders the subset it uses:
//    # / ## / ### headings, paragraphs, "- " bullets (indent 2 spaces to nest),
//    "1. " numbered items, | pipe | tables |, ``` code blocks ```, and --- rules,
//  with **bold**, *italic*, `code` and [links](url) inside any of them.
//  Level-2 headings (##) also form the contents list on the left.
//

import SwiftUI
import Foundation

// MARK: - Loading

enum HelpContent {
    /// The help text, from the first of these that exists:
    ///  1. Help.md inside the app bundle (the normal case; copied by build-app.sh)
    ///  2. Resources/Help.md in the source tree (when running with `swift run`, no bundle)
    static func load() -> String {
        if let url = Bundle.main.url(forResource: "Help", withExtension: "md"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            return text
        }
        // #filePath is this source file: Sources/PT1230PCSuite/HelpView.swift
        let sourceTree = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()      // PT1230PCSuite/
            .deletingLastPathComponent()      // Sources/
            .deletingLastPathComponent()      // project root
            .appendingPathComponent("Resources/Help.md")
        if let text = try? String(contentsOf: sourceTree, encoding: .utf8) {
            return text
        }
        return """
        # Help file missing

        The help text (Help.md) wasn't found in this copy of the app. \
        Rebuild the app with `./build-app.sh`, which copies `Resources/Help.md` into it.
        """
    }
}

// MARK: - Parsing

/// One displayable piece of the help document.
enum HelpBlock {
    case heading(level: Int, text: String)
    case paragraph(String)
    case bullet(String, indent: Int)
    case numbered(String, number: String)
    case table([[String]])              // first row is the header
    case code(String)
    case rule
}

enum HelpDocument {
    /// Splits Markdown text into blocks. Consecutive text lines join into one paragraph;
    /// a blank line ends a paragraph.
    static func parse(_ markdown: String) -> [HelpBlock] {
        var blocks: [HelpBlock] = []
        var paragraph: [String] = []
        var table: [[String]] = []
        var code: [String]? = nil        // non-nil while inside a ``` block

        func flushParagraph() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: " "))) }
            paragraph = []
        }
        func flushTable() {
            if !table.isEmpty { blocks.append(.table(table)) }
            table = []
        }

        for raw in markdown.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)

            // Code blocks are copied verbatim until the closing fence.
            if code != nil {
                if line.hasPrefix("```") {
                    blocks.append(.code((code ?? []).joined(separator: "\n")))
                    code = nil
                } else {
                    code?.append(raw)
                }
                continue
            }
            if line.hasPrefix("```") {
                flushParagraph(); flushTable()
                code = []
                continue
            }

            // Tables: rows start with "|"; the |---|---| separator row is skipped.
            if line.hasPrefix("|") {
                flushParagraph()
                let cells = line
                    .trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                    .components(separatedBy: "|")
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                let isSeparator = cells.allSatisfy { cell in !cell.isEmpty && cell.allSatisfy { "-: ".contains($0) } }
                if !isSeparator { table.append(cells) }
                continue
            }
            flushTable()

            if line.isEmpty {
                flushParagraph()
            } else if line.hasPrefix("#") {
                flushParagraph()
                let level = line.prefix { $0 == "#" }.count
                let text = line.dropFirst(level).trimmingCharacters(in: .whitespaces)
                blocks.append(.heading(level: min(level, 3), text: text))
            } else if line == "---" || line == "***" {
                flushParagraph()
                blocks.append(.rule)
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph()
                let indent = raw.prefix { $0 == " " }.count / 2
                blocks.append(.bullet(String(line.dropFirst(2)), indent: indent))
            } else if let dot = line.firstIndex(of: "."),
                      line[..<dot].allSatisfy(\.isNumber), !line[..<dot].isEmpty,
                      line[line.index(after: dot)...].hasPrefix(" ") {
                flushParagraph()
                let text = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
                blocks.append(.numbered(text, number: String(line[..<dot])))
            } else {
                paragraph.append(line)
            }
        }
        if let code { blocks.append(.code(code.joined(separator: "\n"))) }
        flushParagraph(); flushTable()
        return blocks
    }

    /// Renders inline Markdown (**bold**, *italic*, `code`, [links](url)) as styled text.
    static func inline(_ s: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let attributed = try? AttributedString(markdown: s, options: options) {
            return Text(attributed)
        }
        return Text(s)
    }
}

// MARK: - View

/// The Help window: a contents list on the left, the document on the right.
struct HelpView: View {
    private let blocks = HelpDocument.parse(HelpContent.load())

    /// A level-2 heading and its position in `blocks`, for the contents list.
    private struct Section: Identifiable {
        let index: Int
        let title: String
        var id: Int { index }
    }

    private var sections: [Section] {
        var result: [Section] = []
        for (i, block) in blocks.enumerated() {
            if case .heading(level: 2, text: let title) = block {
                result.append(Section(index: i, title: title))
            }
        }
        return result
    }

    var body: some View {
        ScrollViewReader { proxy in
            HStack(spacing: 0) {
                // Contents
                List {
                    ForEach(sections) { section in
                        Button(section.title) {
                            withAnimation { proxy.scrollTo(section.index, anchor: .top) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listStyle(.sidebar)
                .frame(width: 200)

                Divider()

                // Document
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(blocks.enumerated()), id: \.offset) { i, block in
                            blockView(block).id(i)
                        }
                    }
                    .textSelection(.enabled)
                    .padding(24)
                    .frame(maxWidth: 760, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: HelpBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            switch level {
            case 1:
                HelpDocument.inline(text).font(.largeTitle.bold())
                    .padding(.bottom, 4)
            case 2:
                HelpDocument.inline(text).font(.title2.bold())
                    .padding(.top, 14)
            default:
                HelpDocument.inline(text).font(.headline)
                    .padding(.top, 6)
            }

        case .paragraph(let text):
            HelpDocument.inline(text)
                .fixedSize(horizontal: false, vertical: true)

        case .bullet(let text, let indent):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                HelpDocument.inline(text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(indent) * 18 + 4)

        case .numbered(let text, let number):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number).").monospacedDigit().frame(minWidth: 18, alignment: .trailing)
                HelpDocument.inline(text).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 4)

        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { r, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            HelpDocument.inline(cell)
                                .fontWeight(r == 0 ? .semibold : .regular)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if r == 0 { Divider().gridCellUnsizedAxes(.horizontal) }
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.gray.opacity(0.08)))

        case .code(let text):
            Text(text)
                .font(.system(.body, design: .monospaced))
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.gray.opacity(0.12)))

        case .rule:
            Divider().padding(.vertical, 6)
        }
    }
}

/// Help menu item. A View (rather than a plain Button in the Commands body) so it can
/// use the `openWindow` environment action.
struct HelpMenuButton: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("PT-1230PC Suite Help") { openWindow(id: HelpView.windowID) }
            .keyboardShortcut("?", modifiers: .command)
    }
}

extension HelpView {
    /// Scene identifier of the Help window.
    static let windowID = "help"
}
