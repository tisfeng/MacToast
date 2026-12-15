//
//  ToastOptions.swift
//  MacToast
//

import AppKit
import SwiftUI

/// Semantic visual style for built-in toast banners.
public enum ToastKind: Sendable, Hashable {
    case info
    case success
    case warning
    case error

    var symbolName: String {
        switch self {
        case .info:
            "info.circle.fill"
        case .success:
            "checkmark.circle.fill"
        case .warning:
            "exclamationmark.triangle.fill"
        case .error:
            "xmark.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .info:
            .blue
        case .success:
            .green
        case .warning:
            .orange
        case .error:
            .red
        }
    }

    var defaultDuration: Duration {
        switch self {
        case .info, .success:
            .seconds(2)
        case .warning, .error:
            .seconds(4)
        }
    }
}

/// Internal screen-aligned anchor grid for non-coordinate placements.
enum ToastScreenPosition: Equatable, Sendable {
    case topLeft
    case top
    case topRight
    case left
    case center
    case right
    case bottomLeft
    case bottom
    case bottomRight
}

/// Target placement strategy for a floating toast panel.
public enum ToastPlacement {
    /// Top-left corner of `screen` (within `visibleFrame`).
    case topLeft(screen: NSScreen? = nil)
    /// Top-centered on `screen` (below the menu bar and hardware notch).
    case top(screen: NSScreen? = nil)
    /// Top-right corner of `screen` (within `visibleFrame`).
    case topRight(screen: NSScreen? = nil)
    /// Vertically centered on the left edge of `screen`.
    case left(screen: NSScreen? = nil)
    /// Centered inside `screen`.
    case center(screen: NSScreen? = nil)
    /// Vertically centered on the right edge of `screen`.
    case right(screen: NSScreen? = nil)
    /// Bottom-left corner of `screen` (within `visibleFrame`).
    case bottomLeft(screen: NSScreen? = nil)
    /// Bottom-centered on `screen` (above the Dock when visible).
    case bottom(screen: NSScreen? = nil)
    /// Bottom-right corner of `screen` (within `visibleFrame`).
    case bottomRight(screen: NSScreen? = nil)
    /// Anchored near `point` in AppKit global coordinates, optionally preferring `screen`.
    case near(point: CGPoint, screen: NSScreen? = nil)
    /// Anchored near the current mouse cursor, optionally preferring `screen`.
    case cursor(screen: NSScreen? = nil)

    /// Top-left corner of the resolved screen.
    public static var topLeft: ToastPlacement { .topLeft(screen: nil) }
    /// Top-centered on the resolved screen.
    public static var top: ToastPlacement { .top(screen: nil) }
    /// Top-right corner of the resolved screen.
    public static var topRight: ToastPlacement { .topRight(screen: nil) }
    /// Left-centered on the resolved screen.
    public static var left: ToastPlacement { .left(screen: nil) }
    /// Centered on the resolved screen.
    public static var center: ToastPlacement { .center(screen: nil) }
    /// Right-centered on the resolved screen.
    public static var right: ToastPlacement { .right(screen: nil) }
    /// Bottom-left corner of the resolved screen.
    public static var bottomLeft: ToastPlacement { .bottomLeft(screen: nil) }
    /// Bottom-centered on the resolved screen.
    public static var bottom: ToastPlacement { .bottom(screen: nil) }
    /// Bottom-right corner of the resolved screen.
    public static var bottomRight: ToastPlacement { .bottomRight(screen: nil) }
    /// Anchored near the current mouse cursor.
    public static var cursor: ToastPlacement { .cursor(screen: nil) }
}

/// Reason a toast presentation ended.
public enum ToastDismissReason: Sendable, Equatable {
    case timeout
    case replaced
    case dismissed
}

/// Opaque handle representing a single toast presentation.
public struct ToastHandle: Sendable, Hashable {
    let id: UUID

    init(id: UUID = UUID()) {
        self.id = id
    }
}

/// Configuration options controlling toast placement, timing, coalescing, sizing, window level, and shadow.
public struct ToastOptions {
    public static var `default`: ToastOptions {
        ToastOptions()
    }

    /// Target screen placement strategy.
    public var placement: ToastPlacement

    /// Display duration before automatic dismissal.
    ///
    /// When `nil`, string-based `Toast.show` uses `ToastKind`'s default duration
    /// (2s for `.info`/`.success`, 4s for `.warning`/`.error`), and custom view `Toast.show` uses 2s.
    /// Effective durations are clamped to `[0.5s, 30s]`.
    public var duration: Duration?

    /// Optional deduplication key for suppressing rapid repeated toasts.
    ///
    /// When a new presentation arrives within `coalesceWindow` (measured from the active toast's
    /// initial presentation time) with a matching `coalesceKey`, on the same screen and placement
    /// region (within 4pt for anchored placements), and neither presentation provides an `onDismiss`
    /// handler, the active toast's view and handle are preserved and its dismissal deadline is extended.
    public var coalesceKey: String?

    /// Time window from the initial presentation during which matching `coalesceKey` calls coalesce.
    public var coalesceWindow: Duration

    /// Maximum content width in points before clamping to the target screen's visible frame.
    ///
    /// Pass `nil` to disable the fixed width cap so content expands naturally up to the screen's
    /// available width. Non-finite or non-positive finite values fall back to `420`.
    public var maxWidth: CGFloat?

    /// Maximum number of lines for built-in string banners (`ToastBannerView`).
    ///
    /// Defaults to `8`. Pass `1` for a strict single-line banner with tail truncation, or `nil`
    /// for unlimited lines bounded only by the screen's available height. Non-positive values are
    /// clamped to `1`. Ignored for custom SwiftUI content views.
    public var lineLimit: Int?

    /// Window level used by the non-activating toast panel.
    ///
    /// Defaults to `.popUpMenu` so toasts remain above floating and modal panels without stealing
    /// focus. Coalesced presentations apply the latest requested level.
    public var windowLevel: NSWindow.Level

    /// Whether the non-activating toast panel casts a system drop shadow.
    ///
    /// Defaults to `true`. Set to `false` for compact HUDs when a crisp, low-footprint silhouette
    /// is preferred. Coalesced presentations apply the latest requested value.
    public var hasShadow: Bool

    public init(
        placement: ToastPlacement = .top,
        duration: Duration? = nil,
        coalesceKey: String? = nil,
        coalesceWindow: Duration = .milliseconds(400),
        maxWidth: CGFloat? = 420,
        lineLimit: Int? = ToastBannerView.defaultLineLimit,
        windowLevel: NSWindow.Level = .popUpMenu,
        hasShadow: Bool = true
    ) {
        self.placement = placement
        self.duration = duration
        self.coalesceKey = coalesceKey
        self.coalesceWindow = coalesceWindow
        self.maxWidth = maxWidth
        self.lineLimit = lineLimit
        self.windowLevel = windowLevel
        self.hasShadow = hasShadow
    }
}
