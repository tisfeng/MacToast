//
//  ToastLifecycleTests.swift
//  MacToastTests
//

import CoreGraphics
@testable import MacToast
import Testing

@Suite("Toast Lifecycle State")
struct ToastLifecycleTests {
    @Test("Clamps duration inside safe bounds")
    func durationClamping() {
        #expect(ToastLifecycleState.clampedDuration(.zero) == .milliseconds(500))
        #expect(ToastLifecycleState.clampedDuration(.seconds(-3)) == .milliseconds(500))
        #expect(ToastLifecycleState.clampedDuration(.seconds(2)) == .seconds(2))
        #expect(ToastLifecycleState.clampedDuration(.seconds(120)) == .seconds(30))
    }

    @Test("Coalesces identical key on same screen within window and bypasses across screens or distance")
    func coalescingBehavior() {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now

        let first = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: start,
            onDismiss: nil
        )
        guard case let .presented(firstHandle, _) = first else {
            Issue.record("Expected initial presentation")
            return
        }

        let second = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: start + .milliseconds(200),
            onDismiss: nil
        )
        if case let .coalesced(coalescedHandle) = second {
            #expect(coalescedHandle == firstHandle)
        } else {
            Issue.record("Expected coalesced handle on same screen within window")
        }

        let crossScreen = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 2,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: start + .milliseconds(250),
            onDismiss: nil
        )
        if case let .presented(newHandle, _) = crossScreen {
            #expect(newHandle != firstHandle)
        } else {
            Issue.record("Expected new presentation on different screen")
        }
    }

    @Test("Coalesces near-anchor HUD only within 4pt threshold")
    func nearAnchorThreshold() {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now

        _ = state.beginPresentation(
            coalesceKey: "copied",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: CGPoint(x: 100, y: 100),
            hasDismissHandler: false,
            now: start,
            onDismiss: nil
        )

        let closeRepeat = state.beginPresentation(
            coalesceKey: "copied",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: CGPoint(x: 102, y: 102),
            hasDismissHandler: false,
            now: start + .milliseconds(100),
            onDismiss: nil
        )
        guard case .coalesced = closeRepeat else {
            Issue.record("Expected near-anchor repeat <= 4pt to coalesce")
            return
        }

        let movedRepeat = state.beginPresentation(
            coalesceKey: "copied",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: CGPoint(x: 120, y: 100),
            hasDismissHandler: false,
            now: start + .milliseconds(150),
            onDismiss: nil
        )
        guard case .presented = movedRepeat else {
            Issue.record("Expected moved anchor > 4pt to present fresh toast")
            return
        }
    }

    @Test("Handles replacement and explicit dismiss once per presentation")
    @MainActor
    func dismissCallbacks() {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now
        var reasons: [ToastDismissReason] = []

        let first = state.beginPresentation(
            coalesceKey: "k",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
            hasDismissHandler: true,
            now: start,
            onDismiss: { reasons.append($0) }
        )
        guard case let .presented(firstHandle, _) = first else {
            Issue.record("Expected first presentation")
            return
        }

        let second = state.beginPresentation(
            coalesceKey: "k",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
            hasDismissHandler: true,
            now: start + .milliseconds(50),
            onDismiss: { reasons.append($0) }
        )
        guard case let .presented(secondHandle, replacedHandler) = second else {
            Issue.record("Expected replacement when onDismiss is provided")
            return
        }
        replacedHandler?(.replaced)
        #expect(reasons == [.replaced])
        #expect(state.dismiss(handle: firstHandle) == nil)

        let dismissedPresentation = state.dismiss(handle: secondHandle)
        dismissedPresentation?.onDismiss?(.dismissed)
        #expect(reasons == [.replaced, .dismissed])
        #expect(state.finishTimeout(handle: secondHandle) == nil)
    }
}
