# ``MacToast``

A lightweight, zero-dependency SwiftUI and non-activating `NSPanel` floating toast library for macOS 13+.

## Overview

`MacToast` renders transient banners and compact HUDs in a borderless, non-activating `NSPanel` (`canBecomeKey = false`, `canBecomeMain = false`, `ignoresMouseEvents = true`) ordered via `orderFrontRegardless()`. Foreground applications keep keyboard focus and clicks pass directly through the toast panel.

### Placements & Coordinate Contract

- Use ``ToastPlacement`` screen positions (`.topLeft`, `.top`, `.topRight`, `.left`, `.center`, `.right`, `.bottomLeft`, `.bottom`, `.bottomRight`) directly via `Toast.show(..., at: .topRight)` or `ToastOptions(placement:)`.
- All `CGPoint` anchors passed to ``ToastPlacement/near(point:screen:)`` must use **AppKit global screen coordinates** (bottom-left origin of the primary display, matching `NSEvent.mouseLocation` and `NSScreen.frame`) with finite values.
- Panels are constrained within the resolved screen's `visibleFrame`, automatically clearing the menu bar, Dock, and hardware notch, and adapting if display parameters change while visible.
- Configure ``ToastOptions/maxWidth`` (default `420`, or `nil` to expand up to the screen's available width) and ``ToastOptions/lineLimit`` (default `8`, `1` for single-line truncation, or `nil` for height-bounded wrapping) to control banner sizing.

### Concurrency, Lifetime & Objective-C Interop

- ``Toast`` is isolated to `@MainActor`. Use static convenience methods (`Toast.show(...)`, `Toast.dismiss(_:)`, `Toast.dismissAll()`) for global presentations backed by `Toast.shared`, or retain a dedicated `Toast()` instance for scoped lifecycles.
- Display durations are clamped to `[0.5s, 30s]`. Coalescing via `coalesceKey` extends the active deadline within `coalesceWindow` from initial presentation when no `onDismiss` handler is attached.
- For mixed Swift/Objective-C apps, keep your app's `@objc` bridge in the app target and forward calls on `@MainActor` to `Toast`.
