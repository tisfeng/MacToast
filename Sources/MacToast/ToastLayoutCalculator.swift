//
//  ToastLayoutCalculator.swift
//  MacToast
//

import CoreGraphics

/// Pure geometry helpers for sizing and positioning toast panels inside screen bounds.
enum ToastLayoutCalculator {
    static let defaultMaxWidth: CGFloat = 420

    /// Returns whether `rect` has finite coordinates and strictly positive dimensions.
    static func isValidVisibleFrame(_ rect: CGRect) -> Bool {
        rect.origin.x.isFinite
            && rect.origin.y.isFinite
            && rect.size.width.isFinite
            && rect.size.height.isFinite
            && rect.size.width > 0
            && rect.size.height > 0
    }

    /// Returns `nil` when no fixed cap is requested, or a safe positive `maxWidth` value,
    /// falling back to `defaultMaxWidth` for invalid finite/non-finite input.
    static func normalizedMaxWidth(_ maxWidth: CGFloat?) -> CGFloat? {
        guard let maxWidth else {
            return nil
        }
        guard maxWidth.isFinite, maxWidth > 0 else {
            return defaultMaxWidth
        }
        return maxWidth
    }

    /// Calculates the maximum toast content width for a screen's visible frame.
    static func maxContentWidth(
        for visibleFrame: CGRect,
        horizontalMargin: CGFloat = 24,
        maxWidth: CGFloat? = defaultMaxWidth
    ) -> CGFloat {
        let cappedMaxWidth = normalizedMaxWidth(maxWidth)
        guard isValidVisibleFrame(visibleFrame) else {
            return cappedMaxWidth ?? defaultMaxWidth
        }

        let safeMargin = (horizontalMargin.isFinite && horizontalMargin >= 0) ? horizontalMargin : 0
        let availableWidth = visibleFrame.width - safeMargin * 2
        let screenBound = availableWidth > 0 ? availableWidth : visibleFrame.width
        if let cappedMaxWidth {
            return min(cappedMaxWidth, screenBound)
        }
        return screenBound
    }

    /// Calculates the maximum content bounding size inside `visibleFrame`.
    /// Returns `nil` when `visibleFrame` has non-finite or non-positive geometry.
    static func maxContentSize(
        for visibleFrame: CGRect,
        horizontalMargin: CGFloat = 24,
        verticalMargin: CGFloat = 16,
        maxWidth: CGFloat? = defaultMaxWidth
    ) -> CGSize? {
        guard isValidVisibleFrame(visibleFrame) else {
            return nil
        }

        let width = min(visibleFrame.width, maxContentWidth(
            for: visibleFrame,
            horizontalMargin: horizontalMargin,
            maxWidth: maxWidth
        ))

        let safeVerticalMargin = (verticalMargin.isFinite && verticalMargin >= 0) ? verticalMargin : 0
        let availableHeight = visibleFrame.height - safeVerticalMargin * 2
        let cappedHeight: CGFloat
        if availableHeight > 0 {
            cappedHeight = min(availableHeight, max(80, visibleFrame.height * 0.6))
        } else {
            cappedHeight = visibleFrame.height
        }

        let height = min(visibleFrame.height, cappedHeight)
        guard width > 0, height > 0 else {
            return nil
        }
        return CGSize(width: width, height: height)
    }

    /// Computes a panel frame at `position` completely contained within `visibleFrame`.
    static func frame(
        for position: ToastScreenPosition,
        panelSize: CGSize,
        visibleFrame: CGRect,
        verticalInset: CGFloat = 16,
        horizontalMargin: CGFloat = 16
    ) -> CGRect {
        guard isValidVisibleFrame(visibleFrame) else {
            return .zero
        }

        let safeSize = clampedPanelSize(panelSize, within: visibleFrame)
        let safeVerticalInset = (verticalInset.isFinite && verticalInset >= 0) ? verticalInset : 0
        let safeHorizontalMargin = (horizontalMargin.isFinite && horizontalMargin >= 0) ? horizontalMargin : 0

        let effectiveHorizontalInset = min(safeHorizontalMargin, max(0, (visibleFrame.width - safeSize.width) / 2))
        let minX = visibleFrame.minX + effectiveHorizontalInset
        let maxX = visibleFrame.maxX - effectiveHorizontalInset - safeSize.width

        let effectiveVerticalInset = min(safeVerticalInset, max(0, (visibleFrame.height - safeSize.height) / 2))
        let minY = visibleFrame.minY
        let maxY = visibleFrame.maxY - safeSize.height

        let desiredX: CGFloat
        switch position {
        case .topLeft, .left, .bottomLeft:
            desiredX = minX
        case .top, .center, .bottom:
            desiredX = visibleFrame.midX - safeSize.width / 2
        case .topRight, .right, .bottomRight:
            desiredX = maxX
        }

        let desiredY: CGFloat
        switch position {
        case .topLeft, .top, .topRight:
            desiredY = visibleFrame.maxY - effectiveVerticalInset - safeSize.height
        case .left, .center, .right:
            desiredY = visibleFrame.midY - safeSize.height / 2
        case .bottomLeft, .bottom, .bottomRight:
            desiredY = visibleFrame.minY + effectiveVerticalInset
        }

        let origin = CGPoint(
            x: clampCoordinate(desiredX, min: minX, max: maxX, fallback: visibleFrame.minX),
            y: clampCoordinate(desiredY, min: minY, max: maxY, fallback: visibleFrame.minY)
        )
        return CGRect(origin: origin, size: safeSize)
    }

    /// Computes a top-centered panel frame completely contained within `visibleFrame`.
    static func topFrame(
        panelSize: CGSize,
        visibleFrame: CGRect,
        topInset: CGFloat = 16,
        horizontalMargin: CGFloat = 16
    ) -> CGRect {
        frame(
            for: .top,
            panelSize: panelSize,
            visibleFrame: visibleFrame,
            verticalInset: topInset,
            horizontalMargin: horizontalMargin
        )
    }

    /// Computes a top-centered panel origin inside `visibleFrame`, below the menu bar and notch.
    static func topOrigin(
        panelSize: CGSize,
        visibleFrame: CGRect,
        topInset: CGFloat = 16,
        horizontalMargin: CGFloat = 16
    ) -> CGPoint {
        topFrame(
            panelSize: panelSize,
            visibleFrame: visibleFrame,
            topInset: topInset,
            horizontalMargin: horizontalMargin
        ).origin
    }

    /// Computes a near-anchor panel frame flipped and completely contained within `visibleFrame`.
    static func nearFrame(
        panelSize: CGSize,
        anchorPoint: CGPoint,
        visibleFrame: CGRect,
        offset: CGVector = CGVector(dx: 14, dy: 14),
        edgeInset: CGFloat = 12
    ) -> CGRect {
        guard isValidVisibleFrame(visibleFrame) else {
            return .zero
        }
        guard anchorPoint.x.isFinite, anchorPoint.y.isFinite else {
            return topFrame(panelSize: panelSize, visibleFrame: visibleFrame)
        }

        let safeSize = clampedPanelSize(panelSize, within: visibleFrame)
        let safeEdgeInset = (edgeInset.isFinite && edgeInset >= 0) ? edgeInset : 0
        let safeOffsetDX = offset.dx.isFinite ? offset.dx : 14
        let safeOffsetDY = offset.dy.isFinite ? offset.dy : 14

        let effectiveInsetX = min(safeEdgeInset, max(0, (visibleFrame.width - safeSize.width) / 2))
        let effectiveInsetY = min(safeEdgeInset, max(0, (visibleFrame.height - safeSize.height) / 2))

        let minX = visibleFrame.minX + effectiveInsetX
        let maxX = visibleFrame.maxX - effectiveInsetX - safeSize.width
        let minY = visibleFrame.minY + effectiveInsetY
        let maxY = visibleFrame.maxY - effectiveInsetY - safeSize.height

        var originX = anchorPoint.x + safeOffsetDX
        if originX > maxX {
            originX = anchorPoint.x - safeOffsetDX - safeSize.width
        }

        // AppKit origin is bottom-left: default placement is below-right of the anchor.
        var originY = anchorPoint.y - safeOffsetDY - safeSize.height
        if originY < minY {
            originY = anchorPoint.y + safeOffsetDY
        }

        let origin = CGPoint(
            x: clampCoordinate(originX, min: minX, max: maxX, fallback: visibleFrame.minX),
            y: clampCoordinate(originY, min: minY, max: maxY, fallback: visibleFrame.minY)
        )
        return CGRect(origin: origin, size: safeSize)
    }

    /// Computes a panel origin near `anchorPoint`, flipping and clamping within `visibleFrame`.
    static func nearOrigin(
        panelSize: CGSize,
        anchorPoint: CGPoint,
        visibleFrame: CGRect,
        offset: CGVector = CGVector(dx: 14, dy: 14),
        edgeInset: CGFloat = 12
    ) -> CGPoint {
        nearFrame(
            panelSize: panelSize,
            anchorPoint: anchorPoint,
            visibleFrame: visibleFrame,
            offset: offset,
            edgeInset: edgeInset
        ).origin
    }

    private static func clampedPanelSize(_ panelSize: CGSize, within visibleFrame: CGRect) -> CGSize {
        let minDimW = min(1, visibleFrame.width)
        let minDimH = min(1, visibleFrame.height)
        let width = (panelSize.width.isFinite && panelSize.width > 0)
            ? min(max(panelSize.width, minDimW), visibleFrame.width)
            : minDimW
        let height = (panelSize.height.isFinite && panelSize.height > 0)
            ? min(max(panelSize.height, minDimH), visibleFrame.height)
            : minDimH
        return CGSize(width: width, height: height)
    }

    private static func clampCoordinate(
        _ value: CGFloat,
        min minValue: CGFloat,
        max maxValue: CGFloat,
        fallback: CGFloat
    ) -> CGFloat {
        guard value.isFinite else {
            return fallback
        }
        guard minValue <= maxValue else {
            let midpoint = (minValue + maxValue) / 2.0
            return midpoint.isFinite ? midpoint : fallback
        }
        return Swift.min(Swift.max(value, minValue), maxValue)
    }
}
