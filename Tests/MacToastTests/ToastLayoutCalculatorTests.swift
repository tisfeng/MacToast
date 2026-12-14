//
//  ToastLayoutCalculatorTests.swift
//  MacToastTests
//

import CoreGraphics
@testable import MacToast
import Testing

@Suite("Toast Layout Calculator")
struct ToastLayoutCalculatorTests {
    @Test("Caps banner max width on normal screens, supports nil for screen-available width, and sanitizes invalid maxWidth")
    func maxContentWidthBounds() {
        let standardFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame) == 420)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: nil) == 1392)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: .nan) == 420)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: .infinity) == 420)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: -50) == 420)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: 0) == 420)
        #expect(ToastLayoutCalculator.maxContentWidth(for: standardFrame, maxWidth: 300) == 300)

        let narrowFrame = CGRect(x: 0, y: 0, width: 320, height: 480)
        #expect(ToastLayoutCalculator.maxContentWidth(for: narrowFrame) == 272)
        #expect(ToastLayoutCalculator.maxContentWidth(for: narrowFrame, maxWidth: nil) == 272)

        let tinyFrame = CGRect(x: 0, y: 0, width: 120, height: 200)
        #expect(ToastLayoutCalculator.maxContentWidth(for: tinyFrame) == 72)

        let ultraNarrowFrame = CGRect(x: 0, y: 0, width: 30, height: 200)
        #expect(ToastLayoutCalculator.maxContentWidth(for: ultraNarrowFrame) == 30)
        #expect(ToastLayoutCalculator.maxContentWidth(for: ultraNarrowFrame, maxWidth: nil) == 30)

        #expect(ToastLayoutCalculator.maxContentWidth(for: .zero, maxWidth: nil) == 420)
    }

    @Test("Caps maxContentSize safely on short and degenerate visible frames")
    func maxContentSizeBounds() {
        let shortFrame = CGRect(x: 0, y: 0, width: 400, height: 60)
        let shortSize = ToastLayoutCalculator.maxContentSize(for: shortFrame)
        #expect(shortSize != nil)
        if let shortSize {
            #expect(shortSize.width <= shortFrame.width)
            #expect(shortSize.height <= shortFrame.height)
            #expect(shortSize.height == 28)
        }

        let veryShortFrame = CGRect(x: 0, y: 0, width: 400, height: 24)
        let veryShortSize = ToastLayoutCalculator.maxContentSize(for: veryShortFrame)
        #expect(veryShortSize == CGSize(width: 352, height: 24))

        #expect(ToastLayoutCalculator.maxContentSize(for: .zero) == nil)
        #expect(ToastLayoutCalculator.maxContentSize(for: CGRect(x: CGFloat.nan, y: 0, width: 100, height: 100)) == nil)
    }

    @Test("Positions top banner inside secondary screen with negative origin and notch inset")
    func topOriginOnSecondaryScreen() {
        let secondaryVisibleFrame = CGRect(x: -1920, y: 80, width: 1920, height: 1000)
        let panelSize = CGSize(width: 280, height: 52)

        let frame = ToastLayoutCalculator.topFrame(
            panelSize: panelSize,
            visibleFrame: secondaryVisibleFrame
        )

        #expect(frame.origin.x == -1100)
        #expect(frame.origin.y == 1012)
        #expect(secondaryVisibleFrame.contains(frame))
        #expect(frame.minX >= secondaryVisibleFrame.minX + 16)
        #expect(frame.maxX <= secondaryVisibleFrame.maxX - 16)
        #expect(frame.maxY <= secondaryVisibleFrame.maxY - 16)
    }

    @Test("Flips and clamps near-anchor HUD across all four screen corners")
    func nearFrameCornerFlips() {
        let visibleFrame = CGRect(x: 0, y: 40, width: 1280, height: 760)
        let panelSize = CGSize(width: 240, height: 48)

        let bottomRightAnchor = CGPoint(x: 1265, y: 55)
        let flippedBottomRight = ToastLayoutCalculator.nearFrame(
            panelSize: panelSize,
            anchorPoint: bottomRightAnchor,
            visibleFrame: visibleFrame
        )
        #expect(flippedBottomRight.origin == CGPoint(x: 1011, y: 69))
        #expect(visibleFrame.contains(flippedBottomRight))

        let topLeftAnchor = CGPoint(x: 5, y: 795)
        let flippedTopLeft = ToastLayoutCalculator.nearFrame(
            panelSize: panelSize,
            anchorPoint: topLeftAnchor,
            visibleFrame: visibleFrame
        )
        #expect(visibleFrame.contains(flippedTopLeft))
        #expect(flippedTopLeft.minX >= visibleFrame.minX + 12)
        #expect(flippedTopLeft.maxY <= visibleFrame.maxY - 12)

        let topRightAnchor = CGPoint(x: 1275, y: 795)
        let flippedTopRight = ToastLayoutCalculator.nearFrame(
            panelSize: panelSize,
            anchorPoint: topRightAnchor,
            visibleFrame: visibleFrame
        )
        #expect(visibleFrame.contains(flippedTopRight))
        #expect(flippedTopRight.maxX <= visibleFrame.maxX - 12)
        #expect(flippedTopRight.maxY <= visibleFrame.maxY - 12)

        let bottomLeftAnchor = CGPoint(x: 5, y: 45)
        let flippedBottomLeft = ToastLayoutCalculator.nearFrame(
            panelSize: panelSize,
            anchorPoint: bottomLeftAnchor,
            visibleFrame: visibleFrame
        )
        #expect(visibleFrame.contains(flippedBottomLeft))
        #expect(flippedBottomLeft.minX >= visibleFrame.minX + 12)
        #expect(flippedBottomLeft.minY >= visibleFrame.minY + 12)
    }

    @Test("Clamps oversized panel completely inside tiny visible frame")
    func oversizedPanelClamp() {
        let tinyFrame = CGRect(x: 100, y: 100, width: 180, height: 80)
        let largePanel = CGSize(width: 220, height: 120)

        let topFrame = ToastLayoutCalculator.topFrame(
            panelSize: largePanel,
            visibleFrame: tinyFrame
        )
        let nearFrame = ToastLayoutCalculator.nearFrame(
            panelSize: largePanel,
            anchorPoint: CGPoint(x: 150, y: 140),
            visibleFrame: tinyFrame
        )

        #expect(tinyFrame.contains(topFrame))
        #expect(tinyFrame.contains(nearFrame))
        #expect(topFrame == tinyFrame)
        #expect(nearFrame == tinyFrame)
    }

    @Test("Positions all nine screen placements accurately and inside visibleFrame")
    func allNineScreenPlacements() {
        let visibleFrame = CGRect(x: -1920, y: 40, width: 1920, height: 1000)
        let panelSize = CGSize(width: 240, height: 48)

        let expectedOrigins: [(ToastScreenPosition, CGPoint)] = [
            (.topLeft, CGPoint(x: -1904, y: 976)),
            (.top, CGPoint(x: -1080, y: 976)),
            (.topRight, CGPoint(x: -256, y: 976)),
            (.left, CGPoint(x: -1904, y: 516)),
            (.center, CGPoint(x: -1080, y: 516)),
            (.right, CGPoint(x: -256, y: 516)),
            (.bottomLeft, CGPoint(x: -1904, y: 56)),
            (.bottom, CGPoint(x: -1080, y: 56)),
            (.bottomRight, CGPoint(x: -256, y: 56)),
        ]

        for (position, expectedOrigin) in expectedOrigins {
            let frame = ToastLayoutCalculator.frame(
                for: position,
                panelSize: panelSize,
                visibleFrame: visibleFrame
            )
            #expect(frame.origin == expectedOrigin)
            #expect(frame.size == panelSize)
            #expect(visibleFrame.contains(frame))
        }

        let tinyFrame = CGRect(x: 10, y: 20, width: 100, height: 60)
        let oversized = CGSize(width: 200, height: 90)
        let positions: [ToastScreenPosition] = [
            .topLeft, .top, .topRight,
            .left, .center, .right,
            .bottomLeft, .bottom, .bottomRight,
        ]
        for position in positions {
            let clamped = ToastLayoutCalculator.frame(
                for: position,
                panelSize: oversized,
                visibleFrame: tinyFrame
            )
            #expect(tinyFrame.contains(clamped))
            #expect(clamped == tinyFrame)
        }
    }

    @Test("Clamps vertical inset symmetrically for top and bottom placements in short visible frames")
    func shortVisibleFrameSymmetricVerticalInset() {
        let shortFrame = CGRect(x: 0, y: 0, width: 400, height: 60)
        let panelSize = CGSize(width: 200, height: 44)

        let topFrame = ToastLayoutCalculator.frame(
            for: .top,
            panelSize: panelSize,
            visibleFrame: shortFrame,
            verticalInset: 16
        )
        let bottomFrame = ToastLayoutCalculator.frame(
            for: .bottom,
            panelSize: panelSize,
            visibleFrame: shortFrame,
            verticalInset: 16
        )

        #expect(shortFrame.contains(topFrame))
        #expect(shortFrame.contains(bottomFrame))
        #expect(shortFrame.maxY - topFrame.maxY == 8)
        #expect(bottomFrame.minY - shortFrame.minY == 8)
    }
}
