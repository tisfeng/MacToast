//
//  ToastTests.swift
//  MacToastTests
//

import AppKit
import os
import SwiftUI
@testable import MacToast
import Testing

@Suite("Toast Integration")
@MainActor
struct ToastTests {
    @Test("Handles re-entrant show inside onDismiss(.replaced) without state split")
    func reentrantShowInReplacedCallback() async {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        var events: [String] = []
        var cHandle: ToastHandle?

        let aHandle = toast.show("A", onDismiss: { reason in
            events.append("A:\(reason)")
            if reason == .replaced {
                cHandle = toast.show("C", onDismiss: { cReason in
                    events.append("C:\(cReason)")
                })
            }
        })

        let bHandle = toast.show("B", onDismiss: { reason in
            events.append("B:\(reason)")
        })

        #expect(aHandle != bHandle)
        #expect(cHandle != nil)
        #expect(presenter.activeToken == cHandle?.id)
        #expect(presenter.isVisible)
        #expect(events == ["A:replaced", "B:replaced"])

        toast.dismiss(bHandle)
        #expect(presenter.isVisible)
        #expect(presenter.activeToken == cHandle?.id)

        await clock.waitUntilScheduledCount(3)
        await clock.advance(by: .seconds(2))
        await Task.yield()

        #expect(!presenter.isVisible)
        #expect(presenter.activeToken == nil)
        #expect(events == ["A:replaced", "B:replaced", "C:timeout"])
    }

    @Test("Handles re-entrant dismissAll inside onDismiss(.replaced)")
    func reentrantDismissAllInReplacedCallback() async {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        var events: [String] = []
        _ = toast.show("A", onDismiss: { reason in
            events.append("A:\(reason)")
            if reason == .replaced {
                toast.dismissAll()
            }
        })

        _ = toast.show("B", onDismiss: { reason in
            events.append("B:\(reason)")
        })

        #expect(!presenter.isVisible)
        #expect(presenter.activeToken == nil)
        #expect(events == ["A:replaced", "B:dismissed"])

        await clock.advance(by: .seconds(5))
        await Task.yield()
        #expect(events == ["A:replaced", "B:dismissed"])
    }

    @Test("Aborts outer presentation when content builder or measurement re-enters")
    func reentrantContentBuilderAndMeasurement() {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        var events: [String] = []
        _ = toast.show("A", onDismiss: { events.append("A:\($0)") })

        // Case 1: Re-entry during @ViewBuilder construction
        _ = toast.show(onDismiss: { events.append("B:\($0)") }) {
            _ = toast.show("C", onDismiss: { events.append("C:\($0)") })
            return Text("B")
        }

        #expect(events == ["A:replaced", "B:dismissed"])
        #expect(presenter.presentCount == 2)
        #expect(presenter.isVisible)

        // Case 2: Re-entry during SwiftUI view measurement before commit
        presenter.onMeasure = {
            _ = toast.show("D", onDismiss: { events.append("D:\($0)") })
        }
        _ = toast.show(onDismiss: { events.append("E:\($0)") }) {
            Text("E")
        }

        #expect(events == ["A:replaced", "B:dismissed", "C:replaced", "E:dismissed"])
        #expect(presenter.presentCount == 3)
        #expect(presenter.isVisible)
    }

    @Test("Schedules dismissal using absolute deadline and extends deadline when coalesced")
    func absoluteDeadlineAndCoalescing() async {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        let options1 = ToastOptions(duration: .seconds(2), coalesceKey: "copy", coalesceWindow: .milliseconds(500))
        let h1 = toast.show("Copied", options: options1)
        let firstExpectedDeadline = clock.now.advanced(by: .seconds(2))
        await clock.waitUntilScheduledCount(1)
        #expect(clock.lastDeadline == firstExpectedDeadline)

        await clock.advance(by: .milliseconds(300))
        let options2 = ToastOptions(duration: .seconds(4), coalesceKey: "copy", coalesceWindow: .milliseconds(500))
        let h2 = toast.show("Copied again", options: options2)
        let secondExpectedDeadline = clock.now.advanced(by: .seconds(4))
        await clock.waitUntilScheduledCount(2)
        #expect(h2 == h1)
        #expect(presenter.presentCount == 1)
        #expect(clock.lastDeadline == secondExpectedDeadline)

        await clock.advance(by: .seconds(3))
        await Task.yield()
        #expect(presenter.isVisible)

        await clock.advance(by: .seconds(1))
        await Task.yield()
        #expect(!presenter.isVisible)
    }

    @Test("Never shortens active deadline when a shorter coalesced request arrives, and extends equal durations")
    func coalescingDeadlineNeverShortens() async {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        // Long (4s) -> short (0.5s) within coalesce window: keep original 4s deadline.
        let initialOptions = ToastOptions(duration: .seconds(4), coalesceKey: "warn", coalesceWindow: .milliseconds(500))
        let h1 = toast.show("Long warning", options: initialOptions)
        let originalDeadline = clock.now.advanced(by: .seconds(4))
        await clock.waitUntilScheduledCount(1)
        #expect(clock.lastDeadline == originalDeadline)

        await clock.advance(by: .milliseconds(200))
        let shorterOptions = ToastOptions(duration: .milliseconds(500), coalesceKey: "warn", coalesceWindow: .milliseconds(500))
        let h2 = toast.show("Short warning", options: shorterOptions)
        await clock.waitUntilScheduledCount(2)
        #expect(h2 == h1)
        #expect(presenter.presentCount == 1)
        #expect(clock.lastDeadline == originalDeadline)

        // Equal duration (4s) within coalesce window: extend to new later deadline.
        await clock.advance(by: .milliseconds(100))
        let equalOptions = ToastOptions(duration: .seconds(4), coalesceKey: "warn", coalesceWindow: .milliseconds(500))
        let expectedExtendedDeadline = clock.now.advanced(by: .seconds(4))
        let h3 = toast.show("Equal warning", options: equalOptions)
        await clock.waitUntilScheduledCount(3)
        #expect(h3 == h1)
        #expect(clock.lastDeadline == expectedExtendedDeadline)

        await clock.advance(by: .seconds(3))
        await Task.yield()
        #expect(presenter.isVisible)

        await clock.advance(by: .seconds(1))
        await Task.yield()
        #expect(!presenter.isVisible)
    }

    @Test("Synchronously reports dismissed for empty messages or missing screens without disturbing active toast")
    func emptyMessageAndMissingScreen() {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        var reasons: [ToastDismissReason] = []
        let activeHandle = toast.show("Active")
        #expect(presenter.isVisible)

        let emptyHandle = toast.show("   \n ", onDismiss: { reasons.append($0) })
        #expect(emptyHandle != activeHandle)
        #expect(reasons == [.dismissed])
        #expect(presenter.isVisible)
        #expect(presenter.activeToken == activeHandle.id)

        resolver.nextResolvedScreen = nil
        let missingScreenHandle = toast.show("No screen", onDismiss: { reasons.append($0) })
        #expect(missingScreenHandle != activeHandle)
        #expect(reasons == [.dismissed, .dismissed])
        #expect(presenter.activeToken == activeHandle.id)
    }

    @Test("Cancels timer and invalidates presenter when self-constructed Toast deallocates")
    func deinitCleansUpSelfConstructedToast() async {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()

        var scopedToast: Toast? = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)
        _ = scopedToast?.show("Scoped")
        await clock.waitUntilScheduledCount(1)
        #expect(presenter.isVisible)
        #expect(clock.activeWaiterCount == 1)
        scopedToast = nil

        // Allow MainActor cleanup task scheduled in deinit to run.
        await presenter.waitUntilInvalidated()

        #expect(presenter.invalidateCount == 1)
        #expect(!presenter.isVisible)
        #expect(clock.activeWaiterCount == 0)
    }

    @Test("Repositions or dismisses active toast on screen parameter change notifications")
    func screenParameterChangeHandling() async throws {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let center = NotificationCenter()
        let toast = Toast(
            panelPresenter: presenter,
            screenResolver: resolver,
            clock: clock,
            notificationCenter: center
        )

        var reasons: [ToastDismissReason] = []
        _ = toast.show("Resizable", onDismiss: { reasons.append($0) })
        #expect(presenter.isVisible)

        let resized = ResolvedScreen(
            screenID: 1,
            visibleFrame: CGRect(x: 0, y: 60, width: 1280, height: 740),
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: ScreenDescriptor(id: 1, frame: CGRect(x: 0, y: 0, width: 1280, height: 800))
        )
        resolver.nextReResolvedScreen = resized
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await Task.yield()

        #expect(presenter.repositionCount == 1)
        let repositionedFrame = try #require(presenter.lastFrame)
        #expect(resized.visibleFrame.contains(repositionedFrame))
        #expect(presenter.isVisible)

        resolver.nextReResolvedScreen = nil
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await Task.yield()

        #expect(!presenter.isVisible)
        #expect(reasons == [.dismissed])
    }

    @Test("Supports static convenience API via Toast.shared")
    func staticConvenienceAPI() {
        var reasons: [ToastDismissReason] = []
        let handle = Toast.show("   ", onDismiss: { reasons.append($0) })
        Toast.dismiss(handle)
        let emptyAtCorner = Toast.show("   ", kind: .info, at: .topRight, onDismiss: { reasons.append($0) })
        Toast.dismiss(emptyAtCorner)
        Toast.dismissAll()
        #expect(reasons == [.dismissed, .dismissed])
    }

    @Test("Presents banner and custom views at explicit screen positions with at: convenience API")
    func explicitPlacementConvenienceAPI() {
        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        _ = toast.show("Top Right", kind: .success, at: .topRight)
        #expect(presenter.lastFrame == CGRect(x: 1224, y: 815, width: 200, height: 44))

        _ = toast.show("Top Left", kind: .info, at: .topLeft)
        #expect(presenter.lastFrame == CGRect(x: 16, y: 815, width: 200, height: 44))

        _ = toast.show(at: .bottomLeft, duration: .seconds(1)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green)
        }
        #expect(presenter.lastFrame == CGRect(x: 16, y: 16, width: 200, height: 44))

        _ = toast.show("Center", at: .center)
        #expect(presenter.lastFrame == CGRect(x: 620, y: 415.5, width: 200, height: 44))
        #expect(presenter.lastMaxWidth == 420)

        _ = toast.show(
            "Single-line auto width banner",
            kind: .info,
            options: ToastOptions(placement: .top, maxWidth: nil, lineLimit: 1)
        )
        #expect(presenter.lastMaxWidth == nil)
    }

    @Test("Uses .popUpMenu by default and applies custom windowLevel across present, reuse, replacement, and coalescing")
    func windowLevelPropagationAndCoalescing() async {
        #expect(ToastOptions.default.windowLevel == .popUpMenu)

        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        _ = toast.show("Default")
        #expect(presenter.lastWindowLevel == .popUpMenu)

        _ = toast.show("At Corner", at: .topRight)
        #expect(presenter.lastWindowLevel == .popUpMenu)

        _ = toast.show("Floating", options: ToastOptions(windowLevel: .floating))
        #expect(presenter.lastWindowLevel == .floating)

        let customLevel = NSWindow.Level(rawValue: 20)
        _ = toast.show(options: ToastOptions(placement: .cursor, windowLevel: customLevel)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green)
        }
        #expect(presenter.lastWindowLevel == customLevel)

        // Omitting windowLevel on subsequent presentation restores .popUpMenu.
        _ = toast.show("Restored default")
        #expect(presenter.lastWindowLevel == .popUpMenu)

        // Empty message or missing screen with a different windowLevel does not disturb active toast.
        _ = toast.show("Active Floating", options: ToastOptions(windowLevel: .floating))
        #expect(presenter.lastWindowLevel == .floating)
        let presentCountBeforeInvalid = presenter.presentCount

        _ = toast.show("   ", options: ToastOptions(windowLevel: .normal))
        #expect(presenter.presentCount == presentCountBeforeInvalid)
        #expect(presenter.lastWindowLevel == .floating)

        let savedScreen = resolver.nextResolvedScreen
        resolver.nextResolvedScreen = nil
        _ = toast.show("Missing screen", options: ToastOptions(windowLevel: .normal))
        #expect(presenter.presentCount == presentCountBeforeInvalid)
        #expect(presenter.lastWindowLevel == .floating)
        resolver.nextResolvedScreen = savedScreen

        // Coalescing updates windowLevel in place while preserving handle and non-shortening deadline.
        let h1 = toast.show(
            "Syncing",
            options: ToastOptions(duration: .seconds(4), coalesceKey: "sync", coalesceWindow: .milliseconds(500), windowLevel: .floating)
        )
        let originalDeadline = clock.now.advanced(by: .seconds(4))
        await clock.waitUntilScheduledCount(7)
        #expect(presenter.lastWindowLevel == .floating)
        let presentsBeforeCoalesce = presenter.presentCount

        await clock.advance(by: .milliseconds(150))
        let h2 = toast.show(
            "Syncing",
            options: ToastOptions(duration: .milliseconds(500), coalesceKey: "sync", coalesceWindow: .milliseconds(500), windowLevel: .statusBar)
        )
        await clock.waitUntilScheduledCount(8)
        #expect(h2 == h1)
        #expect(presenter.presentCount == presentsBeforeCoalesce)
        #expect(presenter.windowLevelUpdateCount == 1)
        #expect(presenter.lastWindowLevel == .statusBar)
        #expect(clock.lastDeadline == originalDeadline)

        // Stale token update is ignored.
        presenter.updateWindowLevel(.normal, token: UUID())
        #expect(presenter.lastWindowLevel == .statusBar)

        // Pre-commit re-entry does not allow aborted outer request to overwrite inner windowLevel.
        presenter.onMeasure = {
            _ = toast.show("Inner", options: ToastOptions(windowLevel: .popUpMenu))
        }
        _ = toast.show(options: ToastOptions(windowLevel: .normal)) {
            Text("Outer")
        }
        #expect(presenter.lastWindowLevel == .popUpMenu)
    }

    @Test("Uses hasShadow = true by default and syncs custom shadow across present, reuse, replacement, and coalescing")
    func hasShadowPropagationAndCoalescing() async {
        #expect(ToastOptions.default.hasShadow)

        let clock = FakeToastClock()
        let presenter = RecordingPanelPresenter()
        let resolver = MockScreenResolver()
        let toast = Toast(panelPresenter: presenter, screenResolver: resolver, clock: clock)

        _ = toast.show("Default")
        #expect(presenter.lastHasShadow == true)

        _ = toast.show("At Corner", at: .topRight)
        #expect(presenter.lastHasShadow == true)

        _ = toast.show(options: ToastOptions(placement: .cursor, hasShadow: false)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
        }
        #expect(presenter.lastHasShadow == false)

        // Omitting hasShadow on a subsequent presentation restores true.
        _ = toast.show("Restored shadow")
        #expect(presenter.lastHasShadow == true)

        // Empty message or missing screen with hasShadow: false does not disturb active toast.
        let presentCountBeforeInvalid = presenter.presentCount
        _ = toast.show("   ", options: ToastOptions(hasShadow: false))
        #expect(presenter.presentCount == presentCountBeforeInvalid)
        #expect(presenter.lastHasShadow == true)

        let savedScreen = resolver.nextResolvedScreen
        resolver.nextResolvedScreen = nil
        _ = toast.show("Missing screen", options: ToastOptions(hasShadow: false))
        #expect(presenter.presentCount == presentCountBeforeInvalid)
        #expect(presenter.lastHasShadow == true)
        resolver.nextResolvedScreen = savedScreen

        // Coalescing updates hasShadow in place while preserving handle and non-shortening deadline.
        let h1 = toast.show(
            "Copying",
            options: ToastOptions(
                duration: .seconds(4),
                coalesceKey: "copy",
                coalesceWindow: .milliseconds(500),
                hasShadow: false
            )
        )
        let originalDeadline = clock.now.advanced(by: .seconds(4))
        await clock.waitUntilScheduledCount(5)
        #expect(presenter.lastHasShadow == false)
        let presentsBeforeCoalesce = presenter.presentCount

        await clock.advance(by: .milliseconds(100))
        let h2 = toast.show(
            "Copying",
            options: ToastOptions(
                duration: .milliseconds(500),
                coalesceKey: "copy",
                coalesceWindow: .milliseconds(500),
                hasShadow: false
            )
        )
        await clock.waitUntilScheduledCount(6)
        #expect(h2 == h1)
        #expect(presenter.hasShadowUpdateCount == 0)
        #expect(presenter.lastHasShadow == false)

        await clock.advance(by: .milliseconds(100))
        let h3 = toast.show(
            "Copying",
            options: ToastOptions(
                duration: .milliseconds(500),
                coalesceKey: "copy",
                coalesceWindow: .milliseconds(500),
                hasShadow: true
            )
        )
        await clock.waitUntilScheduledCount(7)
        #expect(h3 == h1)
        #expect(presenter.presentCount == presentsBeforeCoalesce)
        #expect(presenter.hasShadowUpdateCount == 1)
        #expect(presenter.lastHasShadow == true)
        #expect(clock.lastDeadline == originalDeadline)

        // Stale token update is ignored.
        presenter.updateHasShadow(false, token: UUID())
        #expect(presenter.lastHasShadow == true)

        // Pre-commit re-entry does not allow aborted outer request to overwrite inner hasShadow.
        presenter.onMeasure = {
            _ = toast.show("Inner", options: ToastOptions(hasShadow: true))
        }
        _ = toast.show(options: ToastOptions(hasShadow: false)) {
            Text("Outer")
        }
        #expect(presenter.lastHasShadow == true)
    }

    @Test("Measures ToastBannerView and ToastIconHUDView cleanly across short, long Chinese, and narrow bounds")
    func bannerAndHUDViewSizing() {
        let shortController = NSHostingController(
            rootView: ToastBannerView(message: "Saved", kind: .success)
        )
        shortController.sizingOptions = []
        let shortSize = shortController.sizeThatFits(in: CGSize(width: 420, height: 400))
        #expect(shortSize.width > 0 && shortSize.width <= 420)
        #expect(shortSize.height > 0 && shortSize.height <= 400)

        let longChinese = "这是一段用于测试自动换行与高度测量的较长中文提示内容，包含多行说明以及连续字符 https://example.com/very/long/path/without/spaces。"
        let narrowController = NSHostingController(
            rootView: ToastBannerView(message: longChinese, kind: .warning)
        )
        narrowController.sizingOptions = []
        let narrowSize = narrowController.sizeThatFits(in: CGSize(width: 240, height: 300))
        #expect(narrowSize.width > 0 && narrowSize.width <= 240)
        #expect(narrowSize.height > shortSize.height)
        #expect(narrowSize.height <= 300)

        let singleLineController = NSHostingController(
            rootView: ToastBannerView(message: longChinese, kind: .info, lineLimit: 1)
        )
        singleLineController.sizingOptions = []
        let singleLineSize = singleLineController.sizeThatFits(in: CGSize(width: 240, height: 300))
        #expect(singleLineSize.width <= 240)
        #expect(singleLineSize.height == shortSize.height)

        let clampedLineLimitController = NSHostingController(
            rootView: ToastBannerView(message: longChinese, kind: .info, lineLimit: 0)
        )
        clampedLineLimitController.sizingOptions = []
        let clampedLineLimitSize = clampedLineLimitController.sizeThatFits(in: CGSize(width: 240, height: 300))
        #expect(clampedLineLimitSize.height == shortSize.height)

        let shortHeightController = NSHostingController(
            rootView: ToastBannerView(
                message: String(repeating: "Line of text\n", count: 10),
                kind: .warning,
                lineLimit: nil
            )
        )
        shortHeightController.sizingOptions = []
        let shortHeightSize = shortHeightController.sizeThatFits(in: CGSize(width: 240, height: 60))
        #expect(shortHeightSize.height <= 60)

        let hudController = NSHostingController(
            rootView: ToastIconHUDView(systemImage: "checkmark", tint: .green)
        )
        hudController.sizingOptions = []
        let hudSize = hudController.sizeThatFits(in: CGSize(width: 420, height: 400))
        #expect(hudSize.width == 40)
        #expect(hudSize.height == 40)

        let regularHUDController = NSHostingController(
            rootView: ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .regular)
        )
        regularHUDController.sizingOptions = []
        let regularHUDSize = regularHUDController.sizeThatFits(in: CGSize(width: 420, height: 400))
        #expect(regularHUDSize.width == 40)
        #expect(regularHUDSize.height == 40)

        let compactHUDController = NSHostingController(
            rootView: ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
        )
        compactHUDController.sizingOptions = []
        let compactHUDSize = compactHUDController.sizeThatFits(in: CGSize(width: 420, height: 400))
        #expect(compactHUDSize.width == 26)
        #expect(compactHUDSize.height == 26)

        let sizeSet: Set<ToastIconHUDSize> = [.regular, .compact]
        #expect(sizeSet.count == 2)
        #expect(ToastIconHUDSize.regular.dimension == 40)
        #expect(ToastIconHUDSize.regular.cornerRadius == 10)
        #expect(ToastIconHUDSize.regular.borderOpacity == 0.12)
        #expect(ToastIconHUDSize.compact.dimension == 26)
        #expect(ToastIconHUDSize.compact.cornerRadius == 6)
        #expect(ToastIconHUDSize.compact.borderOpacity == 0.08)
    }

    @Test("Handles rapid size-changing replacements on real ToastPanelController without constraint loops")
    func realPanelControllerRapidReplacements() {
        _ = NSApplication.shared
        let controller = ToastPanelController()
        let descriptor = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
            localizedName: "Main"
        )
        let topRightScreen = ResolvedScreen(
            screenID: 1,
            visibleFrame: descriptor.visibleFrame,
            screenPosition: .topRight,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: descriptor
        )
        let cursorScreen = ResolvedScreen(
            screenID: 1,
            visibleFrame: descriptor.visibleFrame,
            screenPosition: nil,
            anchorPoint: CGPoint(x: 1380, y: 871),
            explicitDescriptor: nil,
            resolvedDescriptor: descriptor
        )

        func presentAndDrain(
            _ view: AnyView,
            token: UUID,
            screen: ResolvedScreen,
            hasShadow: Bool = true
        ) -> Bool {
            let ok = controller.present(
                view,
                token: token,
                screen: screen,
                maxWidth: 420,
                windowLevel: .popUpMenu,
                hasShadow: hasShadow,
                layoutProvider: { size, visibleFrame in
                    if let anchor = screen.anchorPoint {
                        ToastLayoutCalculator.nearFrame(
                            panelSize: size,
                            anchorPoint: anchor,
                            visibleFrame: visibleFrame
                        )
                    } else {
                        ToastLayoutCalculator.frame(
                            for: screen.screenPosition ?? .top,
                            panelSize: size,
                            visibleFrame: visibleFrame
                        )
                    }
                },
                shouldCommit: { true }
            )
            RunLoop.main.run(until: Date().addingTimeInterval(0.03))
            return ok
        }

        let token1 = UUID()
        #expect(
            presentAndDrain(
                AnyView(ToastIconHUDView(systemImage: "checkmark", tint: .green)),
                token: token1,
                screen: cursorScreen
            )
        )

        let token2 = UUID()
        #expect(
            presentAndDrain(
                AnyView(ToastBannerView(
                    message: "OCR result is empty.\nPlease manually select a language and try again.",
                    kind: .warning
                )),
                token: token2,
                screen: topRightScreen
            )
        )

        let token3 = UUID()
        #expect(
            presentAndDrain(
                AnyView(ToastBannerView(message: "Top Right", kind: .info)),
                token: token3,
                screen: topRightScreen
            )
        )

        controller.dismiss(token: token3)
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))

        let token4 = UUID()
        #expect(
            presentAndDrain(
                AnyView(ToastBannerView(message: "Saved to clipboard", kind: .success)),
                token: token4,
                screen: topRightScreen
            )
        )

        controller.invalidate()
        RunLoop.main.run(until: Date().addingTimeInterval(0.03))
    }

    @Test("Cancels in-flight entry frame animation when replaced so the new toast keeps its measured size")
    func rapidReplacementCancelsInFlightEntryFrameAnimation() async {
        _ = NSApplication.shared
        let controller = ToastPanelController(isReduceMotionEnabled: { false })
        let descriptor = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
            localizedName: "Main"
        )
        let topScreen = ResolvedScreen(
            screenID: 1,
            visibleFrame: descriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: descriptor
        )

        let layout: (CGSize, CGRect) -> CGRect = { size, visibleFrame in
            ToastLayoutCalculator.frame(for: .top, panelSize: size, visibleFrame: visibleFrame)
        }

        // First toast starts the 0.18s entry frame animation with a narrow width ("Saved to clipboard").
        #expect(
            controller.present(
                AnyView(ToastBannerView(message: "Saved to clipboard", kind: .success)),
                token: UUID(),
                screen: topScreen,
                maxWidth: 420,
                windowLevel: .floating,
                hasShadow: false,
                layoutProvider: layout,
                shouldCommit: { true }
            )
        )
        try? await Task.sleep(for: .milliseconds(40))

        // Replace mid-animation with a wider 2-line warning toast and verify the old animation never overwrites it.
        var expectedWarningFrame: CGRect = .zero
        let spyBox = PanelSpyBox()
        let secondToken = UUID()
        #expect(
            controller.present(
                AnyView(
                    VStack(spacing: 0) {
                        ToastBannerView(
                            message: "OCR result is empty.\nPlease manually select a language and try again.",
                            kind: .warning
                        )
                        PanelSpyView(box: spyBox)
                            .frame(width: 1, height: 1)
                    }
                ),
                token: secondToken,
                screen: topScreen,
                maxWidth: 420,
                windowLevel: .statusBar,
                hasShadow: false,
                layoutProvider: { size, visibleFrame in
                    let frame = ToastLayoutCalculator.frame(for: .top, panelSize: size, visibleFrame: visibleFrame)
                    expectedWarningFrame = frame
                    return frame
                },
                shouldCommit: { true }
            )
        )

        // Coalesced level and shadow updates mid-animation preserve animation completion and update attributes.
        controller.updateWindowLevel(.popUpMenu, token: secondToken)
        controller.updateHasShadow(true, token: secondToken)

        // Wait past the original 0.18s entry animation duration.
        try? await Task.sleep(for: .milliseconds(250))
        #expect(controller.panelFrame.size == expectedWarningFrame.size)
        #expect(abs(controller.panelFrame.origin.x - expectedWarningFrame.origin.x) <= 1)
        #expect(abs(controller.panelFrame.origin.y - expectedWarningFrame.origin.y) <= 1)
        #expect(spyBox.window?.level == .popUpMenu)
        #expect(spyBox.window?.hasShadow == true)
        #expect(spyBox.window?.alphaValue == 1)

        controller.invalidate()
        try? await Task.sleep(for: .milliseconds(30))
    }

    @Test("Applies default and custom windowLevel on real NSPanel across replacement, coalescing, cross-screen, reuse, reposition, and abort")
    func realPanelWindowLevelLifecycle() async throws {
        _ = NSApplication.shared
        let clock = FakeToastClock()
        let controller = ToastPanelController(isReduceMotionEnabled: { true })
        let resolver = MockScreenResolver()
        let center = NotificationCenter()
        let toast = Toast(
            panelPresenter: controller,
            screenResolver: resolver,
            clock: clock,
            notificationCenter: center
        )

        func pumpMainRunLoop() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }

        // 1. Default presentation uses .popUpMenu and preserves non-activating passthrough panel attributes.
        let defaultBox = PanelSpyBox()
        _ = toast.show(options: .default) {
            SpyContentView(box: defaultBox, label: "Default")
        }
        pumpMainRunLoop()

        let panel = try #require(defaultBox.window as? NSPanel)
        #expect(panel.level == .popUpMenu)
        #expect(panel.level.rawValue == NSWindow.Level.popUpMenu.rawValue)
        #expect(panel.isFloatingPanel)
        #expect(!panel.styleMask.contains(.titled))
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.hidesOnDeactivate)
        #expect(panel.collectionBehavior == [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle])
        #expect(!panel.canBecomeKey)
        #expect(!panel.canBecomeMain)
        #expect(panel.isVisible)

        // 2. Same-screen replacement updates panel level down to .normal (0) while reusing panel.
        let normalBox = PanelSpyBox()
        _ = toast.show(options: ToastOptions(windowLevel: .normal)) {
            SpyContentView(box: normalBox, label: "Normal")
        }
        pumpMainRunLoop()
        #expect(normalBox.window === panel)
        #expect(panel.level == .normal)
        #expect(panel.level.rawValue == 0)
        #expect(panel.styleMask.contains(.nonactivatingPanel))
        #expect(panel.ignoresMouseEvents)
        #expect(!panel.hidesOnDeactivate)

        // 3. Coalescing preserves view/handle and updates panel level in place (both up and down).
        let coalesceBox = PanelSpyBox()
        let h1 = toast.show(
            options: ToastOptions(duration: .seconds(4), coalesceKey: "k", coalesceWindow: .milliseconds(500), windowLevel: .floating)
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce")
        }
        pumpMainRunLoop()
        #expect(coalesceBox.window === panel)
        #expect(panel.level == .floating)
        #expect(coalesceBox.buildCount == 1)

        await clock.advance(by: .milliseconds(100))
        let h2 = toast.show(
            options: ToastOptions(duration: .seconds(4), coalesceKey: "k", coalesceWindow: .milliseconds(500), windowLevel: .popUpMenu)
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce Updated")
        }
        pumpMainRunLoop()
        #expect(h2 == h1)
        #expect(coalesceBox.buildCount == 1)
        #expect(panel.level == .popUpMenu)

        await clock.advance(by: .milliseconds(100))
        let h3 = toast.show(
            options: ToastOptions(duration: .seconds(4), coalesceKey: "k", coalesceWindow: .milliseconds(500), windowLevel: .modalPanel)
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce Down")
        }
        pumpMainRunLoop()
        #expect(h3 == h1)
        #expect(coalesceBox.buildCount == 1)
        #expect(panel.level == .modalPanel)

        // 4. Reposition on screen parameter changes actually moves the panel and preserves current level.
        let frameBeforeReposition = panel.frame
        let resizedDescriptor = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1280, height: 760),
            visibleFrame: CGRect(x: 0, y: 60, width: 1280, height: 680),
            localizedName: "Resized"
        )
        let resizedScreen = ResolvedScreen(
            screenID: 1,
            visibleFrame: resizedDescriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: resizedDescriptor
        )
        resolver.nextReResolvedScreen = resizedScreen
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await Task.yield()
        pumpMainRunLoop()
        #expect(panel.frame != frameBeforeReposition)
        #expect(resizedScreen.visibleFrame.contains(panel.frame))
        #expect(panel.level == .modalPanel)

        // 5. Cross-screen replacement updates panel level while reusing panel; stale token update is ignored.
        let secondaryDescriptor = ScreenDescriptor(
            id: 2,
            frame: CGRect(x: 0, y: 0, width: 1280, height: 800),
            visibleFrame: CGRect(x: 0, y: 0, width: 1280, height: 775),
            localizedName: "Secondary"
        )
        let secondaryScreen = ResolvedScreen(
            screenID: 2,
            visibleFrame: secondaryDescriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: secondaryDescriptor
        )
        resolver.nextResolvedScreen = secondaryScreen
        let crossBox = PanelSpyBox()
        let crossHandle = toast.show(options: ToastOptions(windowLevel: .floating)) {
            SpyContentView(box: crossBox, label: "CrossScreen")
        }
        pumpMainRunLoop()
        #expect(crossBox.window === panel)
        #expect(panel.level == .floating)

        controller.updateWindowLevel(.screenSaver, token: h1.id)
        #expect(panel.level == .floating)
        #expect(panel.isVisible)

        // 6. Reuse after explicit dismiss restores default .popUpMenu when omitted.
        toast.dismiss(crossHandle)
        pumpMainRunLoop()
        #expect(!panel.isVisible)

        let reuseBox = PanelSpyBox()
        _ = toast.show(options: .default) {
            SpyContentView(box: reuseBox, label: "Reused")
        }
        pumpMainRunLoop()
        #expect(reuseBox.window === panel)
        #expect(panel.level == .popUpMenu)

        toast.dismissAll()
        pumpMainRunLoop()

        // 7. Aborted pre-commit presentation on ToastPanelController does not overwrite current panel level.
        var commitChecks = 0
        let aborted = controller.present(
            AnyView(ToastBannerView(message: "Aborted", kind: .info)),
            token: UUID(),
            screen: secondaryScreen,
            maxWidth: 420,
            windowLevel: .screenSaver,
            hasShadow: false,
            layoutProvider: { size, visibleFrame in
                ToastLayoutCalculator.frame(for: .top, panelSize: size, visibleFrame: visibleFrame)
            },
            shouldCommit: {
                commitChecks += 1
                return commitChecks == 1
            }
        )
        #expect(!aborted)
        #expect(panel.level == .popUpMenu)
        #expect(panel.hasShadow)
    }

    @Test("Applies hasShadow and compact/regular HUD sizing on real NSPanel across reuse, replacement, coalescing, and animation")
    func realPanelHasShadowAndHUDLifecycle() async throws {
        _ = NSApplication.shared
        let clock = FakeToastClock()
        let controller = ToastPanelController(isReduceMotionEnabled: { true })
        let resolver = MockScreenResolver()
        let center = NotificationCenter()
        let toast = Toast(
            panelPresenter: controller,
            screenResolver: resolver,
            clock: clock,
            notificationCenter: center
        )

        func pumpMainRunLoop() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }

        // 1. Default presentation has shadow enabled; regular HUD measures 40x40.
        let regularBox = PanelSpyBox()
        _ = toast.show(options: ToastOptions(placement: .cursor)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green)
                .overlay(alignment: .bottomTrailing) {
                    PanelSpyView(box: regularBox)
                        .frame(width: 1, height: 1)
                }
        }
        pumpMainRunLoop()

        let panel = try #require(regularBox.window as? NSPanel)
        #expect(panel.hasShadow)
        #expect(panel.frame.size == CGSize(width: 40, height: 40))

        // 2. Same-screen replacement with compact HUD (hasShadow: false) reuses panel and measures 26x26.
        let compactBox = PanelSpyBox()
        let compactHandle = toast.show(options: ToastOptions(placement: .cursor, hasShadow: false)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
                .overlay(alignment: .bottomTrailing) {
                    PanelSpyView(box: compactBox)
                        .frame(width: 1, height: 1)
                }
        }
        pumpMainRunLoop()
        #expect(compactBox.window === panel)
        #expect(!panel.hasShadow)
        #expect(panel.frame.size == CGSize(width: 26, height: 26))

        // 3. Immediate same-screen replacement to banner with default hasShadow restores shadow on reused panel.
        let bannerBox = PanelSpyBox()
        _ = toast.show(options: .default) {
            SpyContentView(box: bannerBox, label: "Copied")
        }
        pumpMainRunLoop()
        #expect(bannerBox.window === panel)
        #expect(panel.hasShadow)

        // 4. Dismiss after hasShadow: false compact HUD and reuse with default banner restores shadow.
        _ = toast.show(options: ToastOptions(placement: .cursor, hasShadow: false)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
        }
        pumpMainRunLoop()
        #expect(!panel.hasShadow)

        toast.dismissAll()
        pumpMainRunLoop()
        #expect(!panel.isVisible)

        _ = toast.show("Restored Banner")
        pumpMainRunLoop()
        #expect(panel.isVisible)
        #expect(panel.hasShadow)

        toast.dismissAll()
        pumpMainRunLoop()
        #expect(!panel.isVisible)

        let postDismissBannerBox = PanelSpyBox()
        _ = toast.show(options: .default) {
            SpyContentView(box: postDismissBannerBox, label: "Restored")
        }
        pumpMainRunLoop()
        #expect(postDismissBannerBox.window === panel)
        #expect(panel.hasShadow)
        #expect(panel.isVisible)

        // 5. Coalescing preserves view/handle and toggles hasShadow in place.
        let coalesceBox = PanelSpyBox()
        let h1 = toast.show(
            options: ToastOptions(
                duration: .seconds(4),
                coalesceKey: "shadow-coalesce",
                coalesceWindow: .milliseconds(500),
                hasShadow: false
            )
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce Shadow")
        }
        pumpMainRunLoop()
        #expect(coalesceBox.window === panel)
        #expect(!panel.hasShadow)
        #expect(coalesceBox.buildCount == 1)

        await clock.advance(by: .milliseconds(100))
        let h2 = toast.show(
            options: ToastOptions(
                duration: .seconds(4),
                coalesceKey: "shadow-coalesce",
                coalesceWindow: .milliseconds(500),
                hasShadow: true
            )
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce Shadow On")
        }
        pumpMainRunLoop()
        #expect(h2 == h1)
        #expect(coalesceBox.buildCount == 1)
        #expect(panel.hasShadow)

        await clock.advance(by: .milliseconds(100))
        let h3 = toast.show(
            options: ToastOptions(
                duration: .seconds(4),
                coalesceKey: "shadow-coalesce",
                coalesceWindow: .milliseconds(500),
                hasShadow: false
            )
        ) {
            SpyContentView(box: coalesceBox, label: "Coalesce Shadow Off")
        }
        pumpMainRunLoop()
        #expect(h3 == h1)
        #expect(coalesceBox.buildCount == 1)
        #expect(!panel.hasShadow)

        // 6. Reposition on screen parameter changes preserves current hasShadow (false).
        let frameBeforeReposition = panel.frame
        let resizedDescriptor = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1280, height: 760),
            visibleFrame: CGRect(x: 0, y: 60, width: 1280, height: 680),
            localizedName: "Resized"
        )
        let resizedScreen = ResolvedScreen(
            screenID: 1,
            visibleFrame: resizedDescriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: resizedDescriptor
        )
        resolver.nextReResolvedScreen = resizedScreen
        center.post(name: NSApplication.didChangeScreenParametersNotification, object: nil)
        await Task.yield()
        pumpMainRunLoop()
        #expect(panel.frame != frameBeforeReposition)
        #expect(resizedScreen.visibleFrame.contains(panel.frame))
        #expect(!panel.hasShadow)

        // 7. Cross-screen replacement restores hasShadow: true; stale token update is ignored.
        let secondaryDescriptor = ScreenDescriptor(
            id: 2,
            frame: CGRect(x: 0, y: 0, width: 1280, height: 800),
            visibleFrame: CGRect(x: 0, y: 0, width: 1280, height: 775),
            localizedName: "Secondary"
        )
        let secondaryScreen = ResolvedScreen(
            screenID: 2,
            visibleFrame: secondaryDescriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: secondaryDescriptor
        )
        resolver.nextResolvedScreen = secondaryScreen
        let crossBox = PanelSpyBox()
        _ = toast.show(options: ToastOptions(hasShadow: true)) {
            SpyContentView(box: crossBox, label: "CrossScreen Shadow")
        }
        pumpMainRunLoop()
        #expect(crossBox.window === panel)
        #expect(panel.hasShadow)

        controller.updateHasShadow(false, token: compactHandle.id)
        #expect(panel.hasShadow)

        // 8. Aborted pre-commit presentation does not overwrite current panel.hasShadow.
        var commitChecks = 0
        let aborted = controller.present(
            AnyView(ToastBannerView(message: "Aborted", kind: .info)),
            token: UUID(),
            screen: secondaryScreen,
            maxWidth: 420,
            windowLevel: .popUpMenu,
            hasShadow: false,
            layoutProvider: { size, visibleFrame in
                ToastLayoutCalculator.frame(for: .top, panelSize: size, visibleFrame: visibleFrame)
            },
            shouldCommit: {
                commitChecks += 1
                return commitChecks == 1
            }
        )
        #expect(!aborted)
        #expect(panel.hasShadow)

        toast.dismissAll()
        pumpMainRunLoop()

        // 9. Animated (non-Reduce-Motion) panel reuse restores shadow from false to true.
        let animatedController = ToastPanelController(isReduceMotionEnabled: { false })
        let animatedToast = Toast(
            panelPresenter: animatedController,
            screenResolver: MockScreenResolver(),
            clock: FakeToastClock()
        )
        let animCompactBox = PanelSpyBox()
        _ = animatedToast.show(options: ToastOptions(placement: .cursor, hasShadow: false)) {
            ToastIconHUDView(systemImage: "checkmark", tint: .green, size: .compact)
                .overlay(alignment: .bottomTrailing) {
                    PanelSpyView(box: animCompactBox)
                        .frame(width: 1, height: 1)
                }
        }
        try? await Task.sleep(for: .milliseconds(250))
        let animatedPanel = try #require(animCompactBox.window as? NSPanel)
        #expect(!animatedPanel.hasShadow)
        #expect(animatedPanel.frame.size == CGSize(width: 26, height: 26))

        animatedToast.dismissAll()
        try? await Task.sleep(for: .milliseconds(250))
        #expect(!animatedPanel.isVisible)

        let animBannerBox = PanelSpyBox()
        _ = animatedToast.show(options: ToastOptions(hasShadow: true)) {
            SpyContentView(box: animBannerBox, label: "Animated Banner")
        }
        try? await Task.sleep(for: .milliseconds(250))
        #expect(animBannerBox.window === animatedPanel)
        #expect(animatedPanel.hasShadow)
        #expect(animatedPanel.alphaValue == 1)

        animatedToast.dismissAll()
        try? await Task.sleep(for: .milliseconds(220))
    }

    @Test("FakeToastClock handles cancellation both before and after waiter registration")
    func fakeClockCancellationBeforeAndAfterRegistration() async {
        let clock = FakeToastClock()

        // Case 1: Task is already cancelled before calling sleep.
        let preCancelledTask = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do {
                try await clock.sleep(until: clock.now.advanced(by: .seconds(10)))
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }
        #expect(await preCancelledTask.value)
        #expect(clock.activeWaiterCount == 0)

        // Case 2: Task is cancelled after registering a waiter.
        let activeTask = Task {
            do {
                try await clock.sleep(until: clock.now.advanced(by: .seconds(10)))
                return false
            } catch is CancellationError {
                return true
            } catch {
                return false
            }
        }
        await clock.waitUntilScheduledCount(2)
        #expect(clock.activeWaiterCount == 1)
        activeTask.cancel()
        #expect(await activeTask.value)
        #expect(clock.activeWaiterCount == 0)
    }
}

// MARK: - Test Doubles

private final class FakeToastClock: ToastClock {
    private enum WaiterSlot {
        case cancelledBeforeRegister
        case waiting(deadline: ContinuousClock.Instant, continuation: CheckedContinuation<(), any Error>)
    }

    private struct State: Sendable {
        var now: ContinuousClock.Instant = .now
        var lastDeadline: ContinuousClock.Instant?
        var scheduledCount = 0
        var slots: [UUID: WaiterSlot] = [:]
        var scheduledWaiters: [(target: Int, continuation: CheckedContinuation<(), Never>)] = []
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())

    var now: ContinuousClock.Instant {
        lock.withLock { $0.now }
    }

    var lastDeadline: ContinuousClock.Instant? {
        lock.withLock { $0.lastDeadline }
    }

    var activeWaiterCount: Int {
        lock.withLock { state in
            state.slots.values.reduce(into: 0) { count, slot in
                if case .waiting = slot {
                    count += 1
                }
            }
        }
    }

    func waitUntilScheduledCount(_ target: Int) async {
        await withCheckedContinuation { continuation in
            let alreadyReached = lock.withLock { state -> Bool in
                if state.scheduledCount >= target {
                    return true
                }
                state.scheduledWaiters.append((target, continuation))
                return false
            }
            if alreadyReached {
                continuation.resume()
            }
        }
    }

    func sleep(until deadline: ContinuousClock.Instant) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                enum Action {
                    case cancelImmediately
                    case resumeImmediately
                    case suspended
                }
                let (action, readyWaiters) = lock.withLock { state -> (Action, [CheckedContinuation<(), Never>]) in
                    state.lastDeadline = deadline
                    state.scheduledCount += 1
                    var ready: [CheckedContinuation<(), Never>] = []
                    state.scheduledWaiters.removeAll { entry in
                        if state.scheduledCount >= entry.target {
                            ready.append(entry.continuation)
                            return true
                        }
                        return false
                    }
                    if case .cancelledBeforeRegister = state.slots.removeValue(forKey: id) {
                        return (.cancelImmediately, ready)
                    }
                    if Task.isCancelled {
                        return (.cancelImmediately, ready)
                    }
                    if deadline <= state.now {
                        return (.resumeImmediately, ready)
                    }
                    state.slots[id] = .waiting(deadline: deadline, continuation: continuation)
                    return (.suspended, ready)
                }
                for readyWaiter in readyWaiters {
                    readyWaiter.resume()
                }
                switch action {
                case .cancelImmediately:
                    continuation.resume(throwing: CancellationError())
                case .resumeImmediately:
                    continuation.resume()
                case .suspended:
                    break
                }
            }
        } onCancel: {
            let cancelled = lock.withLock { state -> CheckedContinuation<(), any Error>? in
                switch state.slots.removeValue(forKey: id) {
                case let .waiting(_, continuation):
                    return continuation
                case .cancelledBeforeRegister:
                    return nil
                case nil:
                    state.slots[id] = .cancelledBeforeRegister
                    return nil
                }
            }
            cancelled?.resume(throwing: CancellationError())
        }
    }

    @MainActor
    func advance(by duration: Duration) async {
        let due = lock.withLock { state -> [CheckedContinuation<(), any Error>] in
            state.now = state.now.advanced(by: duration)
            var ready: [CheckedContinuation<(), any Error>] = []
            var dueIDs: [UUID] = []
            for (id, slot) in state.slots {
                if case let .waiting(deadline, continuation) = slot, deadline <= state.now {
                    ready.append(continuation)
                    dueIDs.append(id)
                }
            }
            for id in dueIDs {
                state.slots.removeValue(forKey: id)
            }
            return ready
        }
        for continuation in due {
            continuation.resume()
        }
        await Task.yield()
    }
}

@MainActor
private final class MockScreenResolver: ToastScreenResolving {
    var nextResolvedScreen: ResolvedScreen?
    var nextReResolvedScreen: ResolvedScreen?

    init() {
        let descriptor = ScreenDescriptor(
            id: 1,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875),
            localizedName: "Mock"
        )
        let screen = ResolvedScreen(
            screenID: 1,
            visibleFrame: descriptor.visibleFrame,
            screenPosition: .top,
            anchorPoint: nil,
            explicitDescriptor: nil,
            resolvedDescriptor: descriptor
        )
        self.nextResolvedScreen = screen
        self.nextReResolvedScreen = screen
    }

    func resolve(for placement: ToastPlacement) -> ResolvedScreen? {
        guard let base = nextResolvedScreen else { return nil }
        switch ScreenResolver.target(from: placement) {
        case let .screen(position, _):
            return ResolvedScreen(
                screenID: base.screenID,
                visibleFrame: base.visibleFrame,
                screenPosition: position,
                anchorPoint: nil,
                explicitDescriptor: base.explicitDescriptor,
                resolvedDescriptor: base.resolvedDescriptor
            )
        case let .near(point, _):
            guard point.x.isFinite, point.y.isFinite else { return nil }
            return ResolvedScreen(
                screenID: base.screenID,
                visibleFrame: base.visibleFrame,
                screenPosition: nil,
                anchorPoint: point,
                explicitDescriptor: base.explicitDescriptor,
                resolvedDescriptor: base.resolvedDescriptor
            )
        case .cursor:
            return ResolvedScreen(
                screenID: base.screenID,
                visibleFrame: base.visibleFrame,
                screenPosition: nil,
                anchorPoint: CGPoint(x: 500, y: 500),
                explicitDescriptor: base.explicitDescriptor,
                resolvedDescriptor: base.resolvedDescriptor
            )
        }
    }

    func reResolve(previous: ResolvedScreen, placement: ToastPlacement) -> ResolvedScreen? {
        nextReResolvedScreen
    }
}

@MainActor
private final class PanelSpyBox {
    weak var window: NSWindow?
    var buildCount = 0
}

private struct SpyContentView: View {
    let box: PanelSpyBox
    let label: String

    init(box: PanelSpyBox, label: String) {
        box.buildCount += 1
        self.box = box
        self.label = label
    }

    var body: some View {
        HStack(spacing: 4) {
            Text(label)
            PanelSpyView(box: box)
                .frame(width: 1, height: 1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct PanelSpyView: NSViewRepresentable {
    let box: PanelSpyBox

    func makeNSView(context: Context) -> SpyNSView {
        SpyNSView(box: box)
    }

    func updateNSView(_ nsView: SpyNSView, context: Context) {
        if let window = nsView.window {
            box.window = window
        }
    }

    final class SpyNSView: NSView {
        let box: PanelSpyBox

        init(box: PanelSpyBox) {
            self.box = box
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window {
                box.window = window
            }
        }
    }
}

@MainActor
private final class RecordingPanelPresenter: ToastPresenting {
    var activeToken: UUID?
    var isVisible = false
    var presentCount = 0
    var windowLevelUpdateCount = 0
    var hasShadowUpdateCount = 0
    var repositionCount = 0
    var invalidateCount = 0
    var lastFrame: CGRect?
    var lastMaxWidth: CGFloat?
    var lastWindowLevel: NSWindow.Level?
    var lastHasShadow: Bool?
    var onMeasure: (() -> Void)?
    private var invalidateContinuations: [CheckedContinuation<(), Never>] = []

    func waitUntilInvalidated() async {
        if invalidateCount > 0 {
            return
        }
        await withCheckedContinuation { continuation in
            invalidateContinuations.append(continuation)
        }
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
        if let onMeasure {
            self.onMeasure = nil
            onMeasure()
        }
        guard shouldCommit() else {
            return false
        }
        presentCount += 1
        activeToken = token
        isVisible = true
        lastMaxWidth = maxWidth
        lastWindowLevel = windowLevel
        lastHasShadow = hasShadow
        lastFrame = layoutProvider(CGSize(width: 200, height: 44), screen.visibleFrame)
        return true
    }

    func updateWindowLevel(_ level: NSWindow.Level, token: UUID) {
        guard token == activeToken, isVisible, lastWindowLevel != level else {
            return
        }
        windowLevelUpdateCount += 1
        lastWindowLevel = level
    }

    func updateHasShadow(_ hasShadow: Bool, token: UUID) {
        guard token == activeToken, isVisible, lastHasShadow != hasShadow else {
            return
        }
        hasShadowUpdateCount += 1
        lastHasShadow = hasShadow
    }

    func reposition(
        token: UUID,
        screen: ResolvedScreen,
        maxWidth: CGFloat?,
        layoutProvider: (CGSize, CGRect) -> CGRect
    ) -> Bool {
        guard token == activeToken, isVisible else { return false }
        repositionCount += 1
        lastMaxWidth = maxWidth
        lastFrame = layoutProvider(CGSize(width: 200, height: 44), screen.visibleFrame)
        return true
    }

    func dismiss(token: UUID?) {
        if let token, token != activeToken {
            return
        }
        activeToken = nil
        isVisible = false
    }

    func invalidate() {
        invalidateCount += 1
        activeToken = nil
        isVisible = false
        let continuations = invalidateContinuations
        invalidateContinuations.removeAll()
        for continuation in continuations {
            continuation.resume()
        }
    }
}
