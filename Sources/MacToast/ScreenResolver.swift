//
//  ScreenResolver.swift
//  MacToast
//

import AppKit

/// Pure value-type snapshot of an `NSScreen` for deterministic resolution and unit testing.
struct ScreenDescriptor: Equatable, Sendable {
    let id: UInt32?
    let frame: CGRect
    let visibleFrame: CGRect
    let localizedName: String

    init(
        id: UInt32?,
        frame: CGRect,
        visibleFrame: CGRect? = nil,
        localizedName: String = ""
    ) {
        self.id = id
        self.frame = frame
        self.visibleFrame = visibleFrame ?? frame
        self.localizedName = localizedName
    }

    @MainActor
    init(screen: NSScreen) {
        self.id = ScreenResolver.screenIdentifier(for: screen)
        self.frame = screen.frame
        self.visibleFrame = screen.visibleFrame
        self.localizedName = screen.localizedName
    }

    func matches(_ other: ScreenDescriptor) -> Bool {
        if let id, let otherID = other.id {
            return id == otherID
        }
        return frame == other.frame && localizedName == other.localizedName
    }
}

/// Resolved target screen geometry and anchor metadata.
struct ResolvedScreen: Equatable, Sendable {
    let screenID: UInt32?
    let visibleFrame: CGRect
    let screenPosition: ToastScreenPosition?
    let anchorPoint: CGPoint?
    let explicitDescriptor: ScreenDescriptor?
    let resolvedDescriptor: ScreenDescriptor

    var isAnchored: Bool {
        anchorPoint != nil
    }
}

/// Resolves the target screen and optional anchor point for a `ToastPlacement`.
@MainActor
enum ScreenResolver {
    enum PlacementTarget: Equatable {
        case screen(position: ToastScreenPosition, preferred: ScreenDescriptor?)
        case near(point: CGPoint, preferred: ScreenDescriptor?)
        case cursor(preferred: ScreenDescriptor?)
    }

    static func screenIdentifier(for screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func isSameScreen(_ lhs: NSScreen, _ rhs: NSScreen) -> Bool {
        ScreenDescriptor(screen: lhs).matches(ScreenDescriptor(screen: rhs))
    }

    static func resolve(for placement: ToastPlacement) -> ResolvedScreen? {
        let screens = NSScreen.screens.map(ScreenDescriptor.init(screen:))
        let mainScreen = NSScreen.main.map(ScreenDescriptor.init(screen:))
        return resolve(
            target: target(from: placement),
            screens: screens,
            mainScreen: mainScreen,
            mouseLocation: NSEvent.mouseLocation
        )
    }

    /// Re-resolves screen geometry after display configuration changes while preserving placement intent.
    static func reResolve(
        previous: ResolvedScreen,
        placement: ToastPlacement
    ) -> ResolvedScreen? {
        let screens = NSScreen.screens.map(ScreenDescriptor.init(screen:))
        let mainScreen = NSScreen.main.map(ScreenDescriptor.init(screen:))
        return reResolve(
            previous: previous,
            target: target(from: placement),
            screens: screens,
            mainScreen: mainScreen
        )
    }

    static func resolve(
        target: PlacementTarget,
        screens: [ScreenDescriptor],
        mainScreen: ScreenDescriptor?,
        mouseLocation: CGPoint
    ) -> ResolvedScreen? {
        guard !screens.isEmpty else {
            return nil
        }

        switch target {
        case let .screen(position, preferred):
            guard let resolved = matchAvailableScreen(preferred, in: screens)
                ?? screenContainingOrNearest(point: mouseLocation, in: screens)
                ?? matchAvailableScreen(mainScreen, in: screens)
                ?? screens.first,
                ToastLayoutCalculator.isValidVisibleFrame(resolved.visibleFrame) else {
                return nil
            }
            return ResolvedScreen(
                screenID: resolved.id,
                visibleFrame: resolved.visibleFrame,
                screenPosition: position,
                anchorPoint: nil,
                explicitDescriptor: preferred,
                resolvedDescriptor: resolved
            )

        case let .near(point, preferred):
            guard point.x.isFinite, point.y.isFinite else {
                return nil
            }
            guard let resolved = matchAvailableScreen(preferred, in: screens)
                ?? screenContainingOrNearest(point: point, in: screens)
                ?? matchAvailableScreen(mainScreen, in: screens)
                ?? screens.first,
                ToastLayoutCalculator.isValidVisibleFrame(resolved.visibleFrame) else {
                return nil
            }
            return ResolvedScreen(
                screenID: resolved.id,
                visibleFrame: resolved.visibleFrame,
                screenPosition: nil,
                anchorPoint: point,
                explicitDescriptor: preferred,
                resolvedDescriptor: resolved
            )

        case let .cursor(preferred):
            let validMouse = mouseLocation.x.isFinite && mouseLocation.y.isFinite
            guard let resolved = matchAvailableScreen(preferred, in: screens)
                ?? (validMouse ? screenContainingOrNearest(point: mouseLocation, in: screens) : nil)
                ?? matchAvailableScreen(mainScreen, in: screens)
                ?? screens.first,
                ToastLayoutCalculator.isValidVisibleFrame(resolved.visibleFrame) else {
                return nil
            }
            let anchor = validMouse
                ? mouseLocation
                : CGPoint(x: resolved.visibleFrame.midX, y: resolved.visibleFrame.midY)
            return ResolvedScreen(
                screenID: resolved.id,
                visibleFrame: resolved.visibleFrame,
                screenPosition: nil,
                anchorPoint: anchor,
                explicitDescriptor: preferred,
                resolvedDescriptor: resolved
            )
        }
    }

    static func reResolve(
        previous: ResolvedScreen,
        target: PlacementTarget,
        screens: [ScreenDescriptor],
        mainScreen: ScreenDescriptor?
    ) -> ResolvedScreen? {
        guard !screens.isEmpty else {
            return nil
        }

        // If caller targeted a specific screen and it disappeared, dismiss instead of jumping screens.
        if let explicit = previous.explicitDescriptor {
            guard let updated = matchAvailableScreen(explicit, in: screens),
                  ToastLayoutCalculator.isValidVisibleFrame(updated.visibleFrame) else {
                return nil
            }
            return ResolvedScreen(
                screenID: updated.id,
                visibleFrame: updated.visibleFrame,
                screenPosition: previous.screenPosition,
                anchorPoint: previous.anchorPoint,
                explicitDescriptor: explicit,
                resolvedDescriptor: updated
            )
        }

        switch target {
        case let .screen(position, _):
            guard let resolved = matchAvailableScreen(previous.resolvedDescriptor, in: screens)
                ?? matchAvailableScreen(mainScreen, in: screens)
                ?? screens.first,
                ToastLayoutCalculator.isValidVisibleFrame(resolved.visibleFrame) else {
                return nil
            }
            return ResolvedScreen(
                screenID: resolved.id,
                visibleFrame: resolved.visibleFrame,
                screenPosition: position,
                anchorPoint: nil,
                explicitDescriptor: nil,
                resolvedDescriptor: resolved
            )

        case .near, .cursor:
            let anchor = previous.anchorPoint
            let resolved = (anchor.flatMap { screenContainingOrNearest(point: $0, in: screens) })
                ?? matchAvailableScreen(previous.resolvedDescriptor, in: screens)
                ?? matchAvailableScreen(mainScreen, in: screens)
                ?? screens.first
            guard let resolved, ToastLayoutCalculator.isValidVisibleFrame(resolved.visibleFrame) else {
                return nil
            }
            return ResolvedScreen(
                screenID: resolved.id,
                visibleFrame: resolved.visibleFrame,
                screenPosition: nil,
                anchorPoint: anchor,
                explicitDescriptor: nil,
                resolvedDescriptor: resolved
            )
        }
    }

    static func screenContainingOrNearest(
        point: CGPoint,
        in screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        guard point.x.isFinite, point.y.isFinite, !screens.isEmpty else {
            return nil
        }

        // 1. Standard half-open hit: [minX, maxX) x [minY, maxY).
        if let exact = screens.first(where: { $0.frame.contains(point) }) {
            return exact
        }

        // 2. Closed-boundary hit for points landing on exact maxX or maxY edges.
        if let boundary = screens.first(where: {
            point.x >= $0.frame.minX && point.x <= $0.frame.maxX
                && point.y >= $0.frame.minY && point.y <= $0.frame.maxY
        }) {
            return boundary
        }

        // 3. Nearest screen by minimum squared Euclidean distance to the frame rectangle.
        var bestScreen: ScreenDescriptor?
        var bestDistanceSquared = CGFloat.greatestFiniteMagnitude
        for screen in screens {
            let dx: CGFloat
            if point.x < screen.frame.minX {
                dx = screen.frame.minX - point.x
            } else if point.x > screen.frame.maxX {
                dx = point.x - screen.frame.maxX
            } else {
                dx = 0
            }

            let dy: CGFloat
            if point.y < screen.frame.minY {
                dy = screen.frame.minY - point.y
            } else if point.y > screen.frame.maxY {
                dy = point.y - screen.frame.maxY
            } else {
                dy = 0
            }

            let distanceSquared = dx * dx + dy * dy
            if distanceSquared < bestDistanceSquared {
                bestDistanceSquared = distanceSquared
                bestScreen = screen
            }
        }
        return bestScreen
    }

    static func target(from placement: ToastPlacement) -> PlacementTarget {
        switch placement {
        case let .topLeft(screen):
            .screen(position: .topLeft, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .top(screen):
            .screen(position: .top, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .topRight(screen):
            .screen(position: .topRight, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .left(screen):
            .screen(position: .left, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .center(screen):
            .screen(position: .center, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .right(screen):
            .screen(position: .right, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .bottomLeft(screen):
            .screen(position: .bottomLeft, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .bottom(screen):
            .screen(position: .bottom, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .bottomRight(screen):
            .screen(position: .bottomRight, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .near(point, screen):
            .near(point: point, preferred: screen.map(ScreenDescriptor.init(screen:)))
        case let .cursor(screen):
            .cursor(preferred: screen.map(ScreenDescriptor.init(screen:)))
        }
    }

    private static func matchAvailableScreen(
        _ preferred: ScreenDescriptor?,
        in screens: [ScreenDescriptor]
    ) -> ScreenDescriptor? {
        guard let preferred else { return nil }
        return screens.first { $0.matches(preferred) }
    }
}
