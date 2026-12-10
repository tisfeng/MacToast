# ``MacToast``

A lightweight, zero-dependency SwiftUI and non-activating `NSPanel` floating toast library for macOS 13+.

## Overview

`MacToast` renders transient banners and compact HUDs in a borderless, non-activating `NSPanel` (`canBecomeKey = false`, `ignoresMouseEvents = true`) ordered via `orderFrontRegardless()`. Foreground applications keep keyboard focus and clicks pass directly through the toast panel.

### Coordinate Contract

- All `CGPoint` anchors passed to ``ToastPlacement/near(point:screen:)`` must use **AppKit global screen coordinates** (bottom-left origin of the primary display, matching `NSEvent.mouseLocation` and `NSScreen.frame`).
- Panels are constrained within the resolved screen's `visibleFrame`, automatically clearing the menu bar, Dock, and hardware notch.

### Concurrency & Objective-C Interop

- ``ToastCenter`` is isolated to `@MainActor`.
- For mixed Swift/Objective-C apps, keep your app's `@objc` bridge in the app target and forward calls on `@MainActor` to `ToastCenter.shared`.
