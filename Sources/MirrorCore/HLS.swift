import Foundation

public struct HLSSegmentRecord: Equatable, Sendable {
    public var sequence: Int
    public var filename: String
    public var duration: Double
    public var programDate: Date

    public init(sequence: Int, filename: String, duration: Double, programDate: Date) {
        self.sequence = sequence
        self.filename = filename
        self.duration = duration
        self.programDate = programDate
    }

    public init(_ segment: PackedSegment) {
        self.init(
            sequence: segment.sequence,
            filename: segment.filename,
            duration: segment.duration,
            programDate: segment.programDate
        )
    }
}

public struct HLSPlaylist: Equatable, Sendable {
    public var targetDuration: Int
    public var partTarget: Double
    public var segments: [HLSSegmentRecord]

    public init(targetDuration: Int, partTarget: Double, segments: [HLSSegmentRecord]) {
        self.targetDuration = targetDuration
        self.partTarget = partTarget
        self.segments = segments
    }

    public func render() -> String {
        var lines = [
            "#EXTM3U",
            "#EXT-X-VERSION:9",
            "#EXT-X-TARGETDURATION:\(max(1, targetDuration))",
            "#EXT-X-SERVER-CONTROL:CAN-BLOCK-RELOAD=YES,PART-HOLD-BACK=\(format(max(partTarget, 0.5) * 3))",
            "#EXT-X-PART-INF:PART-TARGET=\(format(max(partTarget, 0.1)))",
            "#EXT-X-MEDIA-SEQUENCE:\(segments.first?.sequence ?? 0)",
            "#EXT-X-INDEPENDENT-SEGMENTS"
        ]
        for segment in segments {
            lines.append("#EXT-X-PROGRAM-DATE-TIME:\(ProgramDateTime.format(segment.programDate))")
            lines.append("#EXT-X-PART:DURATION=\(format(segment.duration)),INDEPENDENT=YES,URI=\"\(segment.filename)\"")
            lines.append("#EXTINF:\(format(segment.duration)),")
            lines.append(segment.filename)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func format(_ value: Double) -> String {
        String(format: "%.3f", value)
    }
}

public final class HLSMediaLibrary {
    public let token: String
    private let lock = NSLock()
    private var segments: [PackedSegment] = []
    private let window: Int

    public init(token: String, window: Int = 6) {
        self.token = token
        self.window = max(1, window)
    }

    public func append(_ segment: PackedSegment) {
        lock.lock()
        segments.append(segment)
        if segments.count > window {
            segments.removeFirst(segments.count - window)
        }
        lock.unlock()
    }

    public func playlist() -> String {
        lock.lock()
        let snapshot = segments
        lock.unlock()
        let maxDuration = snapshot.map(\.duration).max() ?? 1
        let part = snapshot.map(\.duration).min() ?? 0.5
        return HLSPlaylist(
            targetDuration: max(1, Int(maxDuration.rounded(.up))),
            partTarget: part,
            segments: snapshot.map(HLSSegmentRecord.init)
        ).render()
    }

    public func segment(_ name: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return segments.last { $0.filename == name }?.data
    }

    public var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return segments.count
    }
}

public enum HLSRoute: Equatable, Sendable {
    case playlist
    case segment(String)
    case notFound
}

public enum HLSRouter {
    public static func route(path: String, token: String) -> HLSRoute {
        var bare = path
        if let query = bare.firstIndex(of: "?") {
            bare = String(bare[..<query])
        }
        if let hash = bare.firstIndex(of: "#") {
            bare = String(bare[..<hash])
        }
        if bare.contains("%") { return .notFound }
        let parts = bare.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if parts.contains(".") || parts.contains("..") { return .notFound }
        guard parts.count == 3, parts[0] == "s" else { return .notFound }
        guard TokenEquality.matches(parts[1], token) else { return .notFound }
        if parts[2] == "index.m3u8" { return .playlist }
        guard isSafeSegmentName(parts[2]) else { return .notFound }
        return .segment(parts[2])
    }

    public static func isSafeSegmentName(_ name: String) -> Bool {
        // seg-00001.ts
        guard name.count == 12, name.hasPrefix("seg-"), name.hasSuffix(".ts") else { return false }
        let middle = name.dropFirst(4).dropLast(3)
        return middle.count == 5 && middle.allSatisfy(\.isNumber)
    }
}
