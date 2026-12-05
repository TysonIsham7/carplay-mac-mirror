import XCTest
@testable import MirrorCore

final class HostTests: XCTestCase {
    func testClassifiesAddresses() {
        XCTAssertEqual(HostAddress.classify(""), .empty)
        XCTAssertEqual(HostAddress.classify("http://mac.example"), .invalid)
        XCTAssertEqual(HostAddress.classify("mac.example/path"), .invalid)
        XCTAssertEqual(HostAddress.classify("not a host"), .invalid)
        XCTAssertEqual(HostAddress.classify("256.1.1.1"), .invalid)
        XCTAssertEqual(HostAddress.classify("mac.example.ts.net"), .dnsName)
        XCTAssertEqual(HostAddress.classify("localhost"), .loopback)
        XCTAssertEqual(HostAddress.classify("127.0.0.1"), .loopback)
        XCTAssertEqual(HostAddress.classify("10.1.2.3"), .rfc1918)
        XCTAssertEqual(HostAddress.classify("172.16.0.1"), .rfc1918)
        XCTAssertEqual(HostAddress.classify("172.31.255.255"), .rfc1918)
        XCTAssertEqual(HostAddress.classify("172.32.0.1"), .otherNumeric)
        XCTAssertEqual(HostAddress.classify("192.168.1.20"), .rfc1918)
        XCTAssertEqual(HostAddress.classify("169.254.1.1"), .linkLocal)
        XCTAssertEqual(HostAddress.classify("100.64.0.1"), .cgnat)
        XCTAssertEqual(HostAddress.classify("100.127.255.255"), .cgnat)
        XCTAssertEqual(HostAddress.classify("100.128.0.1"), .otherNumeric)
        XCTAssertEqual(HostAddress.classify("192.0.2.10"), .documentation)
        XCTAssertEqual(HostAddress.classify("198.51.100.8"), .documentation)
        XCTAssertEqual(HostAddress.classify("203.0.113.4"), .documentation)
        XCTAssertEqual(HostAddress.classify("8.8.8.8"), .otherNumeric)
    }

    func testOnlyDnsNamesAreCarBrowserTargets() {
        XCTAssertTrue(HostAddressClass.dnsName.isAcceptableCarBrowserTarget)
        XCTAssertFalse(HostAddressClass.rfc1918.isAcceptableCarBrowserTarget)
        XCTAssertFalse(HostAddressClass.cgnat.isAcceptableCarBrowserTarget)
        XCTAssertNotNil(HostAddressClass.rfc1918.carBrowserNote)
        XCTAssertNil(HostAddressClass.dnsName.carBrowserNote)
    }

    func testSavedHostRoundTripOmitsSecrets() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = SavedHostStore(fileURL: directory.appendingPathComponent("hosts.json"))
        let host = SavedHost(
            displayName: "Example",
            hostname: "mac.example.ts.net",
            port: 5900,
            username: "remoteuser",
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try store.save([host])
        let raw = try String(contentsOf: store.fileURL, encoding: .utf8)
        XCTAssertFalse(raw.lowercased().contains("password"))
        XCTAssertFalse(raw.lowercased().contains("pairing"))
        let loaded = try store.load()
        XCTAssertEqual(loaded, [host])
        XCTAssertEqual(try SavedHostStore(fileURL: directory.appendingPathComponent("missing.json")).load(), [])
    }

    func testMemoryCredentialsAndPairingKey() throws {
        let store = MemoryCredentialStore()
        try store.setPassword("correct horse", account: "host-1")
        XCTAssertEqual(try store.password(account: "host-1"), "correct horse")
        let key = PairingKey.make { Data(repeating: 7, count: $0) }
        XCTAssertEqual(key.count, PairingKey.length)
        try store.setPairingKey(key, account: "host-1")
        XCTAssertEqual(try store.pairingKey(account: "host-1"), key)
        XCTAssertEqual(try store.password(account: "host-1"), "correct horse")
        try store.removeSecret(account: "host-1", kind: .vncPassword)
        XCTAssertNil(try store.password(account: "host-1"))
        XCTAssertThrowsError(try store.setPairingKey(Data([1, 2, 3]), account: "host-1"))
    }
}
