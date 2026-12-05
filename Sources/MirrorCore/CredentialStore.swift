import Foundation

public enum SecretKind: String, Codable, Sendable {
    case vncPassword
    case pairingKey
}

public enum CredentialStoreError: Error, Equatable {
    case unreadable
    case unavailable
}

public protocol CredentialStoring: AnyObject {
    func setSecret(_ data: Data, account: String, kind: SecretKind) throws
    func secret(account: String, kind: SecretKind) throws -> Data?
    func removeSecret(account: String, kind: SecretKind) throws
}

public extension CredentialStoring {
    func setPassword(_ password: String, account: String) throws {
        guard let data = password.data(using: .utf8) else { throw CredentialStoreError.unreadable }
        try setSecret(data, account: account, kind: .vncPassword)
    }

    func password(account: String) throws -> String? {
        guard let data = try secret(account: account, kind: .vncPassword) else { return nil }
        guard let password = String(data: data, encoding: .utf8) else { throw CredentialStoreError.unreadable }
        return password
    }

    func setPairingKey(_ key: Data, account: String) throws {
        guard key.count == PairingKey.length else { throw CredentialStoreError.unreadable }
        try setSecret(key, account: account, kind: .pairingKey)
    }

    func pairingKey(account: String) throws -> Data? {
        try secret(account: account, kind: .pairingKey)
    }
}

public final class MemoryCredentialStore: CredentialStoring {
    private var values: [String: Data] = [:]

    public init() {}

    public func setSecret(_ data: Data, account: String, kind: SecretKind) throws {
        values[Self.key(account, kind)] = data
    }

    public func secret(account: String, kind: SecretKind) throws -> Data? {
        values[Self.key(account, kind)]
    }

    public func removeSecret(account: String, kind: SecretKind) throws {
        values.removeValue(forKey: Self.key(account, kind))
    }

    private static func key(_ account: String, _ kind: SecretKind) -> String {
        "\(kind.rawValue).\n\(account)"
    }
}

public enum PairingKey {
    public static let length = 32

    public static func make(using random: (Int) -> Data) -> Data {
        let bytes = random(length)
        if bytes.count == length { return bytes }
        var padded = Data(bytes.prefix(length))
        if padded.count < length {
            padded.append(Data(repeating: 0, count: length - padded.count))
        }
        return padded
    }
}
