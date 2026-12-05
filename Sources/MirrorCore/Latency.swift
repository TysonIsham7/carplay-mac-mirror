import Foundation

public enum LatencyMath {
    public static func milliseconds(sent: Date, observed: Date) -> Double {
        observed.timeIntervalSince(sent) * 1000
    }
}

public enum ProgramDateTime {
    public static func format(_ date: Date) -> String {
        formatter.string(from: date)
    }

    public static func parse(_ text: String) -> Date? {
        formatter.date(from: text)
    }

    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}

public enum SessionToken {
    public static func make(count: Int = 24, random: (Int) -> Data) -> String {
        let bytes = random(max(8, count))
        return bytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

public enum TokenEquality {
    /// Compares two tokens without returning early on the first differing byte.
    public static func matches(_ lhs: String, _ rhs: String) -> Bool {
        let left = Array(lhs.utf8)
        let right = Array(rhs.utf8)
        var diff = left.count ^ right.count
        let length = max(left.count, right.count)
        for index in 0..<length {
            let l: UInt8 = index < left.count ? left[index] : 0
            let r: UInt8 = index < right.count ? right[index] : 0
            diff |= Int(l ^ r)
        }
        return diff == 0
    }
}
