import Foundation

/// What kind of address a host string is. The car browser path should use a DNS name.
public enum HostAddressClass: Equatable, Sendable {
    case empty
    case invalid
    case dnsName
    case loopback
    case linkLocal
    case rfc1918
    case cgnat
    case documentation
    case otherNumeric

    /// Car browsers have been reported to block private LAN addresses. A DNS name is the one we treat as acceptable.
    public var isAcceptableCarBrowserTarget: Bool {
        self == .dnsName
    }

    public var carBrowserNote: String? {
        switch self {
        case .dnsName:
            return nil
        case .empty, .invalid:
            return "Enter a host name, not a URL."
        case .loopback, .linkLocal, .rfc1918:
            return "Private and loopback addresses are the ones car browsers usually block. Use a tailnet DNS name or a tunnel for the car."
        case .cgnat:
            return "This is in the carrier-grade range. A car browser may still block the numeric address. Prefer a DNS name."
        case .documentation:
            return "This is a documentation address, not a reachable Mac."
        case .otherNumeric:
            return "A numeric address can work from the phone. For the car browser, prefer a DNS name."
        }
    }
}

public enum HostAddress {
    public static func classify(_ raw: String) -> HostAddressClass {
        let host = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if host.isEmpty { return .empty }
        if host.count > 253 { return .invalid }
        if host.contains(" ") || host.contains("/") || host.contains("@") || host.contains("\\") {
            return .invalid
        }
        if host.contains("://") { return .invalid }
        if host == "localhost" || host == "::1" { return .loopback }
        if host.contains(":") { return .otherNumeric }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        if labels.contains(where: { $0.isEmpty || $0.count > 63 }) { return .invalid }

        if let ipv4 = IPv4(host) {
            return ipv4.addressClass
        }

        let hasLetter = host.contains { $0.isLetter }
        if !hasLetter { return .invalid }
        let allowed = host.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" }
        return allowed ? .dnsName : .invalid
    }
}

struct IPv4: Equatable {
    var a: Int
    var b: Int
    var c: Int
    var d: Int

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var octets: [Int] = []
        for part in parts {
            guard part.count <= 3, part.allSatisfy(\.isNumber), let value = Int(part), (0...255).contains(value) else {
                return nil
            }
            if part.count > 1, part.first == "0" { return nil }
            octets.append(value)
        }
        a = octets[0]
        b = octets[1]
        c = octets[2]
        d = octets[3]
    }

    var addressClass: HostAddressClass {
        if a == 127 { return .loopback }
        if a == 10 { return .rfc1918 }
        if a == 172, (16...31).contains(b) { return .rfc1918 }
        if a == 192, b == 168 { return .rfc1918 }
        if a == 169, b == 254 { return .linkLocal }
        if a == 100, (64...127).contains(b) { return .cgnat }
        if a == 192, b == 0, c == 2 { return .documentation }
        if a == 198, b == 51, c == 100 { return .documentation }
        if a == 203, b == 0, c == 113 { return .documentation }
        return .otherNumeric
    }
}
