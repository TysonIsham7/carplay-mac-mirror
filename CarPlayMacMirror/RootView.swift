import SwiftUI

struct RootView: View {
    @ObservedObject private var session = SessionHub.shared.session
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if session.phase == .connected {
                SessionShell(session: session)
            } else {
                ConnectView(session: session)
            }
        }
        .preferredColorScheme(.dark)
        .onChange(of: scenePhase) { _, phase in
            session.setSceneActive(phase == .active)
        }
    }
}

struct ModeRail: View {
    @Binding var mode: SurfaceMode
    var forwarding: Bool
    var onDisconnect: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(SurfaceMode.allCases) { item in
                Button {
                    mode = item
                } label: {
                    Text(item.rawValue)
                        .font(.caption2.weight(mode == item ? .semibold : .regular))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(mode == item ? Color.white.opacity(0.16) : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 4)
            Text(forwarding ? "Forwarding" : "Paused")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Button("Close", action: onDisconnect)
                .font(.caption2)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial)
    }
}

enum SurfaceMode: String, CaseIterable, Identifiable {
    case watch = "Watch"
    case glass = "Glass"
    case stream = "Stream"
    case probe = "Probe"

    var id: String { rawValue }
}
