import Foundation
import RoyalVNCKit

enum PointerButton {
    case left
    case middle
    case right

    var vnc: VNCMouseButton {
        switch self {
        case .left: return .left
        case .middle: return .middle
        case .right: return .right
        }
    }
}

enum ModifierKey: String, CaseIterable, Identifiable {
    case command
    case option
    case control
    case shift

    var id: String { rawValue }

    var title: String {
        switch self {
        case .command: return "⌘"
        case .option: return "⌥"
        case .control: return "⌃"
        case .shift: return "⇧"
        }
    }

    var code: VNCKeyCode {
        switch self {
        case .command: return .command
        case .option: return .option
        case .control: return .control
        case .shift: return .shift
        }
    }
}

enum LinkStatus {
    case connecting
    case connected
    case disconnecting
    case disconnected
}

/// Owns one RoyalVNCKit connection. Pointer and key events from every surface go through here.
final class VNCBridge: NSObject, VNCConnectionDelegate {
    weak var owner: SessionController?
    private var connection: VNCConnection?
    private var retiring: [VNCConnection] = []
    private var username = ""
    private var password = ""

    func connect(hostname: String, port: UInt16, username: String, password: String) {
        retireCurrent()
        self.username = username
        self.password = password
        let settings = VNCConnection.Settings(
            isDebugLoggingEnabled: false,
            hostname: hostname,
            port: port,
            isShared: true,
            isScalingEnabled: false,
            useDisplayLink: false,
            inputMode: .forwardKeyboardShortcutsEvenIfInUseLocally,
            isClipboardRedirectionEnabled: false,
            colorDepth: .depth24Bit,
            frameEncodings: .default
        )
        let connection = VNCConnection(settings: settings)
        connection.delegate = self
        self.connection = connection
        connection.connect()
    }

    func disconnect() {
        retireCurrent()
        if connection == nil, retiring.isEmpty {
            password = ""
        }
    }

    private func retireCurrent() {
        guard let connection else { return }
        retiring.append(connection)
        self.connection = nil
        connection.disconnect()
    }

    func move(to point: PlanePoint, framebuffer: PlaneSize) {
        guard let connection else { return }
        connection.mouseMove(x: Self.coordinate(point.x, limit: framebuffer.width), y: Self.coordinate(point.y, limit: framebuffer.height))
    }

    func button(_ button: PointerButton, down: Bool, at point: PlanePoint, framebuffer: PlaneSize) {
        guard let connection else { return }
        let x = Self.coordinate(point.x, limit: framebuffer.width)
        let y = Self.coordinate(point.y, limit: framebuffer.height)
        if down {
            connection.mouseButtonDown(button.vnc, x: x, y: y)
        } else {
            connection.mouseButtonUp(button.vnc, x: x, y: y)
        }
    }

    func scroll(horizontal: Int, vertical: Int, at point: PlanePoint, framebuffer: PlaneSize) {
        guard let connection else { return }
        let x = Self.coordinate(point.x, limit: framebuffer.width)
        let y = Self.coordinate(point.y, limit: framebuffer.height)
        if vertical > 0 {
            connection.mouseWheel(.down, x: x, y: y, steps: UInt32(vertical))
        } else if vertical < 0 {
            connection.mouseWheel(.up, x: x, y: y, steps: UInt32(-vertical))
        }
        if horizontal > 0 {
            connection.mouseWheel(.right, x: x, y: y, steps: UInt32(horizontal))
        } else if horizontal < 0 {
            connection.mouseWheel(.left, x: x, y: y, steps: UInt32(-horizontal))
        }
    }

    func type(_ character: Character) {
        if character == "\n" || character == "\r" {
            tap(.return)
            return
        }
        if character == "\t" {
            tap(.tab)
            return
        }
        if character == "\u{8}" || character == "\u{7F}" {
            tap(.delete)
            return
        }
        for code in VNCKeyCode.withCharacter(character) {
            connection?.keyDown(code)
            connection?.keyUp(code)
        }
    }

    func modifiers(_ keys: Set<ModifierKey>, down: Bool) {
        for key in keys {
            if down {
                connection?.keyDown(key.code)
            } else {
                connection?.keyUp(key.code)
            }
        }
    }

    private func tap(_ code: VNCKeyCode) {
        connection?.keyDown(code)
        connection?.keyUp(code)
    }

    private static func coordinate(_ value: Double, limit: Double) -> UInt16 {
        let maxValue = max(0, Int(limit.rounded(.down)) - 1)
        let clamped = min(max(0, Int(value.rounded())), maxValue)
        return UInt16(clamping: clamped)
    }

    func connection(_ connection: VNCConnection, stateDidChange connectionState: VNCConnection.ConnectionState) {
        let status: LinkStatus
        switch connectionState.status {
        case .connecting: status = .connecting
        case .connected: status = .connected
        case .disconnecting: status = .disconnecting
        case .disconnected: status = .disconnected
        }
        let message = connectionState.error.map { String(describing: $0) }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if let index = self.retiring.firstIndex(where: { $0 === connection }) {
                self.retiring.remove(at: index)
                connection.delegate = nil
                guard self.connection == nil else { return }
                self.password = ""
                self.owner?.noteLink(.disconnected, message: message)
                return
            }
            guard self.connection === connection else { return }
            if status == .disconnected {
                self.password = ""
                self.connection?.delegate = nil
                self.connection = nil
            }
            self.owner?.noteLink(status, message: message)
        }
    }

    func connection(
        _ connection: VNCConnection,
        credentialFor authenticationType: VNCAuthenticationType,
        completion: @escaping (VNCCredential?) -> Void
    ) {
        if authenticationType.requiresUsername {
            guard !username.isEmpty, !password.isEmpty else {
                DispatchQueue.main.async { [weak self] in
                    self?.owner?.lastError = "This Mac asked for an account name and password."
                }
                completion(nil)
                return
            }
            completion(VNCUsernamePasswordCredential(username: username, password: password))
            return
        }
        if authenticationType.requiresPassword {
            guard !password.isEmpty else {
                completion(nil)
                return
            }
            completion(VNCPasswordCredential(password: password))
            return
        }
        completion(nil)
    }

    func connection(_ connection: VNCConnection, didCreateFramebuffer framebuffer: VNCFramebuffer) {
        publish(framebuffer)
    }

    func connection(_ connection: VNCConnection, didResizeFramebuffer framebuffer: VNCFramebuffer) {
        publish(framebuffer)
    }

    func connection(
        _ connection: VNCConnection,
        didUpdateFramebuffer framebuffer: VNCFramebuffer,
        x: UInt16,
        y: UInt16,
        width: UInt16,
        height: UInt16
    ) {
        publish(framebuffer)
    }

    func connection(_ connection: VNCConnection, didUpdateCursor cursor: VNCCursor) {
        // The remote cursor image is not drawn in this prototype. Screen Sharing often composites it.
    }

    private func publish(_ framebuffer: VNCFramebuffer) {
        guard let image = framebuffer.cgImage else { return }
        let copy = image.copy() ?? image
        let size = PlaneSize(width: Double(framebuffer.size.width), height: Double(framebuffer.size.height))
        DispatchQueue.main.async { [weak self] in
            self?.owner?.noteFrame(copy, size: size)
        }
    }
}
