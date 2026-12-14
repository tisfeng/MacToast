//
//  Toast.swift
//  MacToast
//

import AppKit
import os
import SwiftUI

/// Abstraction over `ContinuousClock` so timer deadlines are deterministic in unit tests.
protocol ToastClock: Sendable {
    var now: ContinuousClock.Instant { get }
    func sleep(until deadline: ContinuousClock.Instant) async throws
}

struct SystemToastClock: ToastClock {
    private let clock = ContinuousClock()

    var now: ContinuousClock.Instant {
        clock.now
    }

    func sleep(until deadline: ContinuousClock.Instant) async throws {
        try await clock.sleep(until: deadline)
    }
}

/// Abstraction over screen resolution for unit testing without physical displays.
@MainActor
protocol ToastScreenResolving {
    func resolve(for placement: ToastPlacement) -> ResolvedScreen?
    func reResolve(previous: ResolvedScreen, placement: ToastPlacement) -> ResolvedScreen?
}

@MainActor
struct SystemToastScreenResolver: ToastScreenResolving {
    func resolve(for placement: ToastPlacement) -> ResolvedScreen? {
        ScreenResolver.resolve(for: placement)
    }

    func reResolve(previous: ResolvedScreen, placement: ToastPlacement) -> ResolvedScreen? {
        ScreenResolver.reResolve(previous: previous, placement: placement)
    }
}

/// Abstraction over floating panel presentation for deterministic lifecycle testing.
@MainActor
protocol ToastPresenting: AnyObject, Sendable {
    func present(
        _ content: AnyView,
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat?,
        layoutProvider: (CGSize, CGRect) -> CGRect,
        shouldCommit: () -> Bool
    ) -> Bool

    func reposition(
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat?,
        layoutProvider: (CGSize, CGRect) -> CGRect
    ) -> Bool

    func dismiss(token: UUID?)
    func invalidate()
}

/// Presents transient non-activating floating toasts and HUDs across macOS screens.
///
/// Use the static convenience methods on `Toast` (backed by `Toast.shared`) for global
/// notifications, or create and retain a dedicated `Toast()` instance for scoped lifecycles.
/// If a self-constructed `Toast` instance is deallocated while a toast is visible, any pending
/// auto-dismiss timer is cancelled and its panel is closed without firing `onDismiss`.
@MainActor
public final class Toast {
    public static let shared = Toast()

    private let panelPresenter: any ToastPresenting
    private let screenResolver: any ToastScreenResolving
    private let clock: any ToastClock
    private let notificationCenter: NotificationCenter

    private var lifecycle = ToastLifecycleState()
    private var presentationGeneration: UInt64 = 0
    private var activePlacement: ToastPlacement?
    private var activeResolvedScreen: ResolvedScreen?
    private var activeMaxWidth: CGFloat? = ToastLayoutCalculator.defaultMaxWidth

    private let teardownLock = OSAllocatedUnfairLock(initialState: TeardownState())

    private struct TeardownState: Sendable {
        var dismissTask: Task<(), Never>?
        var observerBox: ScreenObserverBox?
        var panelPresenter: (any ToastPresenting)?
    }

    /// Creates an independent toast presenter instance.
    ///
    /// Callers must retain the returned instance for the duration of any presented toast.
    public convenience init() {
        self.init(
            panelPresenter: ToastPanelController(),
            screenResolver: SystemToastScreenResolver(),
            clock: SystemToastClock(),
            notificationCenter: .default
        )
    }

    init(
        panelPresenter: any ToastPresenting,
        screenResolver: any ToastScreenResolving = SystemToastScreenResolver(),
        clock: any ToastClock = SystemToastClock(),
        notificationCenter: NotificationCenter = .default
    ) {
        self.panelPresenter = panelPresenter
        self.screenResolver = screenResolver
        self.clock = clock
        self.notificationCenter = notificationCenter

        teardownLock.withLock { state in
            state.panelPresenter = panelPresenter
        }
    }

    deinit {
        let (task, observerBox, presenter) = teardownLock.withLock { state in
            let result = (state.dismissTask, state.observerBox, state.panelPresenter)
            state.dismissTask = nil
            state.observerBox = nil
            state.panelPresenter = nil
            return result
        }

        task?.cancel()
        if observerBox != nil || presenter != nil {
            Task { @MainActor in
                observerBox?.remove()
                presenter?.invalidate()
            }
        }
    }

    // MARK: - Static Convenience API

    /// Shows a default translucent banner toast with semantic styling on `Toast.shared`.
    ///
    /// Empty or whitespace-only messages, or placements where no valid screen can be resolved,
    /// synchronously invoke `onDismiss?(.dismissed)` and return an unbound `ToastHandle`.
    @discardableResult
    public static func show(
        _ message: String,
        kind: ToastKind = .info,
        options: ToastOptions = .default,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil
    ) -> ToastHandle {
        shared.show(message, kind: kind, options: options, onDismiss: onDismiss)
    }

    /// Shows a default translucent banner toast at a specific `placement` on `Toast.shared`.
    @discardableResult
    public static func show(
        _ message: String,
        kind: ToastKind = .info,
        at placement: ToastPlacement,
        duration: Duration? = nil,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil
    ) -> ToastHandle {
        shared.show(message, kind: kind, at: placement, duration: duration, onDismiss: onDismiss)
    }

    /// Shows a custom SwiftUI view inside the floating toast panel on `Toast.shared`.
    @discardableResult
    public static func show<Content: View>(
        options: ToastOptions = .default,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> ToastHandle {
        shared.show(options: options, onDismiss: onDismiss, content: content)
    }

    /// Shows a custom SwiftUI view at a specific `placement` on `Toast.shared`.
    @discardableResult
    public static func show<Content: View>(
        at placement: ToastPlacement,
        duration: Duration? = nil,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> ToastHandle {
        shared.show(at: placement, duration: duration, onDismiss: onDismiss, content: content)
    }

    /// Dismisses the toast associated with `handle` on `Toast.shared` if it is still active.
    public static func dismiss(_ handle: ToastHandle) {
        shared.dismiss(handle)
    }

    /// Immediately dismisses whichever toast is currently visible on `Toast.shared`.
    public static func dismissAll() {
        shared.dismissAll()
    }

    // MARK: - Instance API

    /// Shows a default translucent banner toast with semantic styling.
    ///
    /// Empty or whitespace-only messages, or placements where no valid screen can be resolved,
    /// synchronously invoke `onDismiss?(.dismissed)` and return an unbound `ToastHandle`.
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
        if resolvedOptions.duration == nil {
            resolvedOptions.duration = kind.defaultDuration
        }

        return show(options: resolvedOptions, onDismiss: onDismiss) {
            ToastBannerView(message: trimmed, kind: kind, lineLimit: resolvedOptions.lineLimit)
        }
    }

    /// Shows a default translucent banner toast at a specific `placement`.
    @discardableResult
    public func show(
        _ message: String,
        kind: ToastKind = .info,
        at placement: ToastPlacement,
        duration: Duration? = nil,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil
    ) -> ToastHandle {
        show(
            message,
            kind: kind,
            options: ToastOptions(placement: placement, duration: duration),
            onDismiss: onDismiss
        )
    }

    /// Shows a custom SwiftUI view at a specific `placement`.
    @discardableResult
    public func show<Content: View>(
        at placement: ToastPlacement,
        duration: Duration? = nil,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> ToastHandle {
        show(
            options: ToastOptions(placement: placement, duration: duration),
            onDismiss: onDismiss,
            content: content
        )
    }

    /// Shows a custom SwiftUI view inside the floating toast panel.
    ///
    /// If no valid target screen can be resolved (or an anchored placement has non-finite
    /// coordinates), `onDismiss?(.dismissed)` is invoked synchronously and an unbound
    /// `ToastHandle` is returned without disturbing any active toast.
    @discardableResult
    public func show<Content: View>(
        options: ToastOptions = .default,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) -> ToastHandle {
        guard let resolution = screenResolver.resolve(for: options.placement) else {
            onDismiss?(.dismissed)
            return ToastHandle()
        }

        let duration = ToastLifecycleState.clampedDuration(options.duration ?? .seconds(2))
        let now = clock.now
        let deadline = now.advanced(by: duration)

        if let coalesced = lifecycle.coalesceIfEligible(
            coalesceKey: options.coalesceKey,
            coalesceWindow: options.coalesceWindow,
            screenID: resolution.screenID,
            screenPosition: resolution.screenPosition,
            anchorPoint: resolution.anchorPoint,
            hasDismissHandler: onDismiss != nil,
            now: now,
            deadline: deadline
        ) {
            scheduleDismiss(
                for: coalesced.handle,
                timerGeneration: coalesced.timerGeneration,
                deadline: coalesced.deadline
            )
            return coalesced.handle
        }

        presentationGeneration &+= 1
        let expectedGeneration = presentationGeneration

        let builtView = AnyView(content())
        guard expectedGeneration == presentationGeneration else {
            onDismiss?(.dismissed)
            return ToastHandle()
        }

        let candidateHandle = ToastHandle()
        let screenPosition = resolution.screenPosition
        let anchorPoint = resolution.anchorPoint
        let presented = panelPresenter.present(
            builtView,
            token: candidateHandle.id,
            screen: resolution,
            maxWidth: options.maxWidth,
            layoutProvider: { size, visibleFrame in
                Self.layoutFrame(
                    panelSize: size,
                    visibleFrame: visibleFrame,
                    screenPosition: screenPosition,
                    anchorPoint: anchorPoint
                )
            },
            shouldCommit: { [weak self] in
                self?.presentationGeneration == expectedGeneration
            }
        )

        guard presented, expectedGeneration == presentationGeneration else {
            onDismiss?(.dismissed)
            return ToastHandle()
        }

        let commit = lifecycle.commitPresentation(
            handle: candidateHandle,
            coalesceKey: options.coalesceKey,
            screenID: resolution.screenID,
            screenPosition: resolution.screenPosition,
            anchorPoint: resolution.anchorPoint,
            now: now,
            deadline: deadline,
            onDismiss: onDismiss
        )

        activePlacement = options.placement
        activeResolvedScreen = resolution
        activeMaxWidth = options.maxWidth
        registerScreenObserverIfNeeded()
        scheduleDismiss(
            for: commit.handle,
            timerGeneration: commit.timerGeneration,
            deadline: deadline
        )

        // Deliver replacement callback last so re-entrant calls inside it cannot corrupt this commit.
        commit.replacedOnDismiss?(.replaced)
        return commit.handle
    }

    /// Dismisses the toast associated with `handle` if it is still active.
    public func dismiss(_ handle: ToastHandle) {
        guard let active = lifecycle.dismiss(handle: handle) else {
            return
        }
        presentationGeneration &+= 1
        clearActiveMetadataAndTimer()
        panelPresenter.dismiss(token: handle.id)
        active.onDismiss?(.dismissed)
    }

    /// Immediately dismisses whichever toast is currently visible.
    public func dismissAll() {
        presentationGeneration &+= 1
        clearActiveMetadataAndTimer()
        guard let active = lifecycle.dismissAll() else {
            panelPresenter.dismiss(token: nil)
            return
        }
        panelPresenter.dismiss(token: active.handle.id)
        active.onDismiss?(.dismissed)
    }

    // MARK: - Private Helpers

    private static func layoutFrame(
        panelSize: CGSize,
        visibleFrame: CGRect,
        screenPosition: ToastScreenPosition?,
        anchorPoint: CGPoint?
    ) -> CGRect {
        if let anchorPoint {
            ToastLayoutCalculator.nearFrame(
                panelSize: panelSize,
                anchorPoint: anchorPoint,
                visibleFrame: visibleFrame
            )
        } else {
            ToastLayoutCalculator.frame(
                for: screenPosition ?? .top,
                panelSize: panelSize,
                visibleFrame: visibleFrame
            )
        }
    }

    private func scheduleDismiss(
        for handle: ToastHandle,
        timerGeneration: UInt64,
        deadline: ContinuousClock.Instant
    ) {
        let clock = self.clock
        let task = Task { [weak self] in
            do {
                try await clock.sleep(until: deadline)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.finishAutoDismiss(handle: handle, timerGeneration: timerGeneration)
        }

        let previousTask = teardownLock.withLock { state -> Task<(), Never>? in
            let previous = state.dismissTask
            state.dismissTask = task
            return previous
        }
        previousTask?.cancel()
    }

    private func finishAutoDismiss(handle: ToastHandle, timerGeneration: UInt64) {
        guard let active = lifecycle.finishTimeout(handle: handle, timerGeneration: timerGeneration) else {
            return
        }
        clearActiveMetadataAndTimer()
        panelPresenter.dismiss(token: handle.id)
        active.onDismiss?(.timeout)
    }

    private func clearActiveMetadataAndTimer() {
        activePlacement = nil
        activeResolvedScreen = nil
        activeMaxWidth = ToastLayoutCalculator.defaultMaxWidth
        let task = teardownLock.withLock { state -> Task<(), Never>? in
            let current = state.dismissTask
            state.dismissTask = nil
            return current
        }
        task?.cancel()
    }

    private func registerScreenObserverIfNeeded() {
        let alreadyRegistered = teardownLock.withLock { $0.observerBox != nil }
        guard !alreadyRegistered else { return }

        let box = ScreenObserverBox(center: notificationCenter) { [weak self] in
            self?.handleScreenParametersChanged()
        }

        teardownLock.withLock { state in
            state.observerBox = box
        }
    }

    private func handleScreenParametersChanged() {
        guard let active = lifecycle.active,
              let placement = activePlacement,
              let previousScreen = activeResolvedScreen else {
            return
        }

        guard let updatedScreen = screenResolver.reResolve(previous: previousScreen, placement: placement) else {
            dismiss(active.handle)
            return
        }

        activeResolvedScreen = updatedScreen
        lifecycle.updateActiveScreen(
            handle: active.handle,
            screenID: updatedScreen.screenID,
            screenPosition: updatedScreen.screenPosition,
            anchorPoint: updatedScreen.anchorPoint
        )

        let screenPosition = updatedScreen.screenPosition
        let anchorPoint = updatedScreen.anchorPoint
        _ = panelPresenter.reposition(
            token: active.handle.id,
            screen: updatedScreen,
            maxWidth: activeMaxWidth,
            layoutProvider: { size, visibleFrame in
                Self.layoutFrame(
                    panelSize: size,
                    visibleFrame: visibleFrame,
                    screenPosition: screenPosition,
                    anchorPoint: anchorPoint
                )
            }
        )
    }
}

/// Pure value-type state machine tracking the active toast handle, timer generation, coalescing, and callbacks.
struct ToastLifecycleState {
    struct ActivePresentation {
        let handle: ToastHandle
        let coalesceKey: String?
        var screenID: UInt32?
        var screenPosition: ToastScreenPosition?
        var anchorPoint: CGPoint?
        let shownAt: ContinuousClock.Instant
        var deadline: ContinuousClock.Instant
        var timerGeneration: UInt64
        let onDismiss: (@MainActor (ToastDismissReason) -> Void)?
    }

    struct CoalesceMatch {
        let handle: ToastHandle
        let timerGeneration: UInt64
        let deadline: ContinuousClock.Instant
    }

    struct CommitResult {
        let handle: ToastHandle
        let timerGeneration: UInt64
        let replacedOnDismiss: (@MainActor (ToastDismissReason) -> Void)?
    }

    enum BeginResult {
        case coalesced(ToastHandle)
        case presented(newHandle: ToastHandle, replacedOnDismiss: (@MainActor (ToastDismissReason) -> Void)?)
    }

    static let minimumDuration: Duration = .milliseconds(500)
    static let maximumDuration: Duration = .seconds(30)

    private(set) var active: ActivePresentation?
    private var nextTimerGeneration: UInt64 = 0

    static func clampedDuration(_ duration: Duration) -> Duration {
        min(max(duration, minimumDuration), maximumDuration)
    }

    mutating func coalesceIfEligible(
        coalesceKey: String?,
        coalesceWindow: Duration,
        screenID: UInt32?,
        screenPosition: ToastScreenPosition? = nil,
        anchorPoint: CGPoint?,
        hasDismissHandler: Bool,
        now: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant
    ) -> CoalesceMatch? {
        guard var current = active,
              !hasDismissHandler,
              current.onDismiss == nil,
              let coalesceKey,
              current.coalesceKey == coalesceKey,
              current.screenID == screenID,
              current.screenPosition == screenPosition,
              now - current.shownAt < coalesceWindow,
              anchorsMatch(current.anchorPoint, anchorPoint) else {
            return nil
        }

        nextTimerGeneration &+= 1
        let extendedDeadline = max(current.deadline, deadline)
        current.deadline = extendedDeadline
        current.timerGeneration = nextTimerGeneration
        active = current
        return CoalesceMatch(
            handle: current.handle,
            timerGeneration: nextTimerGeneration,
            deadline: extendedDeadline
        )
    }

    mutating func commitPresentation(
        handle: ToastHandle = ToastHandle(),
        coalesceKey: String?,
        screenID: UInt32?,
        screenPosition: ToastScreenPosition? = nil,
        anchorPoint: CGPoint?,
        now: ContinuousClock.Instant,
        deadline: ContinuousClock.Instant,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)?
    ) -> CommitResult {
        let replacedHandler = active?.onDismiss
        nextTimerGeneration &+= 1
        let timerGeneration = nextTimerGeneration
        active = ActivePresentation(
            handle: handle,
            coalesceKey: coalesceKey,
            screenID: screenID,
            screenPosition: screenPosition,
            anchorPoint: anchorPoint,
            shownAt: now,
            deadline: deadline,
            timerGeneration: timerGeneration,
            onDismiss: onDismiss
        )
        return CommitResult(
            handle: handle,
            timerGeneration: timerGeneration,
            replacedOnDismiss: replacedHandler
        )
    }

    mutating func beginPresentation(
        coalesceKey: String?,
        coalesceWindow: Duration,
        screenID: UInt32?,
        screenPosition: ToastScreenPosition? = .top,
        anchorPoint: CGPoint?,
        now: ContinuousClock.Instant,
        onDismiss: (@MainActor (ToastDismissReason) -> Void)?
    ) -> BeginResult {
        let defaultDeadline = now.advanced(by: .seconds(2))
        if let coalesced = coalesceIfEligible(
            coalesceKey: coalesceKey,
            coalesceWindow: coalesceWindow,
            screenID: screenID,
            screenPosition: screenPosition,
            anchorPoint: anchorPoint,
            hasDismissHandler: onDismiss != nil,
            now: now,
            deadline: defaultDeadline
        ) {
            return .coalesced(coalesced.handle)
        }

        let committed = commitPresentation(
            coalesceKey: coalesceKey,
            screenID: screenID,
            screenPosition: screenPosition,
            anchorPoint: anchorPoint,
            now: now,
            deadline: defaultDeadline,
            onDismiss: onDismiss
        )
        return .presented(newHandle: committed.handle, replacedOnDismiss: committed.replacedOnDismiss)
    }

    mutating func updateActiveScreen(
        handle: ToastHandle,
        screenID: UInt32?,
        screenPosition: ToastScreenPosition?,
        anchorPoint: CGPoint?
    ) {
        guard var current = active, current.handle == handle else { return }
        current.screenID = screenID
        current.screenPosition = screenPosition
        current.anchorPoint = anchorPoint
        active = current
    }

    mutating func dismiss(handle: ToastHandle) -> ActivePresentation? {
        guard let current = active, current.handle == handle else {
            return nil
        }
        active = nil
        return current
    }

    mutating func finishTimeout(handle: ToastHandle, timerGeneration: UInt64? = nil) -> ActivePresentation? {
        guard let current = active, current.handle == handle else {
            return nil
        }
        if let timerGeneration, current.timerGeneration != timerGeneration {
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

@MainActor
private final class ScreenObserverBox {
    private let center: NotificationCenter
    private var token: NSObjectProtocol?

    init(center: NotificationCenter, onChange: @escaping @MainActor () -> Void) {
        self.center = center
        self.token = center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { _ in
            Task { @MainActor in
                onChange()
            }
        }
    }

    func remove() {
        if let token {
            center.removeObserver(token)
            self.token = nil
        }
    }
}
