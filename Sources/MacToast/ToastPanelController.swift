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
    private var activeToken: UUID?
    private var activeScreenID: UInt32?
    private var activeHostingController: NSHostingController<AnyView>?
    private var animationGeneration: UInt64 = 0

    init() {
        self.panel = ToastPanel()
    }

    func present(
        _ content: AnyView,
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat,
        layoutProvider: (CGSize, CGRect) -> CGRect,
        shouldCommit: () -> Bool
    ) -> Bool {
        let visibleFrame = screen.visibleFrame
        guard let maxSize = ToastLayoutCalculator.maxContentSize(for: visibleFrame, maxWidth: maxWidth) else {
            return false
        }

        let hostingController = NSHostingController(rootView: content)
        hostingController.sizingOptions = []

        let panelSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        let targetFrame = layoutProvider(panelSize, visibleFrame)
        guard ToastLayoutCalculator.isValidVisibleFrame(targetFrame) else {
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
        activeHostingController = hostingController

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if reduceMotion {
            panel.contentViewController = hostingController
            panel.setFrame(targetFrame, display: true)
            panel.alphaValue = 1
            panel.orderFrontRegardless()
            panel.invalidateShadow()
            return true
        }

        if wasVisibleOnSameScreen {
            // Keep panel visible on in-place replacement (including recovering from an in-flight fade-out).
            panel.contentViewController = hostingController
            panel.orderFrontRegardless()

            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.14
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
        panel.contentViewController = hostingController
        panel.setFrame(startFrame, display: false)
        panel.orderFrontRegardless()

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

    func reposition(
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat,
        layoutProvider: (CGSize, CGRect) -> CGRect
    ) -> Bool {
        guard token == activeToken,
              let hostingController = activeHostingController,
              let maxSize = ToastLayoutCalculator.maxContentSize(for: screen.visibleFrame, maxWidth: maxWidth) else {
            return false
        }

        let panelSize = measurePanelSize(hostingController: hostingController, maxSize: maxSize)
        let targetFrame = layoutProvider(panelSize, screen.visibleFrame)
        guard ToastLayoutCalculator.isValidVisibleFrame(targetFrame) else {
            return false
        }

        activeScreenID = screen.screenID
        panel.setFrame(targetFrame, display: true)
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
            activeHostingController = nil
            panel.contentViewController = nil
            return
        }

        animationGeneration &+= 1
        let expectedGeneration = animationGeneration
        let dismissingToken = activeToken

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
        activeHostingController = nil
        panel.orderOut(nil)
        panel.contentViewController = nil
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
        activeHostingController = nil
        panel.orderOut(nil)
        panel.contentViewController = nil
    }
}

private final class ToastPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .floating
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
