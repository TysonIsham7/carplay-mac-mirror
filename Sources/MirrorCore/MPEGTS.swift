import Foundation

enum MPEGCRC {
    static func mpeg2(_ bytes: [UInt8]) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes {
            crc ^= UInt32(byte) << 24
            for _ in 0..<8 {
                if (crc & 0x8000_0000) != 0 {
                    crc = (crc &<< 1) ^ 0x04C1_1DB7
                } else {
                    crc &<<= 1
                }
            }
        }
        return crc
    }
}

public struct MPEGTSMuxer {
    public static let packetSize = 188
    private var continuity: [UInt16: UInt8] = [:]

    public init() {}

    public mutating func reset() {
        continuity.removeAll()
    }

    public mutating func mux(_ units: [AccessUnit]) -> Data {
        var data = Data()
        data.append(packet(pid: 0x0000, payload: Data([0x00]) + programAssociation()))
        data.append(packet(pid: 0x1000, payload: Data([0x00]) + programMap()))
        for unit in units {
            let pts = UInt64(max(0, unit.ptsSeconds) * 90_000)
            data.append(packet(pid: 0x0100, payload: pes(annexB: unit.annexB, pts: pts)))
        }
        return data
    }

    mutating func packet(pid: UInt16, payload: Data) -> Data {
        var output = Data()
        let bytes = [UInt8](payload)
        var offset = 0
        var isStart = true
        while offset < bytes.count {
            let count = continuity[pid] ?? 0
            continuity[pid] = (count + 1) & 0x0F
            let remaining = bytes.count - offset
            var header = [UInt8](repeating: 0, count: 4)
            header[0] = 0x47
            header[1] = UInt8((pid >> 8) & 0x1F) | (isStart ? 0x40 : 0)
            header[2] = UInt8(pid & 0xFF)
            var packet = Data()
            if remaining < 184 {
                let stuff = 184 - remaining
                header[3] = 0x30 | count
                packet.append(contentsOf: header)
                if stuff == 1 {
                    packet.append(0x00)
                } else {
                    packet.append(UInt8(stuff - 1))
                    packet.append(0x00)
                    if stuff > 2 {
                        packet.append(contentsOf: [UInt8](repeating: 0xFF, count: stuff - 2))
                    }
                }
                packet.append(contentsOf: bytes[offset...])
                offset = bytes.count
            } else {
                header[3] = 0x10 | count
                packet.append(contentsOf: header)
                packet.append(contentsOf: bytes[offset..<(offset + 184)])
                offset += 184
            }
            output.append(packet)
            isStart = false
        }
        return output
    }

    func programAssociation() -> Data {
        psi(tableID: 0x00, tableIDExtension: 0x0001, extra: [
            0x00, 0x01,
            0xF0, 0x00
        ])
    }

    func programMap() -> Data {
        psi(tableID: 0x02, tableIDExtension: 0x0001, extra: [
            0xE1, 0x00,
            0xF0, 0x00,
            0x1B, 0xE1, 0x00, 0xF0, 0x00
        ])
    }

    func psi(tableID: UInt8, tableIDExtension: UInt16, extra: [UInt8]) -> Data {
        var afterLength: [UInt8] = [
            UInt8((tableIDExtension >> 8) & 0xFF),
            UInt8(tableIDExtension & 0xFF),
            0xC1,
            0x00,
            0x00
        ]
        afterLength.append(contentsOf: extra)
        let sectionLength = afterLength.count + 4
        var section: [UInt8] = [
            tableID,
            0xB0 | UInt8((sectionLength >> 8) & 0x0F),
            UInt8(sectionLength & 0xFF)
        ]
        section.append(contentsOf: afterLength)
        let crc = MPEGCRC.mpeg2(section)
        section.append(UInt8((crc >> 24) & 0xFF))
        section.append(UInt8((crc >> 16) & 0xFF))
        section.append(UInt8((crc >> 8) & 0xFF))
        section.append(UInt8(crc & 0xFF))
        return Data(section)
    }

    func pes(annexB: Data, pts: UInt64) -> Data {
        var packet = Data([0x00, 0x00, 0x01, 0xE0, 0x00, 0x00, 0x80, 0x80, 0x05])
        packet.append(contentsOf: ptsBytes(pts))
        packet.append(annexB)
        return packet
    }

    func ptsBytes(_ pts: UInt64) -> [UInt8] {
        let value = pts & 0x1_FFFF_FFFF
        return [
            0x21 | UInt8((value >> 29) & 0x0E),
            UInt8((value >> 22) & 0xFF),
            0x01 | UInt8((value >> 14) & 0xFE),
            UInt8((value >> 7) & 0xFF),
            0x01 | UInt8(((value & 0x7F) << 1) & 0xFE)
        ]
    }
}

public struct AccessUnit: Equatable, Sendable {
    public var annexB: Data
    public var isKey: Bool
    public var ptsSeconds: Double
    public var capturedAt: Date

    public init(annexB: Data, isKey: Bool, ptsSeconds: Double, capturedAt: Date) {
        self.annexB = annexB
        self.isKey = isKey
        self.ptsSeconds = ptsSeconds
        self.capturedAt = capturedAt
    }
}

public struct PackedSegment: Equatable, Sendable {
    public var sequence: Int
    public var filename: String
    public var data: Data
    public var duration: Double
    public var programDate: Date

    public init(sequence: Int, filename: String, data: Data, duration: Double, programDate: Date) {
        self.sequence = sequence
        self.filename = filename
        self.data = data
        self.duration = duration
        self.programDate = programDate
    }
}

public final class LiveSegmenter {
    private var muxer = MPEGTSMuxer()
    private var open: [AccessUnit] = []
    private var sequence = 1
    private let minimumDuration: Double

    public init(minimumDuration: Double = 0.45) {
        self.minimumDuration = minimumDuration
    }

    public func push(_ unit: AccessUnit) -> PackedSegment? {
        var emitted: PackedSegment?
        if unit.isKey, let first = open.first, first.isKey {
            let span = unit.ptsSeconds - first.ptsSeconds
            if span >= minimumDuration {
                emitted = close(endingAt: unit.ptsSeconds)
            }
        }
        open.append(unit)
        return emitted
    }

    public func flush() -> PackedSegment? {
        guard let last = open.last else { return nil }
        let end = max(last.ptsSeconds, (open.first?.ptsSeconds ?? last.ptsSeconds) + (1.0 / 15.0))
        return close(endingAt: end)
    }

    private func close(endingAt pts: Double) -> PackedSegment? {
        guard let first = open.first else { return nil }
        let units = open
        open.removeAll()
        let duration = max(1.0 / 15.0, pts - first.ptsSeconds)
        let data = muxer.mux(units)
        muxer.reset()
        let current = sequence
        sequence += 1
        return PackedSegment(
            sequence: current,
            filename: String(format: "seg-%05d.ts", current),
            data: data,
            duration: duration,
            programDate: first.capturedAt
        )
    }
}
