# Installing PT-1230PC Suite

PT-1230PC Suite is distributed as source code and built on your own Mac. This takes a few minutes the first time.

## 1. Install the build tools

You need Apple's Swift compiler. Either of these works:

- **Command Line Tools** (small download, about 1 GB). Open Terminal and run:
  ```bash
  xcode-select --install
  ```
  Then follow the dialog.
- **Xcode** from the Mac App Store. This is a much larger download and isn't required.

Check that the tools work:

```bash
swift --version
```

## 2. Get the source

From git:

```bash
git clone <your-repo-url> PT1230PCSuite
cd PT1230PCSuite
```

Or unzip a source archive and `cd` into the `PT1230PCSuite` folder.

## 3. Build

```bash
./build-app.sh
```

This compiles the app and creates `build/PT-1230PC Suite.app`. To build and also copy the app to `/Applications`:

```bash
./build-app.sh --install
```

If you get `permission denied`, make the script executable first: `chmod +x build-app.sh`.

The first build takes a minute or two. You may see this line, which is harmless:
`ld: warning: search path '…/Developer/Library/Frameworks' not found`

The app is ad-hoc signed and built on your Mac, so Gatekeeper doesn't block it. If you copy the app to another Mac and macOS refuses to open it, right-click it and choose **Open**, or build it on that Mac.

## 4. Set up the printer

1. **Turn the printer off.**
2. Set the slide switch on the back to **E**.
   - **E** is normal printer mode, which this app needs.
   - **EL** is "Editor Lite" mode, where the printer appears as a USB drive containing Windows software. The app detects this and tells you to switch.
3. Insert a TZe tape cassette (3.5, 6, 9 or 12 mm) and close the cover.
4. Connect the USB cable to your Mac and turn the printer on.
5. On Apple Silicon laptops, macOS may ask **"Allow accessory to connect?"** Click **Allow**.
6. Open **PT-1230PC Suite**. The status bar should turn green and show something like "PT-1230PC ready · 12 mm laminated · black on white".

For help with using the app, choose **Help → PT-1230PC Suite Help** (⌘?).

You don't need to add the printer in System Settings → Printers & Scanners. The app talks to it directly.

## 5. Updating

```bash
cd PT1230PCSuite
git pull
./build-app.sh --install
```

Your print history (in `~/Library/Application Support/PT-1230PC Suite/History`) and saved `.ptlabel` files are kept. History from earlier builds (when the app was called "P-touch Labeler") is moved to the new location automatically the first time the app starts.

## Uninstalling

```bash
rm -rf "/Applications/PT-1230PC Suite.app"
rm -rf ~/Library/Application\ Support/PT-1230PC\ Suite   # print history (optional)
```

## Troubleshooting

| Problem | What to try |
|---|---|
| **"PT-1230PC not connected"** | Check the cable and that the printer is on. Try another USB port, or a USB-C adapter that passes data (not a charge-only cable). Open  → About This Mac → More Info → System Report → USB and look for a device with Vendor ID `0x04f9` and Product ID `0x202c`. |
| **"Printer is in Editor Lite (EL) mode"** | Turn the printer off, move the switch to **E**, and turn it on again. |
| **"Another app or driver is using the printer"** | Quit other label software, and check that no print job is stuck in a printer queue for it in System Settings. Then unplug the printer and plug it back in. |
| **Status doesn't change after swapping tape** | Click the **Refresh** button (circular arrow). |
| **"…tape is loaded, but the label was laid out for…"** | The app found a different tape width than the one the label was laid out for. It has updated the preview, so check it and print again. |
| **Prints are faint or have gaps** | Replace the batteries or use the AC adapter. The status bar warns when batteries are weak. Also clean the print head, as described in the printer's manual. |
| **Icon doesn't appear in Finder or the Dock** | macOS caches icons. Quit the app, run `touch "/Applications/PT-1230PC Suite.app"`, and reopen it. |
| **Build error: `external macro implementation type 'SwiftUIMacros…' could not be found`** | Something in the code uses a SwiftUI macro such as `@State`, which needs full Xcode. Either install Xcode and run `sudo xcode-select -s /Applications/Xcode.app`, or avoid the macro (see docs/DEVELOPMENT.md). |
| **Build error after updating macOS or the tools** | Delete the build cache and rebuild: `rm -rf .build build && ./build-app.sh`. |
