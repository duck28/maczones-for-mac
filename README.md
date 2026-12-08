<p align="center"><img src="Resources/Branding/maczones-icon.png" width="128" alt="MacZones"></p>

# MacZones for Mac

A native macOS window manager combining **PowerToys FancyZones** custom layouts with **Magnet-style** edge snapping and global keyboard shortcuts, written in Swift, SwiftUI, and AppKit.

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
- **Unobtrusive Menu Bar App:** Supports **Launch at Login** (`SMAppService`) and an option to **hide the menu bar icon** (press `⌃⌥⇧E` or reopen MacZones from Spotlight anytime to open Settings).

## Download and install

Requires macOS 14 or later, on Apple silicon or Intel (universal binary).

1. Download `MacZones-<version>-mac.dmg` from the [latest release](https://github.com/duck28/maczones-for-mac/releases/latest).
2. Open the disk image and drag **MacZones** to **Applications**.
3. Open MacZones and grant **Accessibility** permission in **System Settings › Privacy & Security › Accessibility** so MacZones can detect window drags and move/resize windows.

### The app is not signed or notarized

Release builds are ad-hoc signed, not signed with an Apple Developer ID or notarized by Apple. When you open MacZones for the first time, Gatekeeper may say Apple could not verify it is free of malware:

1. Click **Done**.
2. Open **System Settings › Privacy & Security**, scroll down to the message about MacZones, and click **Open Anyway**.

Alternatively, remove the quarantine flag in Terminal: `xattr -dr com.apple.quarantine /Applications/MacZones.app`.

## Build from source

Needs macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`); Xcode itself isn't required.

```bash
./build.sh
```

This builds a universal app (Apple silicon and Intel) at `build/MacZones.app` and a disk image at `build/MacZones.dmg`.

- `./build.sh debug` builds a debug app without the disk image.
- `swift test` runs the unit tests.
- `./build/MacZones.app/Contents/MacOS/MacZones --self-test` runs the live runtime self-test suite.

## Code

| Part | File |
| --- | --- |
| Core models & presets | `Sources/MacZonesCore/ZoneModels.swift` |
| Coordinate transforms & geometry | `Sources/MacZonesCore/CoordinateGeometry.swift` |
| Standard snapping & edge detection | `Sources/MacZonesCore/StandardSnapping.swift` |
| App entry point, status item & self-test | `Sources/MacZones/MacZonesApp.swift` |
| Central state & actions | `Sources/MacZones/State/ZoneManager.swift` |
| Accessibility window engine | `Sources/MacZones/Services/AccessibilityWindowEngine.swift` |
| Drag monitor & overlay controller | `Sources/MacZones/Services/DragSnapController.swift`, `ZoneOverlayController.swift` |
| Global hotkeys & Launch at Login | `Sources/MacZones/Services/HotKeyController.swift`, `LaunchAtLoginManager.swift` |
| Menu bar UI & visual layout editor | `Sources/MacZones/Views/MenuBarView.swift`, `LayoutEditorView.swift` |

## License

MIT — see [LICENSE](LICENSE).
