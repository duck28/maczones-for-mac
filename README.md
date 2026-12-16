<p align="center"><img src="Resources/Branding/zonesmith-icon.png" width="128" alt="Zonesmith"></p>

# Zonesmith for Mac

A native macOS window manager combining **PowerToys FancyZones** custom layouts with **Magnet-style** edge snapping and global keyboard shortcuts, written in Swift, SwiftUI, and AppKit.

Zonesmith was called **MacZones** until version 1.2.0. Your layouts and settings carry over automatically the first time you open Zonesmith.

## Features

- **Edge & Corner Drag Snapping (no modifier needed):** Drag any window to the left or right edge for halves, the top edge to maximize, the four corners for quarters, or the bottom edge for thirds—with a live translucent preview.
- **Custom FancyZones Overlays:** Hold **Shift (`⇧`)** while dragging any window to reveal your display's custom snap zones. Hold **Shift + Option (`⇧⌥`)** to span a window across multiple adjacent zones.
- **Built-in Presets & Visual Layout Editor:** Includes Priority Grid (25/50/25), Columns (2 & 3), Main + Stack, Grid (2×2), Rows (2), and Triple Stack—plus an interactive canvas to duplicate, drag, resize, snap to a 5% grid, and split zones horizontally or vertically.
- **Per-Display Layouts:** Assign independent layouts to each connected monitor with instant on-screen preview flashes.
- **Global Keyboard Shortcuts:**
  - `⌃⌥←` / `⌃⌥→` / `⌃⌥↑` / `⌃⌥↓` — Left / Right / Top / Bottom Half (switchable in Settings to FancyZones cycle mode)
  - `⌃⌥U` / `⌃⌥I` / `⌃⌥J` / `⌃⌥K` — Top-Left / Top-Right / Bottom-Left / Bottom-Right quarters
  - `⌃⌥D` / `⌃⌥F` / `⌃⌥G` — Left / Center / Right third
  - `⌃⌥E` / `⌃⌥T` — First / Last two-thirds
  - `⌃⌥C` / `⌃⌥⏎` — Center / Maximize
  - `⌃⌥⌫` or `⌃⌥Z` — Restore pre-snap window frame (Undo)
  - `⌃⌥1` … `⌃⌥9` — Snap directly to FancyZone 1–9
  - `⌃⌥[` / `⌃⌥]` — Cycle previous / next FancyZone
  - `⌃⌥⌘←` / `⌃⌥⌘→` — Move active window to previous / next display
  - `⌃⌥⇧E` — Open Layout Editor & Settings
- **Unobtrusive Menu Bar App:** Supports **Launch at Login** (`SMAppService`) and an option to **hide the menu bar icon** (press `⌃⌥⇧E` or reopen Zonesmith from Spotlight anytime to open Settings).

## Download and install

Requires macOS 14 or later, on Apple silicon or Intel (universal binary).

1. Download `Zonesmith-<version>-mac.dmg` from the [latest release](https://github.com/duck28/zonesmith-for-mac/releases/latest).
2. Open the disk image and drag **Zonesmith** to **Applications**.
3. Open Zonesmith and grant **Accessibility** permission in **System Settings › Privacy & Security › Accessibility** so Zonesmith can detect window drags and move/resize windows.

### The app is not signed or notarized

Release builds are ad-hoc signed, not signed with an Apple Developer ID or notarized by Apple. When you open Zonesmith for the first time, Gatekeeper may say Apple could not verify it is free of malware:

1. Click **Done**.
2. Open **System Settings › Privacy & Security**, scroll down to the message about Zonesmith, and click **Open Anyway**.

Alternatively, remove the quarantine flag in Terminal: `xattr -dr com.apple.quarantine /Applications/Zonesmith.app`.

## Build from source

Needs macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`); Xcode itself isn't required.

```bash
./build.sh
```

This builds a universal app (Apple silicon and Intel) at `build/Zonesmith.app` and a disk image at `build/Zonesmith.dmg`.

- `./build.sh debug` builds a debug app without the disk image.
- `swift test` runs the unit tests.
- `./build/Zonesmith.app/Contents/MacOS/Zonesmith --self-test` runs the live runtime self-test suite.

## Code

| Part | File |
| --- | --- |
| Core models & presets | `Sources/ZonesmithCore/ZoneModels.swift` |
| Coordinate transforms & geometry | `Sources/ZonesmithCore/CoordinateGeometry.swift` |
| Standard snapping & edge detection | `Sources/ZonesmithCore/StandardSnapping.swift` |
| App entry point, status item & self-test | `Sources/Zonesmith/ZonesmithApp.swift` |
| Central state & actions | `Sources/Zonesmith/State/ZoneManager.swift` |
| Accessibility window engine | `Sources/Zonesmith/Services/AccessibilityWindowEngine.swift` |
| Drag monitor & overlay controller | `Sources/Zonesmith/Services/DragSnapController.swift`, `ZoneOverlayController.swift` |
| Global hotkeys & Launch at Login | `Sources/Zonesmith/Services/HotKeyController.swift`, `LaunchAtLoginManager.swift` |
| Menu bar UI & visual layout editor | `Sources/Zonesmith/Views/MenuBarView.swift`, `LayoutEditorView.swift` |

## License

MIT — see [LICENSE](LICENSE).
