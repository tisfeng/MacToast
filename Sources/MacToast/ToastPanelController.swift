//
//  ToastPanelController.swift
//  MacToast
//

import AppKit
import SwiftUI

/// Manages the non-activating floating panel that renders SwiftUI toast views.
@MainActor
final class ToastPanelController: ToastPresenting {
    private let panel: ToastPanel
    private let containerView: NSView
    private let isReduceMotionEnabled: () -> Bool
    private var activeToken: UUID?
    private var activeScreenID: UInt32?
    private var activeHostingController: NSHostingController<AnyView>?
    private var animationGeneration: UInt64 = 0

    var panelFrame: CGRect {
        panel.frame
    }

    init(
        isReduceMotionEnabled: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        let container = NSView(frame: .zero)
        container.autoresizingMask = [.width, .height]
        self.containerView = container
        self.panel = ToastPanel(contentView: container)
        self.isReduceMotionEnabled = isReduceMotionEnabled
    }

    func present(
        _ content: AnyView,
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat?,
        windowLevel: NSWindow.Level,
        hasShadow: Bool,
        layoutProvider: (CGSize, CGRect) -> CGRect,
        shouldCommit: () -> Bool
    ) -> Bool {
        let visibleFrame = screen.visibleFrame
        guard let maxSize = ToastLayoutCalculator.maxContentSize(for: visibleFrame, maxWidth: maxWidth) else {
            return false
        }

        let hostingController = NSHostingController(rootView: content)
        hostingController.sizingOptions = []

        let initialSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        let initialTargetFrame = layoutProvider(initialSize, visibleFrame)
        guard ToastLayoutCalculator.isValidVisibleFrame(initialTargetFrame) else {
            return false
        }

        guard shouldCommit() else {
            return false
        }

        animationGeneration &+= 1
        let expectedGeneration = animationGeneration
        let wasVisibleOnSameScreen = panel.isVisible && activeScreenID == screen.screenID

        activeToken = token
        activeScreenID = screen.screenID

        let reduceMotion = isReduceMotionEnabled()
        if !wasVisibleOnSameScreen && !reduceMotion {
            // Hide before moving/mounting so cross-screen replacements never flash the previous toast.
            panel.alphaValue = 0
        }

        // Mount into the panel container first so SwiftUI resolves real window backingScaleFactor
        // and appearance metrics, then re-measure before displaying to avoid 0.5-1pt truncation or wrap.
        applyPanelFrameImmediately(initialTargetFrame, display: false)
        mountHostingController(hostingController)
        hostingController.view.layoutSubtreeIfNeeded()

        let measuredSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        guard shouldCommit(), activeToken == token, animationGeneration == expectedGeneration else {
            if activeToken == token {
                activeToken = nil
                activeScreenID = nil
                panel.orderOut(nil)
                clearMountedContent()
            }
            return false
        }

        let measuredTargetFrame = layoutProvider(measuredSize, visibleFrame)
        let targetFrame = ToastLayoutCalculator.isValidVisibleFrame(measuredTargetFrame)
            ? measuredTargetFrame
            : initialTargetFrame

        let shadowChanged = panel.hasShadow != hasShadow
        panel.level = windowLevel
        panel.hasShadow = hasShadow

        if reduceMotion {
            applyPanelFrameImmediately(targetFrame, display: false)
            hostingController.view.frame = containerView.bounds
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            panel.displayIfNeeded()
            panel.invalidateShadow()
            return true
        }

        if wasVisibleOnSameScreen {
            // Cancel any in-flight entry frame animation and apply target frame before displaying
            // so SwiftUI never observes stale or intermediate animated sizes.
            applyPanelFrameImmediately(targetFrame, display: false)
            hostingController.view.frame = containerView.bounds
            panel.orderFrontRegardless()
            if shadowChanged && hasShadow {
                panel.displayIfNeeded()
            }
            panel.invalidateShadow()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
            } completionHandler: { [weak self] in
                Task { @MainActor in
                    guard let self, self.animationGeneration == expectedGeneration else { return }
                    self.panel.invalidateShadow()
                }
            }
            return true
        }

        let startY: CGFloat
        switch screen.screenPosition {
        case .bottomLeft, .bottom, .bottomRight:
            startY = max(visibleFrame.minY, targetFrame.origin.y - 6)
        case .left, .center, .right:
            startY = targetFrame.origin.y
        case .topLeft, .top, .topRight, .none:
            startY = min(visibleFrame.maxY - targetFrame.height, targetFrame.origin.y + 6)
        }
        let startFrame = NSRect(
            x: targetFrame.origin.x,
            y: startY,
            width: targetFrame.width,
            height: targetFrame.height
        )
        panel.alphaValue = 0
        applyPanelFrameImmediately(startFrame, display: false)
        hostingController.view.frame = containerView.bounds
        panel.orderFrontRegardless()
        if shadowChanged {
            panel.invalidateShadow()
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1
            panel.animator().setFrame(targetFrame, display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.animationGeneration == expectedGeneration else { return }
                self.panel.invalidateShadow()
            }
        }
        return true
    }

    func updateWindowLevel(_ level: NSWindow.Level, token: UUID) {
        guard activeToken == token, panel.level != level else {
            return
        }
        panel.level = level
        if panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func updateHasShadow(_ hasShadow: Bool, token: UUID) {
        guard activeToken == token, panel.hasShadow != hasShadow else {
            return
        }
        panel.hasShadow = hasShadow
        if panel.isVisible {
            panel.invalidateShadow()
        }
    }

    func reposition(
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat?,
        layoutProvider: (CGSize, CGRect) -> CGRect
    ) -> Bool {
        guard token == activeToken,
              let hostingController = activeHostingController,
              let maxSize = ToastLayoutCalculator.maxContentSize(for: screen.visibleFrame, maxWidth: maxWidth) else {
            return false
        }

        let initialSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        let initialTargetFrame = layoutProvider(initialSize, screen.visibleFrame)
        guard ToastLayoutCalculator.isValidVisibleFrame(initialTargetFrame) else {
            return false
        }

        activeScreenID = screen.screenID
        applyPanelFrameImmediately(initialTargetFrame, display: false)
        hostingController.view.frame = containerView.bounds
        hostingController.view.layoutSubtreeIfNeeded()

        // Re-measure after moving onto the target screen so backingScaleFactor changes take effect.
        let measuredSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        guard token == activeToken, activeHostingController === hostingController else {
            return false
        }
        let measuredTargetFrame = layoutProvider(measuredSize, screen.visibleFrame)
        let targetFrame = ToastLayoutCalculator.isValidVisibleFrame(measuredTargetFrame)
            ? measuredTargetFrame
            : initialTargetFrame

        applyPanelFrameImmediately(targetFrame, display: true)
        hostingController.view.frame = containerView.bounds
        panel.invalidateShadow()
        return true
    }

    func dismiss(token: UUID?) {
        if let token, token != activeToken {
            return
        }
        guard panel.isVisible else {
            activeToken = nil
            activeScreenID = nil
            clearMountedContent()
            return
        }

        animationGeneration &+= 1
        let expectedGeneration = animationGeneration
        let dismissingToken = activeToken

        let reduceMotion = isReduceMotionEnabled()
        if reduceMotion {
            finishDismiss(expectedToken: dismissingToken, expectedGeneration: expectedGeneration)
            return
        }

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                self?.finishDismiss(expectedToken: dismissingToken, expectedGeneration: expectedGeneration)
            }
        }
    }

    func invalidate() {
        animationGeneration &+= 1
        activeToken = nil
        activeScreenID = nil
        panel.orderOut(nil)
        clearMountedContent()
    }

    private func applyPanelFrameImmediately(_ frame: NSRect, display: Bool) {
        // Zero-duration animator commit cancels any in-flight AppKit frame animation so it
        // cannot overwrite the new toast's frame on a subsequent tick.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            panel.animator().setFrame(frame, display: display)
        }
        panel.setFrame(frame, display: display)
    }

    private func mountHostingController(_ hostingController: NSHostingController<AnyView>) {
        clearMountedContent()

        // Host SwiftUI inside a plain container subview instead of panel.contentViewController
        // so NSHostingView never writes back window content extrema or animated window frames.
        let hostedView = hostingController.view
        hostedView.translatesAutoresizingMaskIntoConstraints = true
        hostedView.autoresizingMask = [.width, .height]
        hostedView.frame = containerView.bounds
        containerView.addSubview(hostedView)
        activeHostingController = hostingController
    }

    private func clearMountedContent() {
        activeHostingController?.view.removeFromSuperview()
        activeHostingController = nil
    }

    private func measurePanelSize(
        hostingController: NSHostingController<AnyView>,
        maxSize: CGSize
    ) -> CGSize {
        let measured = hostingController.sizeThatFits(in: maxSize)
        let rawWidth = (measured.width.isFinite && measured.width > 0) ? ceil(measured.width) : maxSize.width
        let rawHeight = (measured.height.isFinite && measured.height > 0) ? ceil(measured.height) : maxSize.height
        let minDimW = min(1, maxSize.width)
        let minDimH = min(1, maxSize.height)
        return CGSize(
            width: max(minDimW, min(rawWidth, maxSize.width)),
            height: max(minDimH, min(rawHeight, maxSize.height))
        )
    }

    private func finishDismiss(expectedToken: UUID?, expectedGeneration: UInt64) {
        guard expectedToken == activeToken, expectedGeneration == animationGeneration else {
            return
        }
        activeToken = nil
        activeScreenID = nil
        panel.orderOut(nil)
        clearMountedContent()
    }
}

private final class ToastPanel: NSPanel {
    init(contentView: NSView) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        self.contentView = contentView
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
