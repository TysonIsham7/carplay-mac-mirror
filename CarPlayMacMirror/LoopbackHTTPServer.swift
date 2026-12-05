import Foundation
import Network

final class LoopbackHTTPServer {
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "app.carplaymacmirror.http")
    private var library: HLSMediaLibrary?

    func start(library: HLSMediaLibrary) async throws -> UInt16 {
        self.library = library
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
        parameters.acceptLocalOnly = true
        let listener = try NWListener(using: parameters)
        self.listener = listener
        return try await withCheckedThrowingContinuation { continuation in
            let box = ResumeBox()
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard box.claim() else { return }
                    continuation.resume(returning: listener.port?.rawValue ?? 0)
                case let .failed(error):
                    guard box.claim() else { return }
                    continuation.resume(throwing: error)
                case .cancelled:
                    guard box.claim() else { return }
                    continuation.resume(throwing: URLError(.cancelled))
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: queue)
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        library = nil
    }

    private func accept(_ connection: NWConnection) {
        guard Self.isLoopback(connection.endpoint) else {
            connection.cancel()
            return
        }
        connection.start(queue: queue)
        read(connection, buffer: Data())
    }

    private func read(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var next = buffer
            if let data { next.append(data) }
            if next.count > 32 * 1024 {
                connection.cancel()
                return
            }
            if let request = HTTPRequest.parse(next) {
                let response = self.response(for: request)
                connection.send(content: response.serialize(), completion: .contentProcessed { _ in
                    connection.cancel()
                })
                return
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            self.read(connection, buffer: next)
        }
    }

    private func response(for request: HTTPRequest) -> HTTPResponse {
        guard request.method == "GET", let library else { return .notFound() }
        switch HLSRouter.route(path: request.path, token: library.token) {
        case .notFound:
            return .notFound()
        case .playlist:
            return HTTPResponse(
                status: 200,
                reason: "OK",
                headers: [
                    "Content-Type": "application/vnd.apple.mpegurl",
                    "Cache-Control": "no-store"
                ],
                body: Data(library.playlist().utf8)
            )
        case let .segment(name):
            guard let data = library.segment(name) else { return .notFound() }
            if let range = request.byteRange, let slice = range.slice(data) {
                let end = range.start + slice.count - 1
                return HTTPResponse(
                    status: 206,
                    reason: "Partial Content",
                    headers: [
                        "Content-Type": "video/mp2t",
                        "Accept-Ranges": "bytes",
                        "Content-Range": "bytes \(range.start)-\(end)/\(data.count)",
                        "Cache-Control": "no-store"
                    ],
                    body: slice
                )
            }
            return HTTPResponse(
                status: 200,
                reason: "OK",
                headers: [
                    "Content-Type": "video/mp2t",
                    "Accept-Ranges": "bytes",
                    "Cache-Control": "no-store"
                ],
                body: data
            )
        }
    }

    private static func isLoopback(_ endpoint: NWEndpoint) -> Bool {
        switch endpoint {
        case let .hostPort(host, _):
            switch host {
            case let .ipv4(address):
                guard let loopback = IPv4Address("127.0.0.1") else { return false }
                return address == loopback
            case let .ipv6(address):
                guard let loopback = IPv6Address("::1") else { return false }
                return address == loopback
            default:
                return false
            }
        default:
            return false
        }
    }
}

private final class ResumeBox {
    private var resumed = false
    private let lock = NSLock()

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if resumed { return false }
        resumed = true
        return true
    }
}
