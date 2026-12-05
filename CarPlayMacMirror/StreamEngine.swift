import AVFoundation
import CoreGraphics
import Foundation
import Security

final class StreamEngine: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var loopbackURL: URL?
    @Published private(set) var lagMilliseconds: Double?
    @Published private(set) var segmentCount = 0
    @Published private(set) var externalPlayback = false
    @Published var lastError: String?

    var frameSource: (() -> CGImage?)?

    let player = AVPlayer()
    private let encoder = FrameEncoder()
    private let server = LoopbackHTTPServer()
    private let packQueue = DispatchQueue(label: "app.carplaymacmirror.pack")
    private var pump: SegmentPump?
    private var timer: Timer?
    private var startedAt = Date()
    private var patternFrame = 0
    private var source: StreamPictureSource = .testPattern
    private var starting = false
    private var generation = 0

    func start(source: StreamPictureSource) {
        guard !running, !starting else { return }
        starting = true
        generation += 1
        let generation = self.generation
        lastError = nil
        self.source = source
        let token = SessionToken.make { count in
            var data = Data(count: count)
            let status = data.withUnsafeMutableBytes { buffer -> OSStatus in
                guard let address = buffer.baseAddress else { return errSecParam }
                return SecRandomCopyBytes(kSecRandomDefault, count, address)
            }
            return status == errSecSuccess ? data : Data()
        }
        guard !token.isEmpty else {
            lastError = "Could not mint a session token."
            return
        }
        let library = HLSMediaLibrary(token: token)
        let pump = SegmentPump(library: library)
        self.pump = pump
        encoder.onAccessUnit = { [weak self] annexB, isKey, pts, date in
            self?.packQueue.async {
                let count = pump.push(annexB: annexB, isKey: isKey, pts: pts, capturedAt: date)
                DispatchQueue.main.async {
                    self?.noteSegments(count)
                }
            }
        }
        player.allowsExternalPlayback = true
        player.usesExternalPlaybackWhileExternalScreenIsActive = true
        Task {
            do {
                let port = try await server.start(library: library)
                await MainActor.run {
                    guard self.generation == generation else {
                        self.server.stop()
                        return
                    }
                    self.startedAt = Date()
                    self.loopbackURL = URL(string: "http://127.0.0.1:\(port)/s/\(token)/index.m3u8")
                    self.starting = false
                    self.running = true
                    self.startClock()
                }
            } catch {
                await MainActor.run {
                    guard self.generation == generation else { return }
                    self.starting = false
                    self.lastError = "The loopback stream server did not start."
                    self.encoder.onAccessUnit = nil
                    self.pump = nil
                }
            }
        }
    }

    func stop() {
        generation += 1
        starting = false
        timer?.invalidate()
        timer = nil
        encoder.onAccessUnit = nil
        encoder.stop()
        packQueue.sync {
            _ = pump?.flush()
        }
        server.stop()
        pump = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        running = false
        loopbackURL = nil
        segmentCount = 0
        lagMilliseconds = nil
        externalPlayback = false
    }

    private func startClock() {
        let timer = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard running else { return }
        let now = Date()
        let pts = now.timeIntervalSince(startedAt)
        let image: CGImage?
        if source == .macFrames, let frame = frameSource?() {
            image = frame
        } else {
            image = PatternImage.make(frameIndex: patternFrame, capturedAt: now)
            patternFrame += 1
        }
        if let image {
            encoder.submit(image: image, capturedAt: now, pts: pts)
        }
        if let date = player.currentItem?.currentDate() {
            lagMilliseconds = LatencyMath.milliseconds(sent: date, observed: now)
        }
        if externalPlayback != player.isExternalPlaybackActive {
            externalPlayback = player.isExternalPlaybackActive
            ProbeLog.shared.add("externalPlaybackActive=\(externalPlayback)")
        }
    }

    private func noteSegments(_ count: Int) {
        segmentCount = count
        guard count > 0, player.currentItem == nil, let loopbackURL else { return }
        let item = AVPlayerItem(url: loopbackURL)
        item.preferredForwardBufferDuration = 0.5
        player.replaceCurrentItem(with: item)
        configureAudioSession()
        player.play()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? session.setActive(true)
    }
}

private final class SegmentPump {
    private let library: HLSMediaLibrary
    private let segmenter = LiveSegmenter()

    init(library: HLSMediaLibrary) {
        self.library = library
    }

    func push(annexB: Data, isKey: Bool, pts: Double, capturedAt: Date) -> Int {
        let unit = AccessUnit(annexB: annexB, isKey: isKey, ptsSeconds: pts, capturedAt: capturedAt)
        if let packed = segmenter.push(unit) {
            library.append(packed)
        }
        return library.count
    }

    func flush() -> Int {
        if let packed = segmenter.flush() {
            library.append(packed)
        }
        return library.count
    }
}
