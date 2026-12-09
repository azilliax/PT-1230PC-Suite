# Development guide

Notes for anyone working on PT-1230PC Suite: how it's built, how the pieces fit together, how the printer protocol works, and how to extend it.

## Building and running

```bash
swift build                 # debug build
swift run                   # build and run the bare executable (handy while developing)
./build-app.sh              # release build wrapped in build/PT-1230PC Suite.app
./build-app.sh --install    # …and copy it to /Applications
```

To work in Xcode, open `Package.swift` (File → Open). Xcode opens Swift packages directly, so no `.xcodeproj` is needed.

The project builds with **only the Command Line Tools**, and should stay that way:

- **Don't use SwiftUI's `@State` (or other SwiftUI macros).** On recent SDKs `@State` is a Swift macro whose implementation plugin (`SwiftUIMacros`) ships only with full Xcode. Keep view state in an `ObservableObject` held with `@StateObject` or `@EnvironmentObject`. The small `SearchText` and `ConfirmFlag` classes in `HistoryView.swift` show this pattern.
- The same applies to `@Observable`, `#Preview` and other macro-based APIs.
- Don't add an asset catalog or `.xcassets`. The command-line build doesn't compile them, so `build-app.sh` copies the `.icns` icon in directly.

## Architecture

```
┌────────────────────────────── SwiftUI ──────────────────────────────┐
│ PT1230PCSuiteApp  ──creates──▶ PrinterManager, EditorModel, LabelStore│
│        │                                                             │
│   ContentView ◀── edits ──▶ EditorModel.design (LabelDesign)          │
│        │  │                              │                           │
│        │  └── HistoryView ◀─────────── LabelStore (history on disk)   │
│        │                                                             │
│        ▼                                                             │
│  LabelRenderer.render(design) ──▶ LabelBitmap (1-bit, 180 dpi)        │
│        │                         │                                   │
│   preview image                  ▼                                   │
│                       PrinterManager.print()  (serial USB queue)     │
│                                  │                                   │
│                          PrinterSession (raster commands)             │
└──────────────────────────────────┼───────────────────────────────────┘
                                   ▼
                    CPrinterUSB (C) ─ IOKit IOUSBInterfaceInterface ─▶ USB bulk pipes
```

| File | Role |
|---|---|
| `LabelDesign.swift` | Value type holding every label setting, its tolerant `Codable` support, and `SavedLabel` (one history entry or file) |
| `LabelRenderer.swift` | Pure functions: `LabelDesign` → `LabelBitmap`. Core Text for text, Core Graphics for images and frames, then a 50 % threshold |
| `PrinterProtocol.swift` | `PT1230PC` constants, `PrinterStatus` decoding, and `PrinterSession`, which sends commands and encodes raster lines |
| `PrinterManager.swift` | Observable printer state, a 2.5 s presence poll, and print jobs. All USB work runs on one serial queue |
| `LabelStore.swift` | Print history on disk, `.ptlabel` open/save, and `EditorModel` (the editor's state) |
| `ContentView.swift` / `HistoryView.swift` | UI |
| `HelpView.swift` | Help window: loads `Resources/Help.md` and renders it (simple Markdown subset) |
| `CPrinterUSB/printer_usb.c` | Finds, opens, reads and writes the printer's USB interface through IOKit |

Design rules:

- **One bitmap for preview and print.** The preview is the printed bitmap, so they can't differ. Any new visual feature belongs in `LabelRenderer` and nowhere else.
- **USB only on `PrinterManager.queue`.** Published properties are only changed on the main thread.
- **`LabelDesign` stays a plain value type.** New options need a default value, a `CodingKeys` case, and lines in `init(from:)` and `encode(to:)`. Decoding falls back to the default, so old files keep opening.

## Printer protocol (PT-1230PC)

| Item | Value |
|---|---|
| USB vendor / product (E mode) | `0x04F9` / `0x202C` |
| USB product in EL mode | `0x2030` (mass-storage "Editor Lite"; not usable for printing) |
| Interface | 0, one bulk OUT and one bulk IN endpoint |
| Resolution | 180 dpi |
| Head | 128 dots, addressed as 16 bytes per raster line |
| Printable height | 3.5 mm: 24 dots · 6 mm: 32 · 9 mm: 52 · 12 mm: 76 |

Job sequence, as sent by `PrinterManager.print` and `PrinterSession`:

| Step | Bytes | Meaning |
|---|---|---|
| 1 | `00` × 100 | Invalidate: flushes any partial command |
| 2 | `1B 40` | ESC @: initialise |
| 3 | `1B 69 53` | ESC i S: status request; the printer answers with 32 bytes |
| 4 | `1B 69 52 01` | ESC i R 1: raster graphics mode |
| 5 | `47 10 00` + 16 bytes | One `G` line per tape column. Column 0 prints first |
| 6 | `1A` | Print and feed for cutting |

**Raster line bit order.** The bitmap (height *h*) is centred on the head at offset `64 − h/2`. Image row *y* (0 = top) is head dot `p = offset + (h − 1 − y)`. That dot is bit `p % 8` of byte `15 − p/8`.

**Status block (32 bytes, starts `80 20`).**

| Byte | Meaning |
|---|---|
| 8 | Error info 1: `01` no media, `02` end of media, `04` cutter jam, `08` weak batteries, `40` high-voltage adapter |
| 9 | Error info 2: `01` wrong media, `10` cover open, `20` overheating, `80` system error |
| 10 | Media width in mm (3.5 mm reports as 4) |
| 11 | Media type (`01` laminated, `03` non-laminated, `11` heat-shrink, `FF` incompatible, …) |
| 18 | Status type: `00` reply, `01` printing completed, `02` error, `06` phase change |
| 24 / 25 | Tape colour / text colour |

While printing, the printer may send status blocks on its own. `PrinterSession.readStatus()` clears these out before asking for status, and `printLabel` waits for the "printing completed" block, or a timeout, before returning.

See CREDITS.md for where these details come from.

## Saved label format (`.ptlabel`)

Pretty-printed JSON with sorted keys:

```json
{
  "created" : "2026-12-08T17:05:00Z",
  "design" : {
    "alignment" : "Center",
    "autoSize" : true,
    "bold" : true,
    "fixedLength" : false,
    "fontFamily" : "Helvetica Neue",
    "fontSize" : 40,
    "frameGap" : 3,
    "frameStyle" : "None",
    "frameThickness" : 2,
    "invert" : false,
    "italic" : false,
    "lengthMM" : 50,
    "lineAlignments" : [ "Left", "Right" ],
    "marginMM" : 2,
    "mode" : "Text",
    "tapeMM" : 12,
    "text" : "Line one\nLine two"
  },
  "fingerprint" : "…sha256 of the design…",
  "id" : "UUID",
  "lastPrinted" : "2026-12-08T17:05:00Z",
  "printCount" : 1
}
```

Image labels also have `"imagePNG"` (base64) and `"imageName"`. Imported images are downscaled to a maximum height of 300 px first.

The print history is one such file per entry in `~/Library/Application Support/PT-1230PC Suite/History/`, capped at 500 entries. On first launch, `LabelStore` moves history from the folder used before the rename (`PTouchLabeler/History`).

## Help text

The Help window (Help menu, ⌘?, toolbar **?** button) shows `Resources/Help.md`. To change the help, edit that file and rebuild. There is no help text in the Swift code.

- `build-app.sh` copies the file to `PT-1230PC Suite.app/Contents/Resources/Help.md`.
- When the app runs without a bundle (`swift run`), `HelpContent.load()` falls back to reading `Resources/Help.md` from the source tree, so changes show up without rebuilding the bundle.
- `HelpView.swift` renders a Markdown subset:
  - `#`, `##` and `###` headings (`##` headings also make up the contents list)
  - paragraphs
  - `- ` bullets (nest by indenting two spaces)
  - `1. ` numbered items
  - pipe tables
  - fenced code blocks and `---` rules
  - inline `**bold**`, `*italic*`, `` `code` `` and `[links](url)`

  Anything else shows as plain text.

## App icon

To replace the icon, put a 1024 × 1024 PNG in `Resources/AppIcon.png` and regenerate the `.icns` on a Mac:

```bash
mkdir AppIcon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out AppIcon.iconset/icon_${s}x${s}.png
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out AppIcon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns AppIcon.iconset -o Resources/AppIcon.icns
rm -rf AppIcon.iconset
```

## Debugging tips

- **IOKit USB matching gotcha:** a matching dictionary for an `IOUSBHostInterface` with only
  `idVendor` + `idProduct` + `bInterfaceNumber` matches *nothing*. IOKit applies the USB Common Class
  Specification rules, and for interfaces vendor/product must also come with `bConfigurationValue`.
  `printer_usb.c` avoids this by matching the device and walking its children.
- **List the printer's interfaces:** `ioreg -r -c IOUSBHostInterface -l -w0 | grep -B3 -A15 '"idProduct" = 8236'`
  (8236 = 0x202C).
- **See the USB device:** `ioreg -p IOUSB -l -w0 | grep -B2 -A20 '"idProduct" = 8236'`
- **Logs:** run the bare binary from Terminal (`swift run`) to see any console output.
- **Check the raster data without printing:** call `PrinterSession.rasterLines(for:)` on a rendered bitmap and dump the bytes. Each line should be 19 bytes long and start `47 10 00`.
- If the printer stops responding after an interrupted job, turn it off and on. The app sends the 100-byte invalidate at the start of every job to recover from partial commands.

## Ideas for future work

- Support more printers in the same family (PT-2430PC, PT-P700, PT-D450 and others). These mostly need different USB IDs, a different head width, and sometimes PackBits compression or the `ESC i z` print-information command. Turn `PT1230PC` into a per-model table.
- Barcodes and QR codes (Core Image has `CIQRCodeGenerator` and `CICode128BarcodeGenerator`).
- Mixed fonts or sizes within one label, and per-line font sizes.
- Chain printing (several labels in one job, cut marks between them).
- Unit tests for `LabelRenderer` and `rasterLines` (pure functions, easy to test with XCTest or Swift Testing).
- A sandboxed, notarised build (needs the `com.apple.security.device.usb` entitlement and a Developer ID).
