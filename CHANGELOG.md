# Changelog

All notable changes to this project are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/), and versions follow [Semantic Versioning](https://semver.org/).

## [0.2.0] – Unreleased

### Changed
- Renamed the project and app from "P-touch Labeler" to **PT-1230PC Suite**. Modules, files and types were renamed:
  `CPTouch` → `CPrinterUSB`, `ptouch_usb.*` → `printer_usb.*`, `PTouchSession` → `PrinterSession`,
  `PTouchProtocol.swift` → `PrinterProtocol.swift`. The bundle ID is now `local.pt1230pc.suite`.
- Manufacturer branding was removed from the app's name, user interface and icon. The icon photo was edited
  so the printer looks like a generic label printer.
- The print history moved to `~/Library/Application Support/PT-1230PC Suite/History`. Existing history is moved
  there automatically.

### Added
- Help window (Help menu, ⌘?, or the toolbar's ? button). Its content comes from `Resources/Help.md`, which
  `build-app.sh` copies into the app. It replaces macOS's "Help isn't available" placeholder.

## [0.1.0] – Unreleased

First version.

### Added
- Direct USB printing to the PT-1230PC through IOKit, with no drivers or libraries needed.
- Printer status: detection, EL-mode warning, tape width, type and colours, and error and battery warnings. Checked automatically every few seconds.
- Text labels with any installed font, bold and italic, multiple lines, auto-fit or manual size.
- Alignment for each line, plus an "align all" control.
- Image labels (scaled to the tape, converted to black and white).
- Frame (square or rounded) with adjustable thickness and gap.
- Fixed label length, with content shrunk to fit.
- End margins, invert (white on black), multiple copies.
- Accurate, scalable preview with label length readout.
- Print history (saved automatically, searchable, reusable) and `.ptlabel` save/open.
- App icon; `build-app.sh` with `--install`.

### Fixed during development
- "The printer is attached but its USB interface isn't available": the interface was looked up with
  a matching dictionary (`idVendor` + `idProduct` + `bInterfaceNumber`) that IOKit's USB matching
  rules never accept for interfaces. The interface is now found by walking the device's children
  in the IORegistry.
- Builds with only the Command Line Tools: SwiftUI `@State` (a macro on recent SDKs) was replaced with `ObservableObject` state.
- The preview now scales so long labels aren't cut off.
