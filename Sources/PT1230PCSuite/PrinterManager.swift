//
//  PrinterManager.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  Keeps track of whether the printer is connected and ready, and runs print jobs.
//  All USB work happens on one private serial queue so the UI never blocks and two
//  operations never use the printer at the same time. Published state is only ever
//  changed on the main thread.
//

import Foundation
import CPrinterUSB

/// Tracks the printer and runs all USB work on a private serial queue.
final class PrinterManager: ObservableObject {
    /// What the status bar shows and what decides whether Print is enabled.
    enum State: Equatable {
        case searching               // first check hasn't finished yet
        case notFound                // no PT-1230PC on USB
        case pliteMode               // printer is attached with its switch on EL (USB drive mode)
        case ready(PrinterStatus)    // connected; the status may still contain errors (no tape, cover open…)
        case printing(String)        // a job is running; the string is a progress message
        case error(String)           // the printer is attached but couldn't be opened or read
    }

    @Published var state: State = .searching
    /// Set to show a one-off alert (print problems, tape mismatch). The view clears it.
    @Published var alertMessage: String?

    /// Serial queue for every USB call.
    private let queue = DispatchQueue(label: "pt1230pc.usb")
    /// Checks for plug/unplug and mode-switch changes every few seconds.
    private var timer: Timer?

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in self?.poll() }
    }

    /// True while a print job is running.
    var isPrinting: Bool { if case .printing = state { return true } else { return false } }
    /// The last status read, when the printer is ready.
    var status: PrinterStatus? { if case .ready(let s) = state { return s } else { return nil } }

    /// Timer callback. Checks USB presence cheaply (no device open) and only does a
    /// full probe, which opens the printer and reads its status, when something changed.
    private func poll() {
        guard !isPrinting else { return }
        let current = state
        queue.async { [weak self] in
            let present = pt_present(PT1230PC.vendorID, PT1230PC.productID) != 0
            let plite = pt_present(PT1230PC.vendorID, PT1230PC.productIDPLite) != 0
            let needsProbe: Bool
            switch current {
            case .ready:       needsProbe = !present
            case .notFound:    needsProbe = present || plite
            case .pliteMode:   needsProbe = !plite
            case .searching, .error: needsProbe = true
            case .printing:    needsProbe = false
            }
            if needsProbe { self?.probeOnQueue() }
        }
    }

    /// Re-checks the printer now (the Refresh button).
    func refresh() {
        queue.async { [weak self] in self?.probeOnQueue() }
    }

    /// Works out the current state by opening the printer and reading its status.
    /// Must run on `queue`. Won't overwrite the state while a print is running.
    private func probeOnQueue() {
        let newState: State
        if pt_present(PT1230PC.vendorID, PT1230PC.productIDPLite) != 0 {
            newState = .pliteMode
        } else if pt_present(PT1230PC.vendorID, PT1230PC.productID) == 0 {
            newState = .notFound
        } else {
            do {
                let s = try PrinterSession()
                try s.initialize()
                newState = .ready(try s.readStatus())
            } catch {
                newState = .error(error.localizedDescription)
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isPrinting else { return }
            self.state = newState
        }
    }

    /// Prints `copies` labels. If the loaded tape differs from the design, stops and reports it
    /// (the view then re-renders for the real tape so the user can check before printing).
    /// `onPrinted` runs on the main thread only if every copy printed successfully.
    func print(_ bitmap: LabelBitmap, copies: Int, designedForTapeMM: Int, onPrinted: @escaping () -> Void = {}) {
        guard !isPrinting else { return }
        state = .printing("Preparing…")
        queue.async { [weak self] in
            guard let self else { return }
            var finalState: State
            var alert: String?        // shown to the user when the job ends
            var printedAll = false    // every copy went out without error
            do {
                let session = try PrinterSession()
                try session.initialize()
                var status = try session.readStatus()
                finalState = .ready(status)

                if let problem = status.blockingErrors.first {
                    alert = problem
                } else if status.mediaWidthMM != designedForTapeMM {
                    alert = "\(PT1230PC.tapeName(status.mediaWidthMM)) tape is loaded, but the label was laid out for \(PT1230PC.tapeName(designedForTapeMM)). The preview now uses the loaded tape. Check it and press Print again."
                } else {
                    // Each copy is a separate job; re-check status between copies so a
                    // problem (tape ran out, cover opened) stops the run cleanly.
                    for n in 1...copies {
                        self.setState(.printing(copies > 1 ? "Printing \(n) of \(copies)…" : "Printing…"))
                        if n > 1 {
                            try session.initialize()
                            status = try session.readStatus()
                            if let problem = status.blockingErrors.first { alert = problem; break }
                        }
                        try session.printLabel(bitmap)
                    }
                    printedAll = (alert == nil)
                    finalState = .ready((try? session.readStatus()) ?? status)
                }
            } catch {
                finalState = .error(error.localizedDescription)
                alert = error.localizedDescription
            }
            DispatchQueue.main.async {
                self.state = finalState
                if let alert { self.alertMessage = alert }
                if printedAll { onPrinted() }
            }
        }
    }

    /// Publishes a state change from the USB queue.
    private func setState(_ s: State) {
        DispatchQueue.main.async { [weak self] in self?.state = s }
    }
}
