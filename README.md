<div align="center">

# MacToast

A lightweight, zero-dependency SwiftUI + non-activating `NSPanel` floating toast and HUD library for macOS 13+.

[![macOS](https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square)](https://developer.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-6.0-orange?style=flat-square)](https://swift.org)
[![SPM](https://img.shields.io/badge/SPM-compatible-brightgreen?style=flat-square)](https://swift.org/package-manager/)
[![License](https://img.shields.io/badge/License-MIT-lightgrey?style=flat-square)](LICENSE)

English | [简体中文](README.zh-CN.md)

<br />

<img src="docs/assets/demo.gif" width="760" alt="MacToast Demo" />

</div>

## Features

- **Non-activating floating panel**: Uses `.borderless` + `.nonactivatingPanel`, `canBecomeKey = false`, `canBecomeMain = false`, `ignoresMouseEvents = true`, and `orderFrontRegardless()` so foreground apps never lose focus and clicks pass straight through.
- **Global & windowless ready**: Works from menu bar apps, global hotkeys, and background tasks even when no host window is visible.
- **Flexible screen placements**: Supports 9 screen positions (`.topLeft`, `.top`, `.topRight`, `.left`, `.center`, `.right`, `.bottomLeft`, `.bottom`, `.bottomRight`), plus `.cursor` and `.near(point:)`, using `visibleFrame` and automatic display-change adaptation.
- **Built-in styles + custom `@ViewBuilder`**: Semantic translucent banners (`.info`, `.success`, `.warning`, `.error`), compact icon HUDs (`ToastIconHUDView`), or any custom SwiftUI view.
- **Swift 6 & Reduce Motion ready**: Strict `@MainActor` isolation, monotonic `ContinuousClock` deadlines, coalescing support, re-entrancy-safe callbacks, and `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` animation adaptation.

## Requirements

- macOS 13.0+
- Swift 6.0+ / Xcode 16+

## Installation

Add `MacToast` via Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.3.0"),
]
```

> **Note**: If upgrading from `0.1.0`, note the breaking API cleanup (`ToastCenter` -> `Toast`, and removal of `ToastAnnouncement` / `announcement` / `accessibilityLabel`).

## Usage

### Quick Placement (`at:`)

```swift
import MacToast

Toast.show("Saved to clipboard", kind: .success)
Toast.show("Copied", kind: .success, at: .topRight)
Toast.show("Export finished", kind: .info, at: .bottomLeft, duration: .seconds(3))
Toast.show("Locked", at: .center(screen: targetScreen))

Toast.show(at: .cursor, duration: .seconds(1)) {
    ToastIconHUDView(systemImage: "checkmark", tint: .green)
}
```

### Full Options (`ToastOptions`)

```swift
import MacToast

Toast.show(
    "OCR result is empty.\nPlease manually select a language and try again.",
    kind: .warning,
    options: ToastOptions(
        placement: .topRight(screen: targetScreen),
        duration: .seconds(4),
        coalesceKey: "ocr.empty",
        maxWidth: 360,
        lineLimit: 4
    )
)

// Unlimited width (clamped only to screen visible frame) with strict single-line truncation:
Toast.show(
    "Long single-line status message that expands naturally across the screen",
    kind: .info,
    options: ToastOptions(maxWidth: nil, lineLimit: 1)
)

Toast.show(
    options: ToastOptions(
        placement: .near(point: anchorPoint, screen: targetScreen),
        duration: .seconds(1)
    )
) {
    ToastIconHUDView(systemImage: "checkmark", tint: .green)
}
```

### Available Placements (`ToastPlacement`)

| Placement | Description |
|---|---|
| `.topLeft` / `.top` / `.topRight` | Top edge corners and center (below menu bar & notch) |
| `.left` / `.center` / `.right` | Vertical middle (left, center, right) |
| `.bottomLeft` / `.bottom` / `.bottomRight` | Bottom edge corners and center (above Dock) |
| `.cursor` | Anchored near current mouse cursor |
| `.near(point:screen:)` | Anchored near a `CGPoint` in AppKit global screen coordinates |

Every screen-based placement also accepts an optional target screen, e.g. `.topRight(screen: targetScreen)`.

### Scoped Instance & Manual Dismissal

```swift
import MacToast

@MainActor
final class FeatureController {
    private let toast = Toast()

    func run() {
        let handle = toast.show("Working...", kind: .info, at: .bottomRight, duration: .seconds(10))
        // Later:
        toast.dismiss(handle)
    }
}
```

### Runtime Behavior

- **Width & line control**: `ToastOptions.maxWidth` defaults to `420pt` (clamped to the screen's `visibleFrame`); pass `nil` to disable the fixed cap so banners expand naturally up to the available screen width. `ToastOptions.lineLimit` (and `ToastBannerView(lineLimit:)`) defaults to `8`; pass `1` for strict single-line tail truncation or `nil` for height-bounded unlimited lines.
- **Duration clamping**: Effective durations are clamped to `[0.5s, 30s]`. When `duration` is `nil`, string-based `Toast.show` uses `2s` for `.info`/`.success` and `4s` for `.warning`/`.error`, while custom view `Toast.show` defaults to `2s`.
- **Coalescing (`coalesceKey`)**: Repeated calls with the same `coalesceKey` on the same screen and placement region (and within `4pt` for anchored placements) within `coalesceWindow` from the initial presentation extend the active deadline while keeping the existing view and handle. Providing `onDismiss` on either the active or incoming toast bypasses coalescing.
- **Invalid inputs**: Empty/whitespace-only strings, non-finite anchor coordinates, or unresolvable screens synchronously invoke `onDismiss?(.dismissed)` and return an unbound `ToastHandle` without disturbing an active toast.
- **Scoped instances**: Retain any self-constructed `Toast()` instance while its toast is visible. Deallocating it cancels pending timers and closes its panel without invoking `onDismiss`.

## Running & Debugging in Xcode

Open `MacToast.xcodeproj` at the repository root and select the `MacToastDemo` scheme (`⌘R`) to run the native macOS demo app, inspect the view hierarchy, and set breakpoints directly in `Sources/MacToast`.

## Objective-C Interop

`MacToast` intentionally stays pure Swift without `@objc` symbols so its API remains idiomatic. In mixed Swift/Objective-C apps, expose a thin `@objc` adapter in your app target that forwards calls on `@MainActor` to `Toast`.

## License

MIT License. See [LICENSE](LICENSE).
