import SwiftUI

struct SessionShell: View {
    @ObservedObject var session: SessionController
    @State private var mode: SurfaceMode = .watch
    @State private var showKeys = false

    var body: some View {
        ZStack(alignment: .top) {
            surface
            VStack(spacing: 0) {
                ModeRail(mode: $mode, forwarding: session.inputGate.isForwarding) {
                    session.disconnect()
                }
                if mode == .glass {
                    HStack {
                        Text("Input only. The picture stays on the stream, not on this glass.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(showKeys ? "Hide keys" : "Keys") { showKeys.toggle() }
                            .font(.caption2)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .allowsHitTesting(true)
                }
                Spacer().allowsHitTesting(false)
                if showKeys && mode == .glass {
                    KeyboardBar(session: session)
                }
            }
        }
        .background(Color.black)
    }

    @ViewBuilder
    private var surface: some View {
        switch mode {
        case .watch:
            WatchCanvas(session: session)
        case .glass:
            GlassPad(session: session)
        case .stream:
            StreamHarnessView(session: session)
        case .probe:
            ProbeView(session: session)
        }
    }
}

private struct KeyboardBar: View {
    @ObservedObject var session: SessionController
    @State private var draft = ""
    @State private var armed: Set<ModifierKey> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ForEach(ModifierKey.allCases) { key in
                    Button(key.title) {
                        if armed.contains(key) {
                            armed.remove(key)
                        } else {
                            armed.insert(key)
                        }
                    }
                    .font(.body.weight(armed.contains(key) ? .bold : .regular))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(armed.contains(key) ? Color.white.opacity(0.2) : Color.white.opacity(0.06), in: Capsule())
                }
                Spacer()
            }
            HStack {
                Text("Sensitivity \(session.sensitivity, specifier: "%.1f")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Slider(value: $session.sensitivity, in: 0.4...4.0)
            }
            TextField("Type to the Mac", text: $draft)
                .textFieldStyle(.roundedBorder)
                .onChange(of: draft) { _, value in
                    guard !value.isEmpty else { return }
                    let modifiers = armed
                    armed.removeAll()
                    draft = ""
                    session.type(value, modifiers: modifiers)
                }
        }
        .padding(12)
        .background(.ultraThinMaterial)
    }
}
