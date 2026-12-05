import XCTest
@testable import MirrorCore

final class StreamTests: XCTestCase {
    func testMPEGCRCTestVector() {
        let bytes = Array("123456789".utf8)
        XCTAssertEqual(MPEGCRC.mpeg2(bytes), 0x0376_E6E7)
    }

    func testAnnexBConversion() {
        var avcc = Data([0x00, 0x00, 0x00, 0x04, 0x65, 0x88, 0x84, 0x00])
        avcc.append(contentsOf: [0x00, 0x00, 0x00, 0x02, 0x41, 0x9A])
        let annex = AnnexB.fromAVCC(avcc)
        XCTAssertEqual(annex, Data([0, 0, 0, 1, 0x65, 0x88, 0x84, 0x00, 0, 0, 0, 1, 0x41, 0x9A]))
        XCTAssertNil(AnnexB.fromAVCC(Data([0, 0, 0, 5, 1, 2])))
    }

    func testTransportPacketsAreAligned() {
        let unit = AccessUnit(
            annexB: Data([0, 0, 0, 1, 0x09, 0xF0, 0x65, 0x88]),
            isKey: true,
            ptsSeconds: 0.5,
            capturedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        var muxer = MPEGTSMuxer()
        let data = muxer.mux([unit])
        XCTAssertEqual(data.count % MPEGTSMuxer.packetSize, 0)
        XCTAssertGreaterThan(data.count, MPEGTSMuxer.packetSize * 2)
        for offset in stride(from: 0, to: data.count, by: MPEGTSMuxer.packetSize) {
            XCTAssertEqual(data[data.startIndex + offset], 0x47)
        }
        XCTAssertEqual(data[data.startIndex + 1], 0x40)
        XCTAssertEqual(data[data.startIndex + 2], 0x00)
        let second = MPEGTSMuxer.packetSize
        XCTAssertEqual(data[data.startIndex + second + 1], 0x50)
        XCTAssertEqual(data[data.startIndex + second + 2], 0x00)
        let third = MPEGTSMuxer.packetSize * 2
        XCTAssertEqual(data[data.startIndex + third + 1], 0x41)
        XCTAssertEqual(data[data.startIndex + third + 2], 0x00)
        XCTAssertTrue(data.contains(0x09))
    }

    func testSegmenterClosesOnTheNextKeyframe() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let segmenter = LiveSegmenter(minimumDuration: 0.45)
        XCTAssertNil(segmenter.push(unit(key: true, pts: 0, at: start)))
        XCTAssertNil(segmenter.push(unit(key: false, pts: 0.2, at: start.addingTimeInterval(0.2))))
        let packed = segmenter.push(unit(key: true, pts: 0.5, at: start.addingTimeInterval(0.5)))
        XCTAssertEqual(packed?.filename, "seg-00001.ts")
        XCTAssertEqual(packed?.duration ?? 0, 0.5, accuracy: 0.001)
        XCTAssertGreaterThan(packed?.data.count ?? 0, 0)
        XCTAssertEqual((packed?.data.count ?? 0) % 188, 0)
        let tail = segmenter.flush()
        XCTAssertEqual(tail?.sequence, 2)
    }

    func testPlaylistCarriesProgramDateAndNotTheToken() {
        let date = Date(timeIntervalSince1970: 1_700_000_000.25)
        let record = HLSSegmentRecord(sequence: 4, filename: "seg-00004.ts", duration: 0.5, programDate: date)
        let playlist = HLSPlaylist(targetDuration: 1, partTarget: 0.5, segments: [record]).render()
        XCTAssertTrue(playlist.contains("#EXT-X-PROGRAM-DATE-TIME:\(ProgramDateTime.format(date))"))
        XCTAssertTrue(playlist.contains("#EXT-X-PART:DURATION=0.500,INDEPENDENT=YES,URI=\"seg-00004.ts\""))
        XCTAssertTrue(playlist.contains("#EXT-X-VERSION:9"))
        XCTAssertFalse(playlist.contains("#EXT-X-ENDLIST"))
        XCTAssertFalse(playlist.contains("secret-token"))
        XCTAssertEqual(ProgramDateTime.parse(ProgramDateTime.format(date))?.timeIntervalSince1970 ?? 0, date.timeIntervalSince1970, accuracy: 0.001)
    }

    func testRouterRequiresTheSessionToken() {
        XCTAssertEqual(HLSRouter.route(path: "/s/tok/index.m3u8", token: "tok"), .playlist)
        XCTAssertEqual(HLSRouter.route(path: "/s/tok/seg-00001.ts?ignored=1", token: "tok"), .segment("seg-00001.ts"))
        XCTAssertEqual(HLSRouter.route(path: "/s/nope/index.m3u8", token: "tok"), .notFound)
        XCTAssertEqual(HLSRouter.route(path: "/s/tok/../../index.m3u8", token: "tok"), .notFound)
        XCTAssertEqual(HLSRouter.route(path: "/s/tok/seg-1.ts", token: "tok"), .notFound)
        XCTAssertEqual(HLSRouter.route(path: "/other", token: "tok"), .notFound)
        XCTAssertFalse(TokenEquality.matches("abc", "abcd"))
        XCTAssertTrue(TokenEquality.matches("same-token", "same-token"))
    }

    func testHTTPParseAndRange() throws {
        let raw = Data("GET /s/tok/index.m3u8 HTTP/1.1\r\nHost: 127.0.0.1\r\nRange: bytes=0-10\r\n\r\n".utf8)
        let request = try XCTUnwrap(HTTPRequest.parse(raw))
        XCTAssertEqual(request.method, "GET")
        XCTAssertEqual(request.path, "/s/tok/index.m3u8")
        XCTAssertEqual(request.byteRange, ByteRange(start: 0, endInclusive: 10))
        let body = Data("abcdefghijklmnop".utf8)
        XCTAssertEqual(request.byteRange?.slice(body), Data("abcdefghijk".utf8))
        let response = HTTPResponse.notFound().serialize()
        let text = String(decoding: response, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("HTTP/1.1 404 Not Found\r\n"))
        XCTAssertFalse(text.contains("tok"))
    }

    func testLibraryWindowAndLatency() {
        let library = HLSMediaLibrary(token: "secret-token", window: 2)
        let firstDate = Date(timeIntervalSince1970: 100)
        library.append(PackedSegment(sequence: 1, filename: "seg-00001.ts", data: Data([1]), duration: 0.5, programDate: firstDate))
        library.append(PackedSegment(sequence: 2, filename: "seg-00002.ts", data: Data([2]), duration: 0.5, programDate: firstDate))
        library.append(PackedSegment(sequence: 3, filename: "seg-00003.ts", data: Data([3]), duration: 0.5, programDate: firstDate))
        XCTAssertEqual(library.count, 2)
        XCTAssertNil(library.segment("seg-00001.ts"))
        XCTAssertEqual(library.segment("seg-00003.ts"), Data([3]))
        XCTAssertTrue(library.playlist().contains("#EXT-X-MEDIA-SEQUENCE:2"))
        XCTAssertFalse(library.playlist().contains("secret-token"))
        let sent = Date(timeIntervalSince1970: 10)
        let observed = Date(timeIntervalSince1970: 10.25)
        XCTAssertEqual(LatencyMath.milliseconds(sent: sent, observed: observed), 250, accuracy: 0.001)
    }

    func testTokenAlphabetAndPatternSize() {
        let token = SessionToken.make(count: 24) { count in Data(repeating: 0x3C, count: count) }
        XCTAssertFalse(token.contains("+"))
        XCTAssertFalse(token.contains("/"))
        XCTAssertFalse(token.contains("="))
        XCTAssertEqual(TestPattern.bgra(width: 4, height: 2, frameIndex: 0).count, 32)
    }

    private func unit(key: Bool, pts: Double, at date: Date) -> AccessUnit {
        AccessUnit(annexB: Data([0, 0, 0, 1, 0x09, 0xF0]), isKey: key, ptsSeconds: pts, capturedAt: date)
    }
}
