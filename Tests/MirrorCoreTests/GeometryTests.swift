import XCTest
@testable import MirrorCore

final class GeometryTests: XCTestCase {
    func testLetterboxMapsIntoFramebuffer() {
        let view = PlaneSize(width: 200, height: 100)
        let frame = PlaneSize(width: 100, height: 100)
        let origin = PictureMap.framebufferPoint(
            viewPoint: PlanePoint(x: 50, y: 0),
            viewSize: view,
            framebuffer: frame
        )
        XCTAssertEqual(origin, PlanePoint(x: 0, y: 0))
        XCTAssertNil(PictureMap.framebufferPoint(
            viewPoint: PlanePoint(x: 10, y: 10),
            viewSize: view,
            framebuffer: frame
        ))
        let middle = PictureMap.framebufferPoint(
            viewPoint: PlanePoint(x: 150, y: 50),
            viewSize: view,
            framebuffer: frame
        )
        XCTAssertEqual(middle?.x ?? -1, 99, accuracy: 0.001)
        XCTAssertEqual(middle?.y ?? -1, 50, accuracy: 0.001)
    }

    func testTrackpadClamps() {
        let moved = TrackpadPointer.moved(
            PlanePoint(x: 10, y: 10),
            delta: PlanePoint(x: 5, y: -2),
            bounds: PlaneSize(width: 100, height: 50),
            sensitivity: 2
        )
        XCTAssertEqual(moved, PlanePoint(x: 20, y: 6))
        let clamped = TrackpadPointer.moved(
            PlanePoint(x: 98, y: 1),
            delta: PlanePoint(x: 20, y: -10),
            bounds: PlaneSize(width: 100, height: 50),
            sensitivity: 2
        )
        XCTAssertEqual(clamped, PlanePoint(x: 99, y: 0))
    }

    func testEdgeGuardPausesSystemGestures() {
        let view = PlaneSize(width: 390, height: 800)
        XCTAssertEqual(
            EdgeGuard.decide(began: PlanePoint(x: 10, y: 790), translation: .init(x: 0, y: 0), viewSize: view),
            .pause("home-indicator")
        )
        XCTAssertEqual(
            EdgeGuard.decide(began: PlanePoint(x: 10, y: 750), translation: .init(x: 40, y: 2), viewSize: view),
            .pause("app-switcher")
        )
        XCTAssertEqual(
            EdgeGuard.decide(began: PlanePoint(x: 10, y: 750), translation: .init(x: 2, y: 40), viewSize: view),
            .forward
        )
        XCTAssertEqual(
            EdgeGuard.decide(began: PlanePoint(x: 10, y: 400), translation: .init(x: 80, y: 0), viewSize: view),
            .forward
        )
    }

    func testInputGate() {
        XCTAssertTrue(InputGate().isForwarding)
        XCTAssertFalse(InputGate(userPaused: true).isForwarding)
        XCTAssertFalse(InputGate(sceneIsActive: false).isForwarding)
        XCTAssertFalse(InputGate(edgePaused: true).isForwarding)
    }

    func testStreamScaleIsEven() {
        let fitted = StreamScale.fit(width: 3000, height: 2000, maxEdge: 1280)
        XCTAssertEqual(fitted.width, 1280)
        XCTAssertEqual(fitted.height, 852)
        XCTAssertEqual(fitted.width % 2, 0)
        XCTAssertEqual(fitted.height % 2, 0)
        XCTAssertEqual(StreamScale.fit(width: 640, height: 480, maxEdge: 1280).width, 640)
    }
}
