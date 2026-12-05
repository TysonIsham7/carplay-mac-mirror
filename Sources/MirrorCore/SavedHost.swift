import Foundation

/// A remembered Mac. The password is never a field on this value.
public struct SavedHost: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var displayName: String
    public var hostname: String
    public var port: UInt16
    public var username: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        displayName: String,
        hostname: String,
        port: UInt16 = 5900,
        username: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.displayName = displayName
        self.hostname = hostname
        self.port = port
        self.username = username
        self.createdAt = createdAt
    }

    public var addressClass: HostAddressClass {
        HostAddress.classify(hostname)
    }
}

public enum SavedHostStoreError: Error, Equatable {
    case unreadable
}

public struct SavedHostStore {
    public var fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func load() throws -> [SavedHost] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            throw SavedHostStoreError.unreadable
        }
        do {
            return try Self.decoder.decode([SavedHost].self, from: data)
        } catch {
            throw SavedHostStoreError.unreadable
        }
    }

    public func save(_ hosts: [SavedHost]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(hosts)
        try data.write(to: fileURL, options: .atomic)
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
