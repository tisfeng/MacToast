# ``MacToast``

A lightweight, zero-dependency SwiftUI and non-activating `NSPanel` floating toast library for macOS 13+.

## Overview

`MacToast` renders transient banners and compact HUDs in a borderless, non-activating `NSPanel` (`canBecomeKey = false`, `canBecomeMain = false`, `ignoresMouseEvents = true`) ordered via `orderFrontRegardless()`. Foreground applications keep keyboard focus and clicks pass directly through the toast panel.

### Placements & Coordinate Contract

- Use ``ToastPlacement`` screen positions (`.topLeft`, `.top`, `.topRight`, `.left`, `.center`, `.right`, `.bottomLeft`, `.bottom`, `.bottomRight`) directly via `Toast.show(..., at: .topRight)` or `ToastOptions(placement:)`. Every screen-based placement also accepts an optional target screen, e.g. `.topRight(screen: targetScreen)`.
- All `CGPoint` anchors passed to ``ToastPlacement/near(point:screen:)`` must use **AppKit global screen coordinates** (bottom-left origin of the primary display, matching `NSEvent.mouseLocation` and `NSScreen.frame`) with finite values.
- Panels are constrained within the resolved screen's `visibleFrame`, automatically clearing the menu bar, Dock, and hardware notch, and adapting if display parameters change while visible.

### Advanced Configuration (`ToastOptions`)

```swift
import MacToast

Toast.show(
    "OCR result is empty.\nPlease manually select a language and try again.",
    kind: .warning,
    options: ToastOptions(
        placement: .topRight(screen: targetScreen),
        duration: .seconds(4),
        coalesceKey: "ocr.empty",
        coalesceWindow: .milliseconds(400),
        maxWidth: 360,
        lineLimit: 4
    )
)

// Custom view anchored near explicit AppKit global screen coordinates
Toast.show(
    options: ToastOptions(
        placement: .near(point: anchorPoint, screen: targetScreen),
        duration: .seconds(1)
    )
) {
    ToastIconHUDView(systemImage: "checkmark", tint: .green)
}
```

- ``ToastOptions/maxWidth`` defaults to `420pt` (clamped to the screen's `visibleFrame`); pass `nil` to disable the fixed cap so content expands naturally up to the screen's available width. Non-finite or non-positive values fall back to `420pt`.
- ``ToastOptions/lineLimit`` (and ``ToastBannerView``) defaults to `8`; pass `1` for strict single-line tail truncation or `nil` for unlimited lines bounded by the screen's available height. Non-positive values are clamped to `1`. Ignored for custom SwiftUI views.

### Runtime Contracts

- **Single active toast per presenter**: By default, presenting a new toast replaces any active toast on that ``Toast`` instance and invokes its `onDismiss` handler with ``ToastDismissReason/replaced``.
- **Duration defaults & clamping**: Effective display durations are clamped to `[0.5s, 30s]`. When `duration` is `nil`, string-based `Toast.show` defaults to `2s` for `.info`/`.success` and `4s` for `.warning`/`.error`, while custom view `Toast.show` defaults to `2s`.
- **Coalescing (`coalesceKey`)**: Repeated calls with the same `coalesceKey`, matching resolved screen and placement region (within `4pt` for anchored placements), arriving within `coalesceWindow` (default `400ms`) measured from the initial presentation extend the active deadline while preserving the existing view and handle. Providing `onDismiss` on either the active or incoming toast bypasses coalescing.
- **Invalid inputs**: Empty/whitespace-only strings, non-finite anchor coordinates, or unresolvable screens synchronously invoke `onDismiss?(.dismissed)` and return an unbound ``ToastHandle`` without disturbing an active toast.
- **Reduce Motion**: Honors `NSWorkspace.shared.accessibilityDisplayShouldReduceMotion` for presentation and dismissal transitions.

### Scoped Instances & Objective-C Interop

``Toast`` is isolated to `@MainActor`. Use static convenience methods (`Toast.show(...)`, `Toast.dismiss(_:)`, `Toast.dismissAll()`) for global presentations backed by `Toast.shared`, or retain a dedicated `Toast()` instance for scoped lifecycles:

```swift
import MacToast

@MainActor
final class FeatureController {
    private let toast = Toast()

    func run() {
        let handle = toast.show("Working...", kind: .info, at: .bottomRight, duration: .seconds(10))
        // Dismiss manually when finished:
        toast.dismiss(handle)
    }
}
```

Retain any self-constructed `Toast()` instance while its toast is visible; deallocating it cancels pending timers and closes its panel without invoking `onDismiss`.

For mixed Swift/Objective-C apps, `MacToast` stays pure Swift without `@objc` symbols; keep a thin `@objc` adapter in your app target that forwards calls on `@MainActor` to `Toast`.

### Migration from 0.1.0

When upgrading from `0.1.0`:
- `ToastCenter` was renamed to `Toast`.
- `ToastAnnouncement`, `announcement`, and `accessibilityLabel` parameters were removed.
