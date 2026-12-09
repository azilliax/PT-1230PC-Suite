//
//  PrinterProtocol.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  The printer side of the app: device constants, the 32-byte status block, and
//  `PrinterSession`, which sends the printer's raster command set over USB.
//
//  Print job, in the order it is sent:
//
//    1. Invalidate   100 × 0x00           clears any half-received command
//    2. Initialise   ESC @   (1B 40)      resets the printer
//    3. Status       ESC i S (1B 69 53)   printer replies with 32 bytes (see PrinterStatus)
//    4. Raster mode  ESC i R 01           switch to raster graphics
//    5. Raster lines G n1 n2 <data>       one per tape column; here always 16 data bytes
//    6. Print        0x1A                 print and feed the tape out for cutting
//
//  The command set and the PT-1230PC specifics (16-byte lines, image centred on a
//  128-dot head) were taken from the open-source ptouch-print project by
//  Dominic Radermacher and from the manufacturer's published raster command
//  references. See CREDITS.md. No code from ptouch-print is included.
//

import Foundation
import CPrinterUSB

/// USB IDs and tape geometry for the PT-1230PC.
enum PT1230PC {
    static let vendorID: UInt16 = 0x04F9
    static let productID: UInt16 = 0x202C        // "E" mode (normal printer mode)
    static let productIDPLite: UInt16 = 0x2030   // "EL" mode (Editor Lite: the printer appears as a USB drive)

    /// Print resolution in both directions (dots per inch).
    static let dpi = 180.0
    /// The print head is addressed as 128 dots (16 bytes) per raster line; the image is centred on it.
    static let headDots = 128
    /// Data bytes in one raster line (128 dots / 8).
    static let bytesPerLine = headDots / 8

    /// Printable height in dots for each tape width the printer reports (mm). 4 = 3.5 mm tape.
    static let printableDots: [Int: Int] = [4: 24, 6: 32, 9: 52, 12: 76]

    /// Human-readable tape width, e.g. "12 mm". The printer reports 3.5 mm tape as 4.
    static func tapeName(_ mm: Int) -> String { mm == 4 ? "3.5 mm" : "\(mm) mm" }
}

/// An error with a message that can be shown to the user as is.
struct PTError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// 32-byte status block returned by `ESC i S`, and sent unprompted while printing.
///
/// Byte offsets follow the manufacturer's raster command reference for this printer family:
/// 0–1 header (0x80 0x20), 8 error info 1, 9 error info 2, 10 media width (mm),
/// 11 media type, 18 status type (0 = reply, 1 = printing completed, 2 = error,
/// 6 = phase change), 24 tape colour, 25 text colour.
struct PrinterStatus: Equatable {
    /// The 32 bytes exactly as received.
    let raw: [UInt8]

    var error1: UInt8 { raw[8] }
    var error2: UInt8 { raw[9] }
    var mediaWidthMM: Int { Int(raw[10]) }
    var mediaType: UInt8 { raw[11] }
    var statusType: UInt8 { raw[18] }
    var tapeColor: UInt8 { raw[24] }
    var textColor: UInt8 { raw[25] }

    /// Problems that should stop a print, as user-facing messages. Empty when OK to print.
    var blockingErrors: [String] {
        var e: [String] = []
        if error1 & 0x01 != 0 || mediaWidthMM == 0 { e.append("No tape cassette is loaded.") }
        if error1 & 0x02 != 0 { e.append("The tape has run out.") }
        if error1 & 0x04 != 0 { e.append("The cutter is jammed.") }
        if error2 & 0x01 != 0 || mediaType == 0xFF { e.append("This tape cassette isn't compatible.") }
        if error2 & 0x10 != 0 { e.append("The cover is open.") }
        if error2 & 0x20 != 0 { e.append("The printer is overheating. Let it cool down.") }
        if error2 & 0x80 != 0 { e.append("The printer reported a system error. Turn it off and on again.") }
        return e
    }

    /// Conditions worth showing that don't stop a print.
    var warnings: [String] {
        error1 & 0x08 != 0 ? ["Batteries are weak."] : []
    }

    /// One-line description of the loaded cassette, e.g. "12 mm laminated · black on white".
    var mediaDescription: String {
        let type: String
        switch mediaType {
        case 0x00: type = "No tape"
        case 0x01: type = "Laminated"
        case 0x03: type = "Non-laminated"
        case 0x04: type = "Fabric"
        case 0x11: type = "Heat-shrink"
        case 0x14: type = "Flexible ID"
        case 0x15: type = "Satin"
        case 0xFF: type = "Incompatible"
        default:   type = "Tape"
        }
        return "\(PT1230PC.tapeName(mediaWidthMM)) \(type.lowercased()) · \(Self.colorName(textColor)) on \(Self.colorName(tapeColor))"
    }

    /// Name for a tape or text colour code from the status block.
    static func colorName(_ c: UInt8) -> String {
        switch c {
        case 0x01: return "white"
        case 0x03, 0x09: return "clear"
        case 0x04: return "red"
        case 0x05: return "blue"
        case 0x06: return "yellow"
        case 0x07: return "green"
        case 0x08: return "black"
        case 0x0A: return "gold"
        case 0x20: return "matte white"
        case 0x21: return "matte clear"
        case 0x22: return "matte silver"
        case 0x23: return "satin gold"
        case 0x24: return "satin silver"
        case 0x40: return "fluorescent orange"
        case 0x41: return "fluorescent yellow"
        default:   return "other"
        }
    }
}

/// An open connection to the printer. Opening claims the USB interface; it is released
/// when the session is deallocated. Not thread-safe: use one session from one queue.
final class PrinterSession {
    /// Handle from the C layer (`PTUSBDevice *`).
    private let dev: OpaquePointer

    /// Opens the printer in E mode. Throws a user-readable `PTError` if it can't.
    init() throws {
        var err = [CChar](repeating: 0, count: 256)
        guard let d = pt_open(PT1230PC.vendorID, PT1230PC.productID, &err, err.count) else {
            throw PTError(String(cString: err))
        }
        dev = d
    }

    deinit { pt_close(dev) }

    // MARK: Low level

    /// Sends bytes on the bulk OUT endpoint.
    func write(_ bytes: [UInt8], timeoutMs: UInt32 = 5000) throws {
        let r = bytes.withUnsafeBufferPointer { pt_write(dev, $0.baseAddress, UInt32($0.count), timeoutMs) }
        if r != 0 { throw PTError(String(format: "USB write failed (0x%08x). Check the cable and that the printer is on.", r)) }
    }

    /// Reads up to `maxLength` bytes from the bulk IN endpoint.
    /// Returns an empty array if nothing arrived before the timeout.
    func read(maxLength: Int = 32, timeoutMs: UInt32) throws -> [UInt8] {
        var buf = [UInt8](repeating: 0, count: maxLength)
        var len = UInt32(maxLength)
        let r = pt_read(dev, &buf, &len, timeoutMs)
        if r != 0 { throw PTError(String(format: "USB read failed (0x%08x).", r)) }
        return Array(buf.prefix(Int(len)))
    }

    /// Discards any unsolicited status messages still queued by the printer.
    func drain() {
        for _ in 0..<10 {
            guard let b = try? read(timeoutMs: 100), !b.isEmpty else { return }
        }
    }

    // MARK: Commands

    /// Invalidate (100 × 0x00) then ESC @ (initialise).
    func initialize() throws {
        try write([UInt8](repeating: 0, count: 100) + [0x1B, 0x40])
    }

    /// ESC i S: asks for the status block and waits for a valid 32-byte reply.
    func readStatus() throws -> PrinterStatus {
        drain()
        try write([0x1B, 0x69, 0x53])
        for _ in 0..<15 {
            let b = try read(timeoutMs: 300)
            if b.count == 32, b[0] == 0x80, b[1] == 0x20 { return PrinterStatus(raw: b) }
        }
        throw PTError("The printer didn't answer the status request. Turn it off and on again.")
    }

    /// Prints one label and feeds it out for cutting. Call `initialize()` first.
    /// Blocks until the printer reports completion (or a timeout passes).
    func printLabel(_ bitmap: LabelBitmap) throws {
        try write([0x1B, 0x69, 0x52, 0x01])          // ESC i R 1: raster graphics mode
        for line in Self.rasterLines(for: bitmap) {
            try write(line)
        }
        try write([0x1A])                            // print and feed
        waitForCompletion(labelColumns: bitmap.width)
    }

    /// Waits for the "printing completed" status the printer sends, or a sensible timeout.
    private func waitForCompletion(labelColumns: Int) {
        let mm = Double(labelColumns) / PT1230PC.dpi * 25.4
        let deadline = Date().addingTimeInterval(4 + mm / 8)   // ~10 mm/s print speed + feed
        while Date() < deadline {
            guard let b = try? read(timeoutMs: 400) else { return }
            if b.count == 32, b[0] == 0x80, b[1] == 0x20, b[18] == 0x01 { return }   // printing completed
            if b.count == 32, b[18] == 0x02 { return }                               // error status
        }
    }

    /// Encodes a bitmap as one `G` command per tape column (column 0 prints first).
    ///
    /// Each line is 16 bytes covering the 128-dot head. The label's dots are centred on
    /// the head (the tape only covers the middle dots). Dot `p` (0 = bottom edge of the
    /// image) is bit `p % 8` of byte `15 - p / 8`, so byte 0's high bit is the top dot.
    /// This is the same layout ptouch-print uses for the PT-1230PC.
    static func rasterLines(for bmp: LabelBitmap) -> [[UInt8]] {
        let offset = PT1230PC.headDots / 2 - bmp.height / 2
        var out: [[UInt8]] = []
        out.reserveCapacity(bmp.width)
        for x in 0..<bmp.width {
            var line = [UInt8](repeating: 0, count: PT1230PC.bytesPerLine)
            for i in 0..<bmp.height where bmp.isBlack(x: x, y: bmp.height - 1 - i) {
                let p = offset + i
                guard p >= 0, p < PT1230PC.headDots else { continue }
                line[PT1230PC.bytesPerLine - 1 - p / 8] |= UInt8(1 << (p % 8))
            }
            out.append([0x47, UInt8(PT1230PC.bytesPerLine), 0x00] + line)
        }
        return out
    }
}
