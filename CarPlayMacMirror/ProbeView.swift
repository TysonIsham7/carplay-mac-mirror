import AVFoundation
import SwiftUI

struct ProbeView: View {
    @ObservedObject var session: SessionController
    @ObservedObject private var log = ProbeLog.shared
    @State private var registrar = RegistrarBox()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("AirPlay sends a picture out. The public external-display scene is non-interactive. This screen records whether any input comes back. Expect none.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack {
                    AirPlayButton()
                        .frame(width: 44, height: 44)
                    Button("Log routes") { logRoutes() }
                        .buttonStyle(.bordered)
                    Button("Register accessory") {
                        if let controller = registrar.controller {
                            ExternalDisplayRegistration.shared.register(on: controller)
                        } else {
                            ProbeLog.shared.add("No view controller yet.")
                        }
                    }
                    .buttonStyle(.bordered)
                }
                Text(ExternalDisplayAPI.directCallCompiled
                    ? "IOS_27_SDK is on. Registration calls UISceneAccessory.externalNonInteractive(sceneConfiguration:)."
                    : "IOS_27_SDK is off. Registration logs whether UISceneAccessory exists and does not call it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(CarPlayVideoScene.isCompiled
                    ? "The CarPlay video scene is compiled into this build."
                    : "The CarPlay video scene is not compiled. The default scheme leaves that flag off.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("iOS does not give an app the list of AirPlay video devices. The button above is the system picker. The log records port types, not device names.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                RegistrarAnchor(box: registrar)
                    .frame(width: 0, height: 0)
                ForEach(Array(log.lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(.caption2, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding()
            .padding(.top, 36)
        }
        .onAppear(perform: logRoutes)
    }

    private func logRoutes() {
        let audio = AVAudioSession.sharedInstance()
        try? audio.setCategory(.playback, mode: .moviePlayback, options: [.allowAirPlay])
        try? audio.setActive(true)
        let types = audio.currentRoute.outputs.map(\.portType.rawValue).joined(separator: ", ")
        ProbeLog.shared.add("audio port types: \(types.isEmpty ? "none" : types)")
        let detector = AVRouteDetector()
        detector.isRouteDetectionEnabled = true
        ProbeLog.shared.add("multipleRoutesDetected=\(detector.multipleRoutesDetected)")
        ProbeLog.shared.add("player externalPlaybackActive=\(session.stream.player.isExternalPlaybackActive)")
    }
}

private final class RegistrarBox {
    weak var controller: UIViewController?
}

private struct RegistrarAnchor: UIViewControllerRepresentable {
    let box: RegistrarBox

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        box.controller = controller
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        box.controller = uiViewController
    }
}
