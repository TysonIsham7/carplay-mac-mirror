import Foundation

public enum AnnexB {
    /// Converts AVCC length-prefixed NAL units into Annex-B (4-byte start codes).
    public static func fromAVCC(_ data: Data) -> Data? {
        var output = Data()
        var offset = 0
        let bytes = [UInt8](data)
        if bytes.isEmpty { return Data() }
        while offset + 4 <= bytes.count {
            let length = (Int(bytes[offset]) << 24)
                | (Int(bytes[offset + 1]) << 16)
                | (Int(bytes[offset + 2]) << 8)
                | Int(bytes[offset + 3])
            offset += 4
            guard length >= 0, offset + length <= bytes.count else { return nil }
            output.append(contentsOf: [0, 0, 0, 1])
            output.append(contentsOf: bytes[offset..<(offset + length)])
            offset += length
        }
        guard offset == bytes.count else { return nil }
        return output
    }
}
