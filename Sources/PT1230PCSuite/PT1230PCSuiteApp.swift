//
//  PT1230PCSuiteApp.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  App entry point. Creates the three shared objects, puts them in the SwiftUI
//  environment, defines the menu commands (New, Open, Save, Print History, Help),
//  and declares the two windows: the main editor and the Help window.
//
//  Note: the app deliberately avoids SwiftUI's @State. On recent SDKs it is a macro
//  whose plugin ships only with full Xcode, and the app should build with just the
//  Command Line Tools. State lives in ObservableObject classes instead.
//

import SwiftUI
import AppKit

@main
struct PT1230PCSuiteApp: App {
    /// Printer connection and print jobs.
    @StateObject private var printer = PrinterManager()
    /// The label being edited, and editor UI state.
    @StateObject private var editor = EditorModel()
    /// Print history on disk.
    @StateObject private var store = LabelStore()

    init() {
        // Lets the app show a normal window and Dock icon even when run as a bare binary.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    var body: some Scene {
        WindowGroup("PT-1230PC Suite") {
            ContentView()
                .environmentObject(printer)
                .environmentObject(editor)
                .environmentObject(store)
                .frame(minWidth: 720, minHeight: 640)
        }
        .windowResizability(.contentMinSize)
        // File menu: replace the default New Window / Save items with label commands.
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Label") { editor.newLabel() }
                    .keyboardShortcut("n")
                Button("Open Label…") { editor.openWithPanel(currentTapeMM: printer.status?.mediaWidthMM) }
                    .keyboardShortcut("o")
                Divider()
                Button("Print History…") { editor.showHistory = true }
                    .keyboardShortcut("y")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Save Label") { editor.save(asNew: false) }
                    .keyboardShortcut("s")
                Button("Save Label As…") { editor.save(asNew: true) }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
            }
            // Help menu: replace macOS's "Help isn't available" placeholder with our Help window.
            CommandGroup(replacing: .help) {
                HelpMenuButton()
            }
        }

        // Help window, showing Resources/Help.md (bundled by build-app.sh).
        Window("PT-1230PC Suite Help", id: HelpView.windowID) {
            HelpView()
                .frame(minWidth: 640, minHeight: 460)
        }
        .defaultSize(width: 900, height: 680)
    }
}
