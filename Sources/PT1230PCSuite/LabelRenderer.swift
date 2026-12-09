//
//  LabelRenderer.swift
//  PT-1230PC Suite: a native macOS app for the PT-1230PC label printer
//
//  Turns a LabelDesign into the exact 1-bit dots that will be printed. The same
//  bitmap is used for the on-screen preview and sent to the printer, so the preview
//  is accurate. Text is drawn with Core Text, images with Core Graphics, into an
//  8-bit grayscale canvas, then thresholded at 50 %.
//
//  Coordinates are printer dots (180 dpi). Width runs along the tape (label length);
//  height is the printable height across the tape (24–76 dots depending on tape width).
//

import AppKit
import CoreText

/// 1-bit label image. Row 0 is the top edge of the tape; column 0 prints first.
struct LabelBitmap {
    /// Length along the tape, in dots.
    let width: Int
    /// Printable height across the tape, in dots.
    let height: Int
    /// Row-major, `width × height` entries. 1 = black (printed), 0 = blank.
    var pixels: [UInt8]

    func isBlack(x: Int, y: Int) -> Bool { pixels[y * width + x] != 0 }

    /// Printed length in millimetres (excluding the printer's own blank lead-in).
    var lengthMM: Double { Double(width) / PT1230PC.dpi * 25.4 }

    /// Grayscale CGImage for on-screen preview.
    func cgImage() -> CGImage? {
        let gray = pixels.map { $0 != 0 ? UInt8(0) : UInt8(255) }
        guard let provider = CGDataProvider(data: Data(gray) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false,
                       intent: .defaultIntent)
    }
}

/// Stateless rendering functions.
enum LabelRenderer {
    /// Geometry shared by text and image layout, all in printer dots.
    struct Layout {
        let height: Int          // printable tape height
        let margin: Int          // end margin (left/right)
        let inset: Int           // frame thickness + gap, applied on all four sides (0 without frame)
        let fixedWidth: Int?     // total label length when "fixed length" is on

        var contentHeight: Int { max(height - 2 * inset, 4) }
        /// Space available for content along the tape when the length is fixed.
        var fixedContentWidth: Int? { fixedWidth.map { max($0 - 2 * (margin + inset), 4) } }
        func totalWidth(content: Int) -> Int { fixedWidth ?? max(1, content + 2 * (margin + inset)) }
        /// Left edge of the content area.
        var contentLeft: Int { margin + inset }
    }

    /// Converts the design's millimetre settings into dot geometry.
    static func layout(for d: LabelDesign) -> Layout {
        let height = PT1230PC.printableDots[d.tapeMM] ?? 76
        let dotsPerMM = PT1230PC.dpi / 25.4
        let inset = d.frameStyle == .none ? 0 : d.frameThickness + d.frameGap
        return Layout(height: height,
                      margin: Int((d.marginMM * dotsPerMM).rounded()),
                      inset: inset,
                      fixedWidth: d.fixedLength ? Int((d.lengthMM * dotsPerMM).rounded()) : nil)
    }

    /// Renders a design to the bitmap that will be printed. Inversion is applied last,
    /// so it also inverts the frame and margins.
    static func render(_ d: LabelDesign) -> LabelBitmap {
        let lay = layout(for: d)
        var bmp: LabelBitmap
        switch d.mode {
        case .text:  bmp = renderText(d, lay)
        case .image: bmp = renderImage(d, lay)
        }
        if d.invert { bmp.pixels = bmp.pixels.map { $0 == 0 ? 1 : 0 } }
        return bmp
    }

    /// Looks up a font by family and style. Falls back to the family's regular face,
    /// then to the system font, so a missing font never breaks rendering.
    /// (Font sizes are in points, but the canvas is in dots, so 1 pt here = 1 dot.)
    static func font(family: String, bold: Bool, italic: Bool, size: CGFloat) -> NSFont {
        var traits: NSFontTraitMask = []
        if bold { traits.insert(.boldFontMask) }
        if italic { traits.insert(.italicFontMask) }
        return NSFontManager.shared.font(withFamily: family, traits: traits, weight: 5, size: size)
            ?? NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
            ?? NSFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    /// The font size whose line height (ascender + descender) fills the available height
    /// for the given number of lines, leaving a 2 % safety margin.
    static func autoFontSize(_ d: LabelDesign, lines: Int, height: Int) -> CGFloat {
        let ref = font(family: d.fontFamily, bold: d.bold, italic: d.italic, size: 100)
        let lineHeightPer100 = ref.ascender - ref.descender
        let size = CGFloat(height) * 0.98 / (CGFloat(max(lines, 1)) * lineHeightPer100 / 100)
        return max(4, size)
    }

    /// Lays out the text lines, centred vertically as a block, each line aligned on its own.
    private static func renderText(_ d: LabelDesign, _ lay: Layout) -> LabelBitmap {
        var lines = d.text.components(separatedBy: .newlines)
        if lines.isEmpty { lines = [""] }
        let attrsFor = { (f: NSFont) -> [NSAttributedString.Key: Any] in [.font: f] }

        // 1. Size from tape height (or the manual size).
        var size = d.autoSize ? autoFontSize(d, lines: lines.count, height: lay.contentHeight) : CGFloat(d.fontSize)
        var f = font(family: d.fontFamily, bold: d.bold, italic: d.italic, size: size)
        var ctLines = lines.map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attrsFor(f))) }
        var widths = ctLines.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil)) }

        // 2. With a fixed length, shrink the text until the longest line fits.
        if let avail = lay.fixedContentWidth, let widest = widths.max(), widest > CGFloat(avail) {
            for _ in 0..<3 {   // width isn't perfectly linear in size (hinting/kerning), so refine
                guard let w = widths.max(), w > CGFloat(avail) else { break }
                size = max(3, size * CGFloat(avail) / w * 0.995)
                f = font(family: d.fontFamily, bold: d.bold, italic: d.italic, size: size)
                ctLines = lines.map { CTLineCreateWithAttributedString(NSAttributedString(string: $0, attributes: attrsFor(f))) }
                widths = ctLines.map { CGFloat(CTLineGetTypographicBounds($0, nil, nil, nil)) }
            }
        }

        // 3. Label length: fixed, or the longest line plus margins (and frame).
        let contentWidth = Int(ceil(widths.max() ?? 0))
        let width = lay.totalWidth(content: contentWidth)
        let areaWidth = CGFloat(lay.fixedContentWidth ?? contentWidth)
        let finalFont = f, finalLines = ctLines, finalWidths = widths

        return draw(width: width, height: lay.height) { ctx in
            let ascent = finalFont.ascender
            let lineH = finalFont.ascender - finalFont.descender
            let blockH = lineH * CGFloat(finalLines.count)
            let H = CGFloat(lay.height)
            let top = H - (H - blockH) / 2   // CG origin is bottom-left; block centred vertically
            ctx.setFillColor(NSColor.black.cgColor)
            for (i, line) in finalLines.enumerated() {
                let w = finalWidths[i]
                let left = CGFloat(lay.contentLeft)
                let x: CGFloat
                switch d.alignment(forLine: i) {
                case .left:   x = left
                case .center: x = left + (areaWidth - w) / 2
                case .right:  x = left + areaWidth - w
                }
                ctx.textPosition = CGPoint(x: x, y: top - CGFloat(i) * lineH - ascent)
                CTLineDraw(line, ctx)
            }
            drawFrame(d, in: ctx, width: width, height: lay.height)
        }
    }

    /// Scales the image to the content height (or smaller, to fit a fixed length),
    /// keeping its aspect ratio. With no image yet, returns a short blank label.
    private static func renderImage(_ d: LabelDesign, _ lay: Layout) -> LabelBitmap {
        guard let img = d.image, img.height > 0, img.width > 0 else {
            let w = lay.fixedWidth ?? 60
            return draw(width: w, height: lay.height) { ctx in drawFrame(d, in: ctx, width: w, height: lay.height) }
        }
        let aspect = Double(img.width) / Double(img.height)
        var h = Double(lay.contentHeight)
        var w = h * aspect
        if let avail = lay.fixedContentWidth, w > Double(avail) {   // shrink to fit fixed length
            w = Double(avail)
            h = w / aspect
        }
        let contentW = max(1, Int(w.rounded()))
        let width = lay.totalWidth(content: contentW)
        let areaW = Double(lay.fixedContentWidth ?? contentW)
        let x: Double
        switch d.alignment {
        case .left:   x = Double(lay.contentLeft)
        case .center: x = Double(lay.contentLeft) + (areaW - w) / 2
        case .right:  x = Double(lay.contentLeft) + areaW - w
        }
        let y = (Double(lay.height) - h) / 2
        return draw(width: width, height: lay.height) { ctx in
            ctx.interpolationQuality = .high
            ctx.draw(img, in: CGRect(x: x, y: y, width: w, height: h))
            drawFrame(d, in: ctx, width: width, height: lay.height)
        }
    }

    /// Strokes the frame along the very edge of the printable area (the stroke sits fully
    /// inside the bitmap). Rounded corners use a radius of 30 % of the shorter side.
    private static func drawFrame(_ d: LabelDesign, in ctx: CGContext, width: Int, height: Int) {
        guard d.frameStyle != .none else { return }
        let t = CGFloat(d.frameThickness)
        let rect = CGRect(x: 0, y: 0, width: width, height: height).insetBy(dx: t / 2, dy: t / 2)
        guard rect.width > 0, rect.height > 0 else { return }
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(t)
        switch d.frameStyle {
        case .square:
            ctx.stroke(rect)
        case .rounded:
            let r = min(rect.height, rect.width) * 0.3
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
            ctx.strokePath()
        case .none:
            break
        }
    }

    /// Runs `body` on a white 8-bit grayscale canvas, then thresholds it: any pixel
    /// darker than 50 % becomes a printed dot.
    private static func draw(width: Int, height: Int, _ body: (CGContext) -> Void) -> LabelBitmap {
        let blank = LabelBitmap(width: width, height: height, pixels: [UInt8](repeating: 0, count: width * height))
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return blank }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        body(ctx)

        guard let data = ctx.data else { return blank }
        let bpr = ctx.bytesPerRow
        let src = data.bindMemory(to: UInt8.self, capacity: bpr * height)
        var px = [UInt8](repeating: 0, count: width * height)
        for y in 0..<height {          // memory row 0 is the top of the image
            for x in 0..<width where src[y * bpr + x] < 128 {
                px[y * width + x] = 1
            }
        }
        return LabelBitmap(width: width, height: height, pixels: px)
    }

    /// Shrinks large imported images so saved labels stay small (they're printed at ≤ 76 dots high anyway).
    static func downscaled(_ img: CGImage, maxHeight: Int = 300) -> CGImage {
        guard img.height > maxHeight else { return img }
        let h = maxHeight
        let w = max(1, Int((Double(img.width) * Double(h) / Double(img.height)).rounded()))
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage() ?? img
    }
}
