//
//  ScreenResolverTests.swift
//  MacToastTests
//

import CoreGraphics
@testable import MacToast
import Testing

@Suite("Screen Resolver")
@MainActor
struct ScreenResolverTests {
    private let primary = ScreenDescriptor(
        id: 1,
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
        localizedName: "Built-in"
    )

    private let secondary = ScreenDescriptor(
        id: 2,
        frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: -1920, y: 40, width: 1920, height: 1040),
        localizedName: "External"
    )

    @Test("Rejects non-finite anchor points for near placement")
    func rejectsNonFiniteAnchors() {
        let screens = [primary, secondary]
        #expect(
            ScreenResolver.resolve(
                target: .near(point: CGPoint(x: CGFloat.nan, y: 100), preferred: primary),
                screens: screens,
                mainScreen: primary,
                mouseLocation: CGPoint(x: 100, y: 100)
            ) == nil
        )
        #expect(
            ScreenResolver.resolve(
                target: .near(point: CGPoint(x: 100, y: CGFloat.infinity), preferred: primary),
                screens: screens,
                mainScreen: primary,
                mouseLocation: CGPoint(x: 100, y: 100)
            ) == nil
        )
        #expect(
            ScreenResolver.resolve(
                target: .near(point: CGPoint(x: -CGFloat.infinity, y: 100), preferred: nil),
                screens: screens,
                mainScreen: primary,
                mouseLocation: CGPoint(x: 100, y: 100)
            ) == nil
        )
    }

    @Test("Matches closed screen edges without jumping to fallback screen")
    func matchesClosedScreenEdges() {
        let screens = [primary, secondary]

        let topRightEdge = ScreenResolver.resolve(
            target: .cursor(preferred: nil),
            screens: screens,
            mainScreen: secondary,
            mouseLocation: CGPoint(x: 1440, y: 900)
        )
        #expect(topRightEdge?.screenID == 1)

        let secondaryTopEdge = ScreenResolver.resolve(
            target: .near(point: CGPoint(x: -500, y: 1080), preferred: nil),
            screens: screens,
            mainScreen: primary,
            mouseLocation: CGPoint(x: 100, y: 100)
        )
        #expect(secondaryTopEdge?.screenID == 2)
    }

    @Test("Selects nearest screen when anchor sits in a gap between displays")
    func selectsNearestScreenInGap() {
        let left = ScreenDescriptor(id: 10, frame: CGRect(x: 0, y: 0, width: 1000, height: 800))
        let right = ScreenDescriptor(id: 20, frame: CGRect(x: 1100, y: 0, width: 1000, height: 800))

        let closerToRight = ScreenResolver.resolve(
            target: .near(point: CGPoint(x: 1080, y: 400), preferred: nil),
            screens: [left, right],
            mainScreen: left,
            mouseLocation: CGPoint(x: 100, y: 100)
        )
        #expect(closerToRight?.screenID == 20)

        let closerToLeft = ScreenResolver.resolve(
            target: .near(point: CGPoint(x: 1010, y: 400), preferred: nil),
            screens: [left, right],
            mainScreen: right,
            mouseLocation: CGPoint(x: 1500, y: 100)
        )
        #expect(closerToLeft?.screenID == 10)
    }

    @Test("Preserves explicit screen priority and screenPosition on resolve and re-resolve")
    func explicitScreenLifecycle() {
        let initial = ScreenResolver.resolve(
            target: .screen(position: .topRight, preferred: secondary),
            screens: [primary, secondary],
            mainScreen: primary,
            mouseLocation: CGPoint(x: 200, y: 200)
        )
        #expect(initial?.screenID == 2)
        #expect(initial?.screenPosition == .topRight)

        guard let initial else { return }

        let resizedSecondary = ScreenDescriptor(
            id: 2,
            frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: -1920, y: 80, width: 1920, height: 1000),
            localizedName: "External"
        )
        let updated = ScreenResolver.reResolve(
            previous: initial,
            target: .screen(position: .topRight, preferred: secondary),
            screens: [primary, resizedSecondary],
            mainScreen: primary
        )
        #expect(updated?.visibleFrame == resizedSecondary.visibleFrame)
        #expect(updated?.screenPosition == .topRight)

        let disconnected = ScreenResolver.reResolve(
            previous: initial,
            target: .screen(position: .topRight, preferred: secondary),
            screens: [primary],
            mainScreen: primary
        )
        #expect(disconnected == nil)
    }

    @Test("Maps all nine placement shorthands to corresponding screen positions")
    func mapsAllPlacementShorthands() {
        let cases: [(ToastPlacement, ToastScreenPosition)] = [
            (.topLeft, .topLeft),
            (.top, .top),
            (.topRight, .topRight),
            (.left, .left),
            (.center, .center),
            (.right, .right),
            (.bottomLeft, .bottomLeft),
            (.bottom, .bottom),
            (.bottomRight, .bottomRight),
        ]
        for (placement, expectedPosition) in cases {
            let resolved = ScreenResolver.resolve(
                target: ScreenResolver.target(from: placement),
                screens: [primary],
                mainScreen: primary,
                mouseLocation: CGPoint(x: 200, y: 200)
            )
            #expect(resolved?.screenPosition == expectedPosition)
        }
    }
}
