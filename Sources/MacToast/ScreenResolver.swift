//
//  ScreenResolver.swift
//  MacToast
//

import AppKit

/// Resolves the target `NSScreen` and optional anchor point for a `ToastPlacement`.
@MainActor
enum ScreenResolver {
    struct Resolution {
        let screen: NSScreen
        let screenID: UInt32?
        let anchorPoint: CGPoint?
    }

    static func screenIdentifier(for screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func isSameScreen(_ lhs: NSScreen, _ rhs: NSScreen) -> Bool {
        if let lhsID = screenIdentifier(for: lhs), let rhsID = screenIdentifier(for: rhs) {
            return lhsID == rhsID
        }
        return lhs.frame == rhs.frame && lhs.localizedName == rhs.localizedName
    }

    static func currentMouseScreen() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(mouseLocation) }
    }

    static func resolve(for placement: ToastPlacement) -> Resolution? {
        switch placement {
        case let .top(preferredScreen):
            guard let screen = matchAvailableScreen(preferredScreen)
                ?? currentMouseScreen()
                ?? NSScreen.main
                ?? NSScreen.screens.first else {
                return nil
            }
            return Resolution(
                screen: screen,
                screenID: screenIdentifier(for: screen),
                anchorPoint: nil
            )

        case let .near(point, preferredScreen):
            guard let screen = matchAvailableScreen(preferredScreen)
                ?? NSScreen.screens.first(where: { $0.frame.contains(point) })
                ?? currentMouseScreen()
                ?? NSScreen.main
                ?? NSScreen.screens.first else {
                return nil
            }
            return Resolution(
                screen: screen,
                screenID: screenIdentifier(for: screen),
                anchorPoint: point
            )

        case let .cursor(preferredScreen):
            let mousePoint = NSEvent.mouseLocation
            guard let screen = matchAvailableScreen(preferredScreen)
                ?? NSScreen.screens.first(where: { $0.frame.contains(mousePoint) })
                ?? NSScreen.main
                ?? NSScreen.screens.first else {
                return nil
            }
            return Resolution(
                screen: screen,
                screenID: screenIdentifier(for: screen),
                anchorPoint: mousePoint
            )
        }
    }

    private static func matchAvailableScreen(_ preferred: NSScreen?) -> NSScreen? {
        guard let preferred else { return nil }
        return NSScreen.screens.first { isSameScreen($0, preferred) }
    }
}
