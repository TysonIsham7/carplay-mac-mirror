import Foundation

public struct HTTPRequest: Equatable, Sendable {
    public var method: String
    public var path: String
    public var headers: [String: String]

    public init(method: String, path: String, headers: [String: String]) {
        self.method = method
        self.path = path
        self.headers = headers
    }

    public static func parse(_ raw: Data) -> HTTPRequest? {
        guard let text = String(data: raw, encoding: .isoLatin1) else { return nil }
        guard let headerEnd = text.range(of: "\r\n\r\n") else { return nil }
        let head = text[..<headerEnd.lowerBound]
        var lines = head.split(separator: "\r\n", omittingEmptySubsequences: false).map(String.init)
        guard let requestLine = lines.first else { return nil }
        lines.removeFirst()
        let fields = requestLine.split(separator: " ")
        guard fields.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        return HTTPRequest(method: String(fields[0]), path: String(fields[1]), headers: headers)
    }

    public var byteRange: ByteRange? {
        guard let header = headers["range"] else { return nil }
        return ByteRange.parse(header)
    }
}

public struct ByteRange: Equatable, Sendable {
    public var start: Int
    public var endInclusive: Int?

    public init(start: Int, endInclusive: Int?) {
        self.start = start
        self.endInclusive = endInclusive
    }

    public static func parse(_ header: String) -> ByteRange? {
        let trimmed = header.trimmingCharacters(in: .whitespaces)
        guard trimmed.lowercased().hasPrefix("bytes=") else { return nil }
        let spec = trimmed.dropFirst("bytes=".count)
        let pieces = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard pieces.count == 2, let start = Int(pieces[0]), start >= 0 else { return nil }
        if pieces[1].isEmpty { return ByteRange(start: start, endInclusive: nil) }
        guard let end = Int(pieces[1]), end >= start else { return nil }
        return ByteRange(start: start, endInclusive: end)
    }

    public func slice(_ data: Data) -> Data? {
        guard start < data.count else { return nil }
        let end = min(endInclusive ?? (data.count - 1), data.count - 1)
        return data.subdata(in: start..<(end + 1))
    }
}

public struct HTTPResponse: Equatable, Sendable {
    public var status: Int
    public var reason: String
    public var headers: [String: String]
    public var body: Data

    public init(status: Int, reason: String, headers: [String: String], body: Data) {
        self.status = status
        self.reason = reason
        self.headers = headers
        self.body = body
    }

    public static func notFound() -> HTTPResponse {
        HTTPResponse(status: 404, reason: "Not Found", headers: ["Cache-Control": "no-store", "Connection": "close"], body: Data())
    }

    public func serialize() -> Data {
        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        var fields = headers
        fields["Content-Length"] = String(body.count)
        if fields["Connection"] == nil { fields["Connection"] = "close" }
        for key in fields.keys.sorted() {
            head += "\(key): \(fields[key] ?? "")\r\n"
        }
        head += "\r\n"
        var data = Data(head.utf8)
        data.append(body)
        return data
    }
}
