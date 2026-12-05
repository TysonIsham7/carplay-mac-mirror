import AVKit
import SwiftUI

struct StreamHarnessView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var stream: StreamEngine

    init(session: SessionController) {
        self.session = session
        _stream = ObservedObject(wrappedValue: session.stream)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Re-encodes frames on this phone and plays them in AVPlayer. AirPlay from here is the candidate path into a parked car or an Apple TV. It is view-only.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Picker("Picture", selection: $session.pictureSource) {
                    ForEach(StreamPictureSource.allCases) { source in
                        Text(source.rawValue).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(stream.running)
                HStack {
                    Button(stream.running ? "Stop stream" : "Start stream") {
                        if stream.running {
                            stream.stop()
                        } else {
                            stream.start(source: session.pictureSource)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    AirPlayButton()
                        .frame(width: 44, height: 44)
                }
                PlayerScreen(player: stream.player)
                    .frame(height: 220)
                    .background(Color.black, in: RoundedRectangle(cornerRadius: 12))
                LabeledContent("Segments", value: "\(stream.segmentCount)")
                LabeledContent("Player lag") {
                    if let lag = stream.lagMilliseconds {
                        Text("\(Int(lag)) ms")
                    } else {
                        Text("Waiting for program date")
                    }
                }
                LabeledContent("External playback", value: stream.externalPlayback ? "Active" : "On this phone")
                Text("The burned-in t= value is milliseconds since 1970. Compare it with a clock on the far screen. The lag number is the player's program-date offset and includes its buffer. Neither number has been measured on a car.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("The playlist is served on 127.0.0.1 only, with a one-time token in the path. It is not a cloud relay. iOS will suspend this server when the app leaves the foreground.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let lastError = stream.lastError {
                    Text(lastError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding()
            .padding(.top, 36)
        }
    }
}

private struct PlayerScreen: UIViewControllerRepresentable {
    let player: AVPlayer

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.allowsPictureInPicturePlayback = false
        controller.updatesNowPlayingInfoCenter = false
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player {
            controller.player = player
        }
    }
}
