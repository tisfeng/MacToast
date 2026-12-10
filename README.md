# MacToast

A lightweight, zero-dependency SwiftUI + non-activating `NSPanel` floating toast and HUD library for macOS 13+.

## Features

- **Non-activating floating panel**: Uses `.borderless` + `.nonactivatingPanel`, `canBecomeKey = false`, `ignoresMouseEvents = true`, and `orderFrontRegardless()` so foreground apps never lose focus and clicks pass straight through.
- **Global & windowless ready**: Works from menu bar apps, global hotkeys, and background tasks even when no host window is visible.
- **Multi-screen & notch safe**: Resolves target screens by explicit `NSScreen`, anchor point, or cursor position using `visibleFrame` and edge-flip clamping.
- **Two built-in styles + custom `@ViewBuilder`**: Semantic translucent banners (`.info`, `.success`, `.warning`, `.error`) and compact icon HUDs (`ToastIconHUDView`), or any custom SwiftUI view.
- **Swift 6 & Accessibility ready**: Strict `@MainActor` isolation, monotonic `ContinuousClock` timers, coalescing support, Reduce Motion adaptation, and VoiceOver announcements.

## Requirements

- macOS 13.0+
- Swift 6.0+ / Xcode 16+

## Installation

Add `MacToast` via Swift Package Manager:

```swift
dependencies: [
    .package(url: "https://github.com/tisfeng/MacToast.git", from: "0.1.0"),
]
```

## Usage

### Semantic Banner

```swift
import MacToast

ToastCenter.shared.show("Saved to clipboard", kind: .success)

ToastCenter.shared.show(
    "OCR result is empty.\nPlease manually select a language and try again.",
    kind: .warning,
    options: ToastOptions(
        placement: .top(screen: targetScreen),
        duration: .seconds(4)
    )
)
```

### Near-Cursor / Action HUD

```swift
import MacToast

ToastCenter.shared.show(
    options: ToastOptions(
        placement: .near(point: anchorPoint, screen: targetScreen),
        duration: .seconds(1),
        announcement: .text("Copied to clipboard")
    )
) {
    ToastIconHUDView(
        systemImage: "checkmark",
        tint: .green,
        accessibilityLabel: "Copied to clipboard"
    )
}
```

### Objective-C Interop

`MacToast` intentionally stays pure Swift without `@objc` symbols so its API remains idiomatic. In mixed Swift/Objective-C apps, expose a thin `@objc` adapter in your app target that maps your Objective-C calls to `ToastCenter.shared`.

## License

MIT License. See [LICENSE](LICENSE).
