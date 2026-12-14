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

    @Test("Coalesces identical key on same screen within window and bypasses at or past window boundary")
    func coalescingBehavior() {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now

        let first = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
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
            now: start + .milliseconds(200),
            onDismiss: nil
        )
        if case let .coalesced(coalescedHandle) = second {
            #expect(coalescedHandle == firstHandle)
        } else {
            Issue.record("Expected coalesced handle on same screen within window")
        }

        let atBoundary = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: nil,
            now: start + .milliseconds(400),
            onDismiss: nil
        )
        if case let .presented(boundaryHandle, _) = atBoundary {
            #expect(boundaryHandle != firstHandle)
        } else {
            Issue.record("Expected fresh presentation when elapsed == coalesceWindow")
        }

        let crossScreen = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 2,
            anchorPoint: nil,
            now: start + .milliseconds(450),
            onDismiss: nil
        )
        if case let .presented(newHandle, _) = crossScreen {
            #expect(newHandle != firstHandle)
        } else {
            Issue.record("Expected new presentation on different screen")
        }

        let crossPosition = state.beginPresentation(
            coalesceKey: "banner:ok",
            coalesceWindow: .milliseconds(400),
            screenID: 2,
            screenPosition: .bottomRight,
            anchorPoint: nil,
            now: start + .milliseconds(500),
            onDismiss: nil
        )
        if case let .presented(cornerHandle, _) = crossPosition {
            #expect(cornerHandle != firstHandle)
        } else {
            Issue.record("Expected new presentation when placement position differs")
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
            now: start,
            onDismiss: nil
        )

        let closeRepeat = state.beginPresentation(
            coalesceKey: "copied",
            coalesceWindow: .milliseconds(400),
            screenID: 1,
            anchorPoint: CGPoint(x: 102, y: 102),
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
            now: start + .milliseconds(150),
            onDismiss: nil
        )
        guard case .presented = movedRepeat else {
            Issue.record("Expected moved anchor > 4pt to present fresh toast")
            return
        }
    }

    @Test("Handles replacement, timer generation mismatch, dismissAll, and explicit dismiss once")
    @MainActor
    func dismissCallbacksAndTimerGeneration() {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now
        var reasons: [ToastDismissReason] = []

        let first = state.commitPresentation(
            coalesceKey: "k",
            screenID: 1,
            anchorPoint: nil,
            now: start,
            deadline: start.advanced(by: .seconds(2)),
            onDismiss: { reasons.append($0) }
        )

        let second = state.commitPresentation(
            coalesceKey: "k",
            screenID: 1,
            anchorPoint: nil,
            now: start + .milliseconds(50),
            deadline: (start + .milliseconds(50)).advanced(by: .seconds(2)),
            onDismiss: { reasons.append($0) }
        )
        second.replacedOnDismiss?(.replaced)
        #expect(reasons == [.replaced])
        #expect(state.dismiss(handle: first.handle) == nil)
        #expect(state.finishTimeout(handle: second.handle, timerGeneration: first.timerGeneration) == nil)

        let dismissedPresentation = state.dismiss(handle: second.handle)
        dismissedPresentation?.onDismiss?(.dismissed)
        #expect(reasons == [.replaced, .dismissed])
        #expect(state.finishTimeout(handle: second.handle, timerGeneration: second.timerGeneration) == nil)

        _ = state.commitPresentation(
            coalesceKey: nil,
            screenID: 1,
            anchorPoint: nil,
            now: start + .milliseconds(100),
            deadline: (start + .milliseconds(100)).advanced(by: .seconds(2)),
            onDismiss: { reasons.append($0) }
        )
        let cleared = state.dismissAll()
        cleared?.onDismiss?(.dismissed)
        #expect(reasons == [.replaced, .dismissed, .dismissed])
        #expect(state.dismissAll() == nil)
    }
}
