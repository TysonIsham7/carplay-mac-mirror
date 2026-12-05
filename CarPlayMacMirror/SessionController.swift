import Foundation
import Security
import UIKit

final class SessionHub {
    static let shared = SessionHub()
    let session: SessionController

    private init() {
        session = SessionController()
    }
}

enum SessionPhase: Equatable {
    case idle
    case connecting
    case connected
    case disconnecting
}

enum StreamPictureSource: String, CaseIterable, Identifiable {
    case macFrames = "Mac frames"
    case testPattern = "Test pattern"

    var id: String { rawValue }
}

final class FrameBox {
    private let lock = NSLock()
    private var image: CGImage?

    func store(_ image: CGImage) {
        lock.lock()
        self.image = image
        lock.unlock()
    }

    func load() -> CGImage? {
        lock.lock()
        defer { lock.unlock() }
        return image
    }
}

final class SessionController: ObservableObject {
    @Published private(set) var phase: SessionPhase = .idle
    @Published private(set) var statusText = "Not connected"
    @Published var lastError: String?
    @Published private(set) var frameImage: UIImage?
    @Published private(set) var framebuffer = PlaneSize(width: 0, height: 0)
    @Published private(set) var cursor = PlanePoint(x: 0, y: 0)
    @Published var sensitivity: Double = 1.8
    @Published private(set) var inputGate = InputGate()
    @Published private(set) var hosts: [SavedHost] = []
    @Published var pictureSource: StreamPictureSource = .testPattern

    let stream = StreamEngine()
    let frames = FrameBox()
    private let credentials: CredentialStoring
    private let hostStore: SavedHostStore
    private let bridge = VNCBridge()
    private var activeHostID: UUID?
    private var lastUIUpdate = Date.distantPast

    init(credentials: CredentialStoring = KeychainCredentialStore(), hostsURL: URL = SessionController.defaultHostsURL()) {
        self.credentials = credentials
        hostStore = SavedHostStore(fileURL: hostsURL)
        bridge.owner = self
        stream.frameSource = { [weak self] in self?.frames.load() }
        reloadHosts()
    }

    func reloadHosts() {
        hosts = (try? hostStore.load()) ?? []
    }

    func save(displayName: String, hostname: String, port: UInt16, username: String, password: String) throws {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHost = hostname.trimmingCharacters(in: .whitespacesAndNewlines)
        let hostClass = HostAddress.classify(trimmedHost)
        guard hostClass != .empty, hostClass != .invalid else { throw SavedHostStoreError.unreadable }
        let host = SavedHost(
            displayName: trimmedName.isEmpty ? trimmedHost : trimmedName,
            hostname: trimmedHost,
            port: port == 0 ? 5900 : port,
            username: username.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        var next = hosts
        next.append(host)
        try hostStore.save(next)
        if !password.isEmpty {
            try credentials.setPassword(password, account: host.id.uuidString)
        }
        let pairing = PairingKey.make { count in
            var data = Data(count: count)
            let status = data.withUnsafeMutableBytes { buffer -> OSStatus in
                guard let address = buffer.baseAddress else { return errSecParam }
                return SecRandomCopyBytes(kSecRandomDefault, count, address)
            }
            return status == errSecSuccess ? data : Data(repeating: 0, count: count)
        }
        try credentials.setPairingKey(pairing, account: host.id.uuidString)
        reloadHosts()
    }

    func delete(_ host: SavedHost) {
        hosts.removeAll { $0.id == host.id }
        try? hostStore.save(hosts)
        try? credentials.removeSecret(account: host.id.uuidString, kind: .vncPassword)
        try? credentials.removeSecret(account: host.id.uuidString, kind: .pairingKey)
        if activeHostID == host.id {
            disconnect()
        }
    }

    func hasPassword(for host: SavedHost) -> Bool {
        ((try? credentials.password(account: host.id.uuidString))?.isEmpty == false)
    }

    func connect(_ host: SavedHost, password override: String?) {
        let password = override ?? (try? credentials.password(account: host.id.uuidString)) ?? ""
        guard !password.isEmpty else {
            lastError = "Enter the Screen Sharing password for this Mac."
            return
        }
        lastError = nil
        activeHostID = host.id
        phase = .connecting
        statusText = "Connecting"
        bridge.connect(hostname: host.hostname, port: host.port, username: host.username, password: password)
    }

    func disconnect() {
        lastError = nil
        phase = .disconnecting
        statusText = "Disconnecting"
        bridge.disconnect()
        phase = .idle
        statusText = "Not connected"
        activeHostID = nil
        frameImage = nil
    }

    func noteLink(_ status: LinkStatus, message: String?) {
        switch status {
        case .connecting:
            phase = .connecting
            statusText = "Connecting"
        case .connected:
            phase = .connected
            statusText = "Connected"
            lastError = nil
        case .disconnecting:
            phase = .disconnecting
            statusText = "Disconnecting"
        case .disconnected:
            let intentional = phase == .idle || phase == .disconnecting
            phase = .idle
            statusText = "Not connected"
            if !intentional, let message, !message.isEmpty {
                lastError = message
            }
        }
    }

    func noteFrame(_ image: CGImage, size: PlaneSize) {
        frames.store(image)
        let sizeChanged = framebuffer != size
        framebuffer = size
        if sizeChanged || (cursor.x == 0 && cursor.y == 0) {
            cursor = PlanePoint(x: size.width / 2, y: size.height / 2)
        }
        let now = Date()
        guard now.timeIntervalSince(lastUIUpdate) >= (1.0 / 15.0) else { return }
        lastUIUpdate = now
        frameImage = UIImage(cgImage: image)
    }

    func setSceneActive(_ active: Bool) {
        var gate = inputGate
        gate.sceneIsActive = active
        inputGate = gate
    }

    func setEdgePaused(_ paused: Bool) {
        var gate = inputGate
        gate.edgePaused = paused
        inputGate = gate
    }

    func setUserPaused(_ paused: Bool) {
        var gate = inputGate
        gate.userPaused = paused
        inputGate = gate
    }

    func pointerMoved(to point: PlanePoint) {
        guard canSend else { return }
        cursor = point
        bridge.move(to: point, framebuffer: framebuffer)
    }

    func nudge(dx: Double, dy: Double) {
        guard canSend else { return }
        cursor = TrackpadPointer.moved(cursor, delta: PlanePoint(x: dx, y: dy), bounds: framebuffer, sensitivity: sensitivity)
        bridge.move(to: cursor, framebuffer: framebuffer)
    }

    func button(_ button: PointerButton, down: Bool) {
        guard canSend else { return }
        bridge.button(button, down: down, at: cursor, framebuffer: framebuffer)
    }

    func click(_ button: PointerButton, at point: PlanePoint) {
        guard canSend else { return }
        cursor = point
        bridge.button(button, down: true, at: point, framebuffer: framebuffer)
        bridge.button(button, down: false, at: point, framebuffer: framebuffer)
    }

    func scroll(horizontal: Int, vertical: Int) {
        guard canSend else { return }
        bridge.scroll(horizontal: horizontal, vertical: vertical, at: cursor, framebuffer: framebuffer)
    }

    func type(_ text: String, modifiers: Set<ModifierKey>) {
        guard canSend else { return }
        bridge.modifiers(modifiers, down: true)
        for character in text {
            bridge.type(character)
        }
        bridge.modifiers(modifiers, down: false)
    }

    private var canSend: Bool {
        phase == .connected && inputGate.isForwarding
    }

    static func defaultHostsURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base
            .appendingPathComponent("app.carplaymacmirror", isDirectory: true)
            .appendingPathComponent("hosts.json")
    }
}
