# PT-1230PC Suite Help

PT-1230PC Suite designs and prints labels on a PT-1230PC label printer connected to your Mac by USB. It doesn't need a printer driver. The app talks to the printer directly.

## Getting started

1. Turn the printer **off** and set the slide switch on the back to **E**.
2. Insert a tape cassette (3.5, 6, 9 or 12 mm) and close the cover.
3. Connect the USB cable and turn the printer on. If macOS asks **Allow accessory to connect?**, click **Allow**.
4. The status bar at the top of the window turns **green** and shows the loaded tape, for example *12 mm laminated · black on white*.
5. Type your text, check the preview, and click **Print** (⌘P).
6. When the tape stops feeding, press the cutter lever on the printer to cut the label.

You don't need to add the printer in System Settings → Printers & Scanners.

## The status bar

The coloured dot shows whether you can print:

| Colour | Meaning |
|---|---|
| Green | Ready to print |
| Blue | Printing |
| Orange | Needs attention: for example no tape, cover open, or the switch is on **EL** |
| Red | Printer not found, or it couldn't be opened |

The line under the title gives details, such as the tape type and colours or a weak-battery warning. The app checks the printer every few seconds. Click the **Refresh** button (circular arrow) to check straight away.

The buttons on the right are **New**, **Open**, **Save**, **History**, **Help** and **Refresh**.

## Text labels

- Choose **Text** at the top of the **Content** section and type in the box. Press Return to start a new line.
- **Font**: any font installed on your Mac. **Bold** and **Italic** use the font's own bold and italic styles where it has them.
- **Fit text to tape height**: when on, the text is sized automatically to fill the tape. Turn it off to set the size yourself with the slider.

### Alignment

- With one line, use **Align** to place it left, centre or right.
- With several lines, each line has its own alignment control, shown next to a preview of that line. **Align all** sets every line at once.
- Alignment settings belong to line positions, not to the text. If you add a line above existing lines, check the alignments again.

## Image labels

- Choose **Image**, then **Choose Image…** and pick a PNG, JPEG, PDF or other image file.
- The image is scaled to the tape height and converted to pure black and white. Dark areas print, light areas don't.
- Simple, high-contrast artwork works best, such as logos, icons and line drawings. Photos usually print as solid blobs.
- **Align** places the image when you use a fixed label length.

## Tape and layout

- **Tape width** follows the cassette in the printer automatically. You can change it to lay out a label for a different tape, but the app checks the real tape before printing.
- **Fixed label length**: turn it on to make the label an exact length (10–200 mm). If the text or image is too long, it's shrunk to fit. If it's shorter, it's placed using the alignment setting.
- **End margins**: blank space at both ends of the label, inside any fixed length.
- **Invert**: prints white on black. Everything, including the frame and margins, is reversed.
- **Copies**: prints several identical labels one after another. The printer feeds each one out for cutting.

## Frames

- In the **Frame** section, choose **Square** or **Rounded** to draw a border around the label.
- **Line thickness** is in printer dots. One dot is about 0.14 mm.
- **Gap to content** is the space between the frame and the text or image. Text shrinks to fit inside the frame.

## Preview and printing

- The preview shows **exactly** what will print, dot for dot, scaled to fit the window. Long labels shrink so they're always shown in full.
- The length shown under the preview is the printed part of the label. The printer always feeds about **2.5 cm of blank tape** before each label, because of where its print head sits. That lead-in isn't included in the length.
- If the loaded tape is a different width from the label's layout, nothing is printed. The preview switches to the real tape so you can check it, and you print again.

## Print history

- Every label you print is saved automatically. Open the history with **History** in the toolbar, or **File → Print History…** (⌘Y).
- Each entry shows a thumbnail, when it was last printed, the tape width and how many copies have been printed.
- Type in **Search** to filter by text or image name.
- Click **Use**, or double-click an entry, to load it into the editor. It's laid out for the tape currently in the printer.
- The trash button removes one entry. **Clear History…** removes them all. Label files you saved yourself aren't affected.
- Printing the same label again updates its entry rather than adding a duplicate.

## Saving and opening labels

- **File → Save Label** (⌘S) saves the current label as a `.ptlabel` file. After the first save, ⌘S saves to the same file, and the window title shows its name.
- **File → Save Label As…** (⌘⇧S) saves a copy under a new name.
- **File → Open Label…** (⌘O) opens a saved label.
- **File → New Label** (⌘N) starts a blank label.
- Images are stored inside the file, so a label file can be copied to another Mac.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘N | New label |
| ⌘O | Open a label file |
| ⌘S | Save label |
| ⌘⇧S | Save label as |
| ⌘Y | Print history |
| ⌘P | Print |
| ⌘? | This help |

## Troubleshooting

### "PT-1230PC not connected"
Check the USB cable and that the printer is on. Try another USB port or adapter. Some USB-C cables only carry power, not data.

### "Printer is in Editor Lite (EL) mode"
Turn the printer off, move the switch on the back from **EL** to **E**, and turn it on again.

### "Another app or driver is using the printer"
Quit any other label software. Then unplug the printer and plug it back in.

### "The printer is attached but its USB interface isn't available"
Unplug the printer, turn it off and on, and plug it in again. If it keeps happening, report it together with the number of interfaces the message mentions.

### Status doesn't change after swapping tape
Click **Refresh**.

### Faint or patchy printing
Replace the batteries or use the AC adapter. The status bar warns when the batteries are weak. Clean the print head with a cotton swab, following the printer's manual.

### Text is very small
A fixed label length, a thick frame or large margins leave less room. The text shrinks to fit the space that's left. Increase the length or reduce the margins.

## About

PT-1230PC Suite is an independent project. It isn't affiliated with or endorsed by the printer's manufacturer. For credits and licence information, see the project's README and CREDITS files.
