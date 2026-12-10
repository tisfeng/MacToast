//
//  ToastLayoutCalculator.swift
//  MacToast
//

import CoreGraphics

/// Pure geometry helpers for positioning toast panels inside screen bounds.
enum ToastLayoutCalculator {
    /// Calculates the maximum toast content width for a screen's visible frame.
    static func maxContentWidth(
        for visibleFrame: CGRect,
        horizontalMargin: CGFloat = 24,
        maxWidth: CGFloat = 420
    ) -> CGFloat {
        let cappedMaxWidth = max(1, maxWidth)
        let availableWidth = visibleFrame.width - horizontalMargin * 2
        guard availableWidth > 0 else {
            return max(1, min(cappedMaxWidth, visibleFrame.width))
        }
        return min(cappedMaxWidth, max(min(200, availableWidth), availableWidth))
    }

    /// Computes a top-centered panel origin inside `visibleFrame`, below the menu bar and notch.
    static func topOrigin(
        panelSize: CGSize,
        visibleFrame: CGRect,
        topInset: CGFloat = 16,
        horizontalMargin: CGFloat = 16
    ) -> CGPoint {
        let desiredX = visibleFrame.midX - panelSize.width / 2
        let desiredY = visibleFrame.maxY - topInset - panelSize.height
        return clampOrigin(
            CGPoint(x: desiredX, y: desiredY),
            panelSize: panelSize,
            within: visibleFrame,
            horizontalInset: horizontalMargin,
            verticalInset: topInset
        )
    }

    /// Computes a panel origin near `anchorPoint`, flipping and clamping within `visibleFrame`.
    static func nearOrigin(
        panelSize: CGSize,
        anchorPoint: CGPoint,
        visibleFrame: CGRect,
        offset: CGVector = CGVector(dx: 14, dy: 14),
        edgeInset: CGFloat = 12
    ) -> CGPoint {
        let minX = visibleFrame.minX + edgeInset
        let maxX = visibleFrame.maxX - edgeInset - panelSize.width
        let minY = visibleFrame.minY + edgeInset
        let maxY = visibleFrame.maxY - edgeInset - panelSize.height

        var originX = anchorPoint.x + offset.dx
        if originX > maxX {
            originX = anchorPoint.x - offset.dx - panelSize.width
        }

        // AppKit origin is bottom-left: default placement is below-right of the anchor.
        var originY = anchorPoint.y - offset.dy - panelSize.height
        if originY < minY {
            originY = anchorPoint.y + offset.dy
        }

        let clampedX = clampCoordinate(originX, min: minX, max: maxX, fallback: visibleFrame.minX)
        let clampedY = clampCoordinate(originY, min: minY, max: maxY, fallback: visibleFrame.minY)
        return CGPoint(x: clampedX, y: clampedY)
    }

    private static func clampOrigin(
        _ origin: CGPoint,
        panelSize: CGSize,
        within visibleFrame: CGRect,
        horizontalInset: CGFloat,
        verticalInset: CGFloat
    ) -> CGPoint {
        let minX = visibleFrame.minX + horizontalInset
        let maxX = visibleFrame.maxX - horizontalInset - panelSize.width
        let minY = visibleFrame.minY + verticalInset
        let maxY = visibleFrame.maxY - verticalInset - panelSize.height

        return CGPoint(
            x: clampCoordinate(origin.x, min: minX, max: maxX, fallback: visibleFrame.minX),
            y: clampCoordinate(origin.y, min: minY, max: maxY, fallback: visibleFrame.minY)
        )
    }

    private static func clampCoordinate(
        _ value: CGFloat,
        min minValue: CGFloat,
        max maxValue: CGFloat,
        fallback: CGFloat
    ) -> CGFloat {
        guard minValue <= maxValue else {
            let midpoint = (minValue + maxValue) / 2.0
            return midpoint.isFinite ? midpoint : fallback
        }
        return Swift.min(Swift.max(value, minValue), maxValue)
    }
}
