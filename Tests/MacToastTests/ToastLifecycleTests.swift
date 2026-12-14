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
    func coalescingBehavior() throws {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now
        let window: Duration = .milliseconds(400)

        let first = state.commitPresentation(
            coalesceKey: "banner:ok",
            screenID: 1,
            screenPosition: .top,
            anchorPoint: nil,
            now: start,
            deadline: start.advanced(by: .seconds(2)),
            onDismiss: nil
        )

        let secondNow = start + .milliseconds(200)
        let coalescedResult = state.coalesceIfEligible(
            coalesceKey: "banner:ok",
            coalesceWindow: window,
            screenID: 1,
            screenPosition: .top,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: secondNow,
            deadline: secondNow.advanced(by: .seconds(2))
        )
        let coalesced = try #require(coalescedResult)
        #expect(coalesced.handle == first.handle)
        #expect(coalesced.timerGeneration > first.timerGeneration)
        #expect(coalesced.deadline == secondNow.advanced(by: .seconds(2)))

        let boundaryNow = start + window
        let atBoundary = state.coalesceIfEligible(
            coalesceKey: "banner:ok",
            coalesceWindow: window,
            screenID: 1,
            screenPosition: .top,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: boundaryNow,
            deadline: boundaryNow.advanced(by: .seconds(2))
        )
        #expect(atBoundary == nil)

        let boundaryCommit = state.commitPresentation(
            coalesceKey: "banner:ok",
            screenID: 1,
            screenPosition: .top,
            anchorPoint: nil,
            now: boundaryNow,
            deadline: boundaryNow.advanced(by: .seconds(2)),
            onDismiss: nil
        )
        #expect(boundaryCommit.handle != first.handle)

        let crossScreenNow = boundaryNow + .milliseconds(50)
        let crossScreen = state.coalesceIfEligible(
            coalesceKey: "banner:ok",
            coalesceWindow: window,
            screenID: 2,
            screenPosition: .top,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: crossScreenNow,
            deadline: crossScreenNow.advanced(by: .seconds(2))
        )
        #expect(crossScreen == nil)

        let crossScreenCommit = state.commitPresentation(
            coalesceKey: "banner:ok",
            screenID: 2,
            screenPosition: .top,
            anchorPoint: nil,
            now: crossScreenNow,
            deadline: crossScreenNow.advanced(by: .seconds(2)),
            onDismiss: nil
        )
        #expect(crossScreenCommit.handle != boundaryCommit.handle)

        let crossPositionNow = crossScreenNow + .milliseconds(50)
        let crossPosition = state.coalesceIfEligible(
            coalesceKey: "banner:ok",
            coalesceWindow: window,
            screenID: 2,
            screenPosition: .bottomRight,
            anchorPoint: nil,
            hasDismissHandler: false,
            now: crossPositionNow,
            deadline: crossPositionNow.advanced(by: .seconds(2))
        )
        #expect(crossPosition == nil)
    }

    @Test("Coalesces near-anchor HUD only within 4pt threshold")
    func nearAnchorThreshold() throws {
        var state = ToastLifecycleState()
        let start = ContinuousClock.now
        let window: Duration = .milliseconds(400)

        let initial = state.commitPresentation(
            coalesceKey: "copied",
            screenID: 1,
            screenPosition: nil,
            anchorPoint: CGPoint(x: 100, y: 100),
            now: start,
            deadline: start.advanced(by: .seconds(2)),
            onDismiss: nil
        )

        let closeNow = start + .milliseconds(100)
        let closeResult = state.coalesceIfEligible(
            coalesceKey: "copied",
            coalesceWindow: window,
            screenID: 1,
            screenPosition: nil,
            anchorPoint: CGPoint(x: 102, y: 102),
            hasDismissHandler: false,
            now: closeNow,
            deadline: closeNow.advanced(by: .seconds(2))
        )
        let closeRepeat = try #require(closeResult)
        #expect(closeRepeat.handle == initial.handle)

        let movedNow = start + .milliseconds(150)
        let movedRepeat = state.coalesceIfEligible(
            coalesceKey: "copied",
            coalesceWindow: window,
            screenID: 1,
            screenPosition: nil,
            anchorPoint: CGPoint(x: 120, y: 100),
            hasDismissHandler: false,
            now: movedNow,
            deadline: movedNow.advanced(by: .seconds(2))
        )
        #expect(movedRepeat == nil)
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
