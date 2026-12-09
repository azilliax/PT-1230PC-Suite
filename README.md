# PT-1230PC Suite

A native macOS app for designing and printing labels on the **PT-1230PC** USB label printer.

The PT-1230PC only ever had Windows software and has no Mac driver. PT-1230PC Suite talks to the printer directly over USB, so it needs no driver, no CUPS printer queue, no libusb and no Homebrew. It uses only frameworks that ship with macOS.

> **Status:** early development (0.2.0). It was developed against the macOS 27.2 SDK using the Command Line Tools on Apple Silicon. Treat printing on real hardware as still being tested. See [CHANGELOG.md](CHANGELOG.md).

## Features

- **Text labels**: any installed font, bold or italic, multiple lines. Text can be sized to fill the tape height automatically or set by hand.
- **Alignment for each line** (left, center or right), or one setting for every line.
- **Image labels**: PNG, JPEG, PDF and other image formats, scaled to the tape and converted to black and white.
- **Frame**: none, square or rounded, with adjustable line thickness and gap.
- **Fixed label length**: text or images are shrunk to fit if needed.
- **Accurate preview**: the preview shows exactly the dots that will print and scales to fit the window.
- **Tape detection**: the app reads the loaded cassette's width and colours from the printer.
- **Printer status**: the app reports no tape, an open cover, overheating, weak batteries and wrong-mode problems.
- **Print history**: every printed label is saved automatically. You can search the history and reuse any label (⌘Y).
- **Label files**: you can save and open `.ptlabel` files (⌘S / ⌘O), with images embedded.
- **Built-in help** (⌘?), written in [`Resources/Help.md`](Resources/Help.md) and bundled into the app at build time.
- Invert (white on black), end margins and multiple copies.

## Requirements

| | |
|---|---|
| macOS | 13 Ventura or later (Apple Silicon or Intel) |
| Build tools | Xcode **or** just the Command Line Tools (`xcode-select --install`) |
| Printer | PT-1230PC, connected by USB, mode switch set to **E** |
| Tape | TZe-compatible cassettes, 3.5, 6, 9 or 12 mm |

## Quick start

```bash
git clone <your-repo-url> PT1230PCSuite
cd PT1230PCSuite
./build-app.sh --install        # builds and copies the app to /Applications
open "/Applications/PT-1230PC Suite.app"
```

See **[INSTALL.md](INSTALL.md)** for step-by-step instructions, printer setup and troubleshooting. Instructions for using the app are in the app itself, under **Help → PT-1230PC Suite Help**, and in [`Resources/Help.md`](Resources/Help.md).

## Project layout

```
PT1230PCSuite/
├── Package.swift                    Swift Package Manager manifest
├── build-app.sh                     Builds the .app bundle (and optionally installs it)
├── Resources/
│   ├── AppIcon.icns                 App icon (copied into the bundle)
│   ├── AppIcon.png                  1024 px source of the icon
│   └── Help.md                      Help window content (copied into the bundle)
├── Sources/
│   ├── CPrinterUSB/                 C: USB access through IOKit
│   │   ├── include/printer_usb.h
│   │   └── printer_usb.c
│   └── PT1230PCSuite/               Swift / SwiftUI app
│       ├── PT1230PCSuiteApp.swift   Entry point, windows, menu commands
│       ├── ContentView.swift        Main window (editor, preview, status bar)
│       ├── HistoryView.swift        Print history sheet
│       ├── HelpView.swift           Help window (renders Help.md)
│       ├── LabelDesign.swift        Label model and its save format
│       ├── LabelStore.swift         History storage, file open/save, editor state
│       ├── LabelRenderer.swift      Design → 1-bit bitmap (text, images, frame)
│       ├── PrinterManager.swift     Printer detection, polling, print jobs
│       └── PrinterProtocol.swift    Raster command protocol and status decoding
├── docs/
│   └── DEVELOPMENT.md               Architecture, protocol notes, file format, how to extend
├── INSTALL.md                       Installation and troubleshooting
├── CREDITS.md                       Credits, references and trademark notices
└── CHANGELOG.md
```

## How it works (short version)

The label is rendered to a 1-bit bitmap at the printer's 180 dpi. That one bitmap drives both the preview and the print. The bitmap is then sent column by column using the printer's raster command set over a USB bulk pipe, opened with IOKit. See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for details.

## Contributing / future work

See [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) for how to build, debug and extend the app, including how to edit the help text. A list of possible next steps is there too.

## Credits

The printer protocol details are based on the open-source **ptouch-print** project by Dominic Radermacher (GPL-3.0) and on the manufacturer's published raster command references. PT-1230PC Suite is a separate implementation and contains no code from ptouch-print. Full credits are in **[CREDITS.md](CREDITS.md)**.

PT-1230PC Suite is an independent project. It is not affiliated with or endorsed by the printer's manufacturer. Product names are used only to identify compatible hardware; see [CREDITS.md](CREDITS.md#trademarks).

## License

No license has been chosen yet. Until a `LICENSE` file is added, all rights are reserved by the author(s). If you plan to publish this repository, add a license (for example MIT or Apache-2.0). Before publishing, also read the note about the app icon in [CREDITS.md](CREDITS.md#app-icon).
