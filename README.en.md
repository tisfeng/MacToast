<div align="center">

# MacToast

Lightweight, zero-dependency floating toasts and HUDs for macOS that never steal focus.

[![macOS](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange?style=flat-square)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen?style=flat-square)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)](LICENSE)

[简体中文](README.md) | English

<br />

<img src="docs/assets/demo.gif" width="760" alt="MacToast Demo" />

</div>

## Features

- **Never steals focus**: Appears without interrupting the active app, and mouse clicks pass straight through.
- **Works without windows**: Ideal for menu bar apps, global shortcuts, and background tasks.
- **Flexible positioning**: 9 screen positions, near the cursor, or custom coordinates — automatically avoiding the menu bar, Dock, and notch.
- **Ready to use & customizable**: 4 built-in banner styles, a compact icon HUD, or any custom SwiftUI view.

## Installation

Requires macOS 13+, Swift 6.0+, and Xcode 16+.

Add `MacToast` to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.4.0"),
]
```

Or add it in Xcode via **File → Add Package Dependencies…** using the repository URL.

## Usage

### Basic & Styles

```swift
import MacToast

Toast.show("Syncing...")
Toast.show("Saved to clipboard", kind: .success)
Toast.show("Storage is almost full", kind: .warning)
Toast.show("Network connection failed", kind: .error)
```

Call from `@MainActor`. By default, toasts appear at the top of the screen, replace any active toast, and dismiss automatically.

### Position & Duration

```swift
Toast.show("Export finished", kind: .success, at: .topRight, duration: .seconds(3))
```

Available placements: `.topLeft`, `.top`, `.topRight`, `.left`, `.center`, `.right`, `.bottomLeft`, `.bottom`, `.bottomRight`, `.cursor`, and `.near(point:)`.

### Icon HUD & Custom View

```swift
// Default icon HUD near the mouse cursor (40×40 pt)
Toast.show(at: .cursor, duration: .seconds(1)) {
    ToastIconHUDView(systemImage: "checkmark")
}

// Lightweight shadowless compact HUD (26×26 pt)
Toast.show(
    options: ToastOptions(placement: .cursor, duration: .seconds(1), hasShadow: false)
) {
    ToastIconHUDView(systemImage: "checkmark", size: .compact)
}

// Any custom SwiftUI view
Toast.show(at: .bottom, duration: .seconds(2)) {
    Label("AirPods Connected", systemImage: "airpodspro")
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
}
```

`ToastIconHUDView` provides two size presets via `ToastIconHUDSize`: `.regular` (`40×40 pt`, default) and `.compact` (`26×26 pt`).

### Width & Line Limit

```swift
Toast.show(
    "A longer message with a custom width and line cap.",
    kind: .info,
    options: ToastOptions(maxWidth: 360, lineLimit: 2)
)

// Expand naturally up to screen width, single-line truncation
Toast.show("Single-line status message", options: ToastOptions(maxWidth: nil, lineLimit: 1))
```

### Window Level

```swift
// Uses .popUpMenu by default so toasts stay above floating and modal panels
Toast.show("Saved")

// Customize the panel window level when needed (e.g. .floating)
Toast.show(
    "Lower-level notice",
    options: ToastOptions(windowLevel: .floating)
)
```

`windowLevel` defaults to `.popUpMenu` while preserving non-activating and click-through panel behavior. Coalesced presentations (`coalesceKey`) keep the existing view and `ToastHandle` while syncing to the latest requested level; lower levels may be occluded by higher-level windows.

### Panel Shadow

```swift
// System window shadow is enabled by default (hasShadow: true)
Toast.show("Saved")

// Disable system shadow for compact HUDs or minimal overlays
Toast.show(
    options: ToastOptions(placement: .cursor, duration: .seconds(1), hasShadow: false)
) {
    ToastIconHUDView(systemImage: "checkmark", size: .compact)
}
```

`hasShadow` defaults to `true`. Reused panels and coalesced presentations (`coalesceKey`) automatically sync and invalidate shadow state to match the latest requested value.

### Manual Dismissal

```swift
let handle = Toast.show("Working...", at: .bottom, duration: .seconds(10))

Toast.dismiss(handle) // or Toast.dismissAll()
```

## Demo

Open `MacToast.xcodeproj`, select the `MacToastDemo` scheme, and press `⌘R` to try the interactive demo app.

## License

MIT License. See [LICENSE](LICENSE).
