import Foundation

public struct PlanePoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct PlaneSize: Equatable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var isUsable: Bool { width > 1 && height > 1 }
}

public enum PictureMap {
    /// Aspect-fit rectangle of a framebuffer inside a view. Origin is top-left.
    public static func fittedRect(content: PlaneSize, view: PlaneSize) -> (origin: PlanePoint, size: PlaneSize)? {
        guard content.isUsable, view.isUsable else { return nil }
        let scale = min(view.width / content.width, view.height / content.height)
        let width = content.width * scale
        let height = content.height * scale
        return (
            PlanePoint(x: (view.width - width) / 2, y: (view.height - height) / 2),
            PlaneSize(width: width, height: height)
        )
    }

    /// Maps a view point into framebuffer pixels. Nil when the point is in the letterbox.
    public static func framebufferPoint(viewPoint: PlanePoint, viewSize: PlaneSize, framebuffer: PlaneSize) -> PlanePoint? {
        guard let fitted = fittedRect(content: framebuffer, view: viewSize) else { return nil }
        let localX = viewPoint.x - fitted.origin.x
        let localY = viewPoint.y - fitted.origin.y
        guard localX >= 0, localY >= 0, localX <= fitted.size.width, localY <= fitted.size.height else {
            return nil
        }
        let x = localX / fitted.size.width * framebuffer.width
        let y = localY / fitted.size.height * framebuffer.height
        return PlanePoint(
            x: min(max(0, x), framebuffer.width - 1),
            y: min(max(0, y), framebuffer.height - 1)
        )
    }
}

public enum TrackpadPointer {
    public static func moved(
        _ cursor: PlanePoint,
        delta: PlanePoint,
        bounds: PlaneSize,
        sensitivity: Double
    ) -> PlanePoint {
        let scale = max(0.1, sensitivity)
        let x = cursor.x + delta.x * scale
        let y = cursor.y + delta.y * scale
        guard bounds.isUsable else { return PlanePoint(x: x, y: y) }
        return PlanePoint(
            x: min(max(0, x), bounds.width - 1),
            y: min(max(0, y), bounds.height - 1)
        )
    }
}

public struct EdgeZone: Equatable, Sendable {
    public var homeBandHeight: Double
    public var switcherBandHeight: Double
    public var horizontalSlop: Double

    public init(homeBandHeight: Double = 34, switcherBandHeight: Double = 80, horizontalSlop: Double = 12) {
        self.homeBandHeight = homeBandHeight
        self.switcherBandHeight = switcherBandHeight
        self.horizontalSlop = horizontalSlop
    }
}

public enum EdgeDecision: Equatable, Sendable {
    case forward
    case pause(String)
}

public enum EdgeGuard {
    /// Decides whether a touch should be forwarded. Home-indicator and app-switcher gestures stay on the phone.
    public static func decide(
        began: PlanePoint,
        translation: PlanePoint,
        viewSize: PlaneSize,
        zone: EdgeZone = EdgeZone()
    ) -> EdgeDecision {
        guard viewSize.isUsable else { return .forward }
        let fromBottom = viewSize.height - began.y
        if fromBottom <= zone.homeBandHeight {
            return .pause("home-indicator")
        }
        let horizontal = abs(translation.x) > abs(translation.y) && abs(translation.x) >= zone.horizontalSlop
        if fromBottom <= zone.switcherBandHeight, horizontal {
            return .pause("app-switcher")
        }
        return .forward
    }
}

public struct InputGate: Equatable, Sendable {
    public var userPaused: Bool
    public var sceneIsActive: Bool
    public var edgePaused: Bool

    public init(userPaused: Bool = false, sceneIsActive: Bool = true, edgePaused: Bool = false) {
        self.userPaused = userPaused
        self.sceneIsActive = sceneIsActive
        self.edgePaused = edgePaused
    }

    public var isForwarding: Bool {
        !userPaused && sceneIsActive && !edgePaused
    }
}
