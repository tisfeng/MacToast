//
//  ToastCenter.swift
//  MacToast
//

import Accessibility
import AppKit
import SwiftUI

/// Presents transient non-activating floating toasts and HUDs across macOS screens.
@MainActor
public final class ToastCenter {
    public static let shared = ToastCenter()

    private let panelController = ToastPanelController()
    private let clock = ContinuousClock()
    private var lifecycle = ToastLifecycleState()
    private var dismissTask: Task<(), Never>?

    public init() {}

    /// Shows a default translucent banner toast with semantic styling.
    @discardableResult
    public func show(
        _ message: String,
        kind: ToastKind = .info,
        options: ToastOptions = .default,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil
    ) -> ToastHandle {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            onDismiss?(.dismissed)
            return ToastHandle()
        }

        var resolvedOptions = options
        if case .automatic = options.announcement {
            resolvedOptions.announcement = .text(trimmed)
        }
        if resolvedOptions.duration == nil {
            resolvedOptions.duration = kind.defaultDuration
        }

        return show(options: resolvedOptions, onDismiss: onDismiss) {
            ToastBannerView(message: trimmed, kind: kind)
        }
    }

    /// Shows a custom SwiftUI view inside the floating toast panel.
    @discardableResult
    public func show<Content: View>(
        options: ToastOptions = .default,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> ToastHandle {
        guard let resolution = ScreenResolver.resolve(for: options.placement) else {
            onDismiss?(.dismissed)
            return ToastHandle()
        }

        let duration = ToastLifecycleState.clampedDuration(options.duration ?? .seconds(2))
        let now = clock.now

        switch lifecycle.beginPresentation(
            coalesceKey: options.coalesceKey,
            coalesceWindow: options.coalesceWindow,
            screenID: resolution.screenID,
            anchorPoint: resolution.anchorPoint,
            hasDismissHandler: onDismiss != nil,
            now: now,
            onDismiss: onDismiss
        ) {
        case let .coalesced(existingHandle):
            scheduleDismiss(for: existingHandle, after: duration)
            return existingHandle

        case let .presented(newHandle, replacedHandler):
            replacedHandler?(.replaced)

            panelController.present(
                content(),
                token: newHandle.id,
                on: resolution.screen,
                maxWidth: options.maxWidth
            ) { size, visibleFrame in
                if let anchorPoint = resolution.anchorPoint {
                    ToastLayoutCalculator.nearOrigin(
                        panelSize: size,
                        anchorPoint: anchorPoint,
                        visibleFrame: visibleFrame
                    )
                } else {
                    ToastLayoutCalculator.topOrigin(
                        panelSize: size,
                        visibleFrame: visibleFrame
                    )
                }
            }

            postAnnouncementIfNeeded(options.announcement)
            scheduleDismiss(for: newHandle, after: duration)
            return newHandle
        }
    }

    /// Dismisses the toast associated with `handle` if it is still active.
    public func dismiss(_ handle: ToastHandle) {
        guard let active = lifecycle.dismiss(handle: handle) else {
            return
        }
        dismissTask?.cancel()
        dismissTask = nil
        panelController.dismiss(token: handle.id)
        active.onDismiss?(.dismissed)
    }

    /// Immediately dismisses whichever toast is currently visible.
    public func dismissAll() {
        dismissTask?.cancel()
        dismissTask = nil
        guard let active = lifecycle.dismissAll() else {
            return
        }
        panelController.dismiss(token: active.handle.id)
        active.onDismiss?(.dismissed)
    }

    private func scheduleDismiss(for handle: ToastHandle, after duration: Duration) {
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: duration, clock: .continuous)
            guard !Task.isCancelled else { return }
            self?.finishAutoDismiss(handle: handle)
        }
    }

    private func finishAutoDismiss(handle: ToastHandle) {
        guard let active = lifecycle.finishTimeout(handle: handle) else {
            return
        }
        dismissTask = nil
        panelController.dismiss(token: handle.id)
        active.onDismiss?(.timeout)
    }

    private func postAnnouncementIfNeeded(_ announcement: ToastAnnouncement) {
        guard case let .text(text) = announcement else {
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        if #available(macOS 14.0, *) {
            AccessibilityNotification.Announcement(trimmed).post()
        } else {
            NSAccessibility.post(
                element: NSApp as Any,
                notification: .announcementRequested,
                userInfo: [
                    .announcement: trimmed,
                    .priority: NSAccessibilityPriorityLevel.high.rawValue,
                ]
            )
        }
    }
}

/// Pure value-type state machine tracking the active toast handle, coalescing, and callbacks.
struct ToastLifecycleState {
    struct ActivePresentation {
        let handle: ToastHandle
        let coalesceKey: String?
        let screenID: UInt32?
        let anchorPoint: CGPoint?
        let shownAt: ContinuousClock.Instant
        let onDismiss: (@MainActor (ToastDismissReason) -> Void)?
    }

    enum BeginResult {
        case coalesced(ToastHandle)
        case presented(newHandle: ToastHandle, replacedOnDismiss: (@MainActor (ToastDismissReason) -> Void)?)
    }

    static let minimumDuration: Duration = .milliseconds(500)
    static let maximumDuration: Duration = .seconds(30)

    private(set) var active: ActivePresentation?

    static func clampedDuration(_ duration: Duration) -> Duration {
        min(max(duration, minimumDuration), maximumDuration)
    }

    mutating func beginPresentation(
        coalesceKey: String?,
        coalesceWindow: Duration,
        screenID: UInt32?,
        anchorPoint: CGPoint?,
        hasDismissHandler: Bool,
        now: ContinuousClock.Instant,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)?
    ) -> BeginResult {
        if let current = active,
           !hasDismissHandler,
           current.onDismiss == nil,
           let coalesceKey,
           current.coalesceKey == coalesceKey,
           current.screenID == screenID,
           now - current.shownAt < coalesceWindow,
           anchorsMatch(current.anchorPoint, anchorPoint) {
            return .coalesced(current.handle)
        }

        let replacedHandler = active?.onDismiss
        let newHandle = ToastHandle()
        active = ActivePresentation(
            handle: newHandle,
            coalesceKey: coalesceKey,
            screenID: screenID,
            anchorPoint: anchorPoint,
            shownAt: now,
            onDismiss: onDismiss
        )
        return .presented(newHandle: newHandle, replacedOnDismiss: replacedHandler)
    }

    mutating func dismiss(handle: ToastHandle) -> ActivePresentation? {
        guard let current = active, current.handle == handle else {
            return nil
        }
        active = nil
        return current
    }

    mutating func finishTimeout(handle: ToastHandle) -> ActivePresentation? {
        guard let current = active, current.handle == handle else {
            return nil
        }
        active = nil
        return current
    }

    mutating func dismissAll() -> ActivePresentation? {
        let current = active
        active = nil
        return current
    }

    private func anchorsMatch(_ lhs: CGPoint?, _ rhs: CGPoint?) -> Bool {
        switch (lhs, rhs) {
        case (.none, .none):
            true
        case let (.some(lhsPoint), .some(rhsPoint)):
            hypot(lhsPoint.x - rhsPoint.x, lhsPoint.y - rhsPoint.y) <= 4.0
        default:
            false
        }
    }
}
