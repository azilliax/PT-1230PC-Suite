# Credits, references and notices

## Third-party code

**None.** PT-1230PC Suite has no third-party code dependencies. It doesn't use any Swift packages, libraries, or code copied from other projects.

## Apple frameworks used

All of these are part of macOS and are linked from the system SDK.

| Framework | Used for |
|---|---|
| SwiftUI | User interface |
| AppKit | Fonts (`NSFontManager`), open/save panels, image import and PNG encoding |
| Core Graphics | Drawing the label bitmap, frames, image scaling |
| Core Text | Text layout and measurement |
| ImageIO | Decoding embedded PNG images in saved labels |
| IOKit (IOUSBLib) | USB access to the printer (`Sources/CPrinterUSB`) |
| Core Foundation | IOKit matching dictionaries and plug-in interfaces |
| CryptoKit | SHA-256 fingerprints to spot reprints of the same label in the history |
| UniformTypeIdentifiers | File types for the open, save and import panels |
| Combine / Foundation | Observable state, timers, JSON encoding |

The toolbar and alignment icons are Apple **SF Symbols**, which Apple licenses for use in apps on its platforms.

## Protocol references

The app sends Brother's P-touch **raster command set**. The details it relies on come from these sources:

### ptouch-print by Dominic Radermacher

- Project: <https://dominic.familie-radermacher.ch/projekte/ptouch-print/>
- Source: <https://git.familie-radermacher.ch/linux/ptouch-print.git> (also mirrored on GitHub)
- License: **GNU GPL v3**

ptouch-print is a Linux command-line tool for Brother P-touch printers that lists the PT-1230PC as supported. Its source was read to confirm several PT-1230PC details:

- the USB IDs (`04F9:202C`)
- the command sequence (invalidate → `ESC @` → `ESC i S` → `ESC i R 01` → `G` lines → `0x1A`)
- the use of 16-byte raster lines
- centring the image on a 128-dot head
- the printable heights for each tape width (24 / 32 / 52 / 76 dots)
- the bit order within a raster line

PT-1230PC Suite is a separate implementation written from scratch in Swift and C on a different USB API (IOKit, not libusb). It contains no code from ptouch-print. Many thanks to Dominic Radermacher and the ptouch-print contributors for documenting how these printers work.

### Brother raster command references

Brother publishes "Software Developer's Manual – Raster Command Reference" documents for its P-touch and PT-series printers. The layout of the 32-byte status block was taken from those references: error bits, media width and type, status type, and tape and text colours.

### Apple documentation

Apple's *USB Device Interface Guide* and the `IOUSBLib.h` header describe the IOKit user-client calls used in `printer_usb.c`.

## App icon

`Resources/AppIcon.icns` and `Resources/AppIcon.png` were made from a **product photograph of the PT-1230PC**:

- the background was removed
- the manufacturer's logos and product markings were painted out, so the printer looks like a generic label printer: the "brother" logo on the cutter panel, the "P-touch 1230PC" script on the front, and the tape-size markings by the window
- the printer was placed on a blue rounded-square tile

The photograph itself is not original to this project. Its copyright belongs to its photographer or publisher (probably the manufacturer or a retailer), and editing it doesn't change that. It also still shows the printer's product design.

This is fine for personal use. **Before publishing this repository or distributing the app publicly, replace the icon with original artwork.** Simply drop a new 1024 × 1024 PNG into `Resources/` and regenerate `AppIcon.icns`, as described in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md#app-icon).

## Trademarks

Brother, P-touch and TZe are trademarks or registered trademarks of Brother Industries, Ltd. macOS, SwiftUI and SF Symbols are trademarks of Apple Inc. This project is independent. It is not affiliated with, sponsored by or endorsed by Brother or Apple, and the trademarks are used here only to name the hardware it works with.
