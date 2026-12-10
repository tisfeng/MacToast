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

/// Target placement strategy for a floating toast panel.
public enum ToastPlacement {
    /// Centered near the top of `screen` (below the menu bar and hardware notch).
    case top(screen: NSScreen? = nil)
    /// Anchored near `point` in AppKit global coordinates, optionally preferring `screen`.
    case near(point: CGPoint, screen: NSScreen? = nil)
    /// Anchored near the current mouse cursor, optionally preferring `screen`.
    case cursor(screen: NSScreen? = nil)
}

/// VoiceOver announcement behavior for a toast presentation.
public enum ToastAnnouncement: Sendable, Equatable {
    /// Automatically announces the banner message when using the string-based `show` API.
    case automatic
    /// Announces the specified localized string.
    case text(String)
    /// Suppresses automatic VoiceOver announcements.
    case none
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

/// Configuration options controlling toast placement, timing, coalescing, and accessibility.
public struct ToastOptions {
    public static var `default`: ToastOptions {
        ToastOptions()
    }

    public var placement: ToastPlacement
    public var duration: Duration?
    public var coalesceKey: String?
    public var coalesceWindow: Duration
    public var announcement: ToastAnnouncement
    public var maxWidth: CGFloat

    public init(
        placement: ToastPlacement = .top(),
        duration: Duration? = nil,
        coalesceKey: String? = nil,
        coalesceWindow: Duration = .milliseconds(400),
        announcement: ToastAnnouncement = .automatic,
        maxWidth: CGFloat = 420
    ) {
        self.placement = placement
        self.duration = duration
        self.coalesceKey = coalesceKey
        self.coalesceWindow = coalesceWindow
        self.announcement = announcement
        self.maxWidth = maxWidth
    }
}
