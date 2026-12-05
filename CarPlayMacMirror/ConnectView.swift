import SwiftUI

struct ConnectView: View {
    @ObservedObject var session: SessionController
    @State private var showingEditor = false
    @State private var showingTesla = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Parked or charging only. The phone has to be here to start the stream. The car cannot open it alone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Saved Macs") {
                    if session.hosts.isEmpty {
                        Text("No Macs yet. Add one by its tailnet name and Screen Sharing port, usually 5900.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(session.hosts) { host in
                        Button {
                            session.connect(host, password: nil)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(host.displayName)
                                    .foregroundStyle(.primary)
                                Text("\(host.hostname):\(host.port)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let note = host.addressClass.carBrowserNote {
                                    Text(note)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { session.hosts[$0] }
                        doomed.forEach(session.delete)
                    }
                }
                if let lastError = session.lastError {
                    Section {
                        Text(lastError)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Mac Mirror")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Car browser") { showingTesla = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add") { showingEditor = true }
                }
            }
            .sheet(isPresented: $showingEditor) {
                HostEditor(session: session)
            }
            .sheet(isPresented: $showingTesla) {
                TeslaHelp()
            }
            .overlay {
                if session.phase == .connecting {
                    ProgressView("Connecting")
                        .padding()
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }
}

private struct HostEditor: View {
    @ObservedObject var session: SessionController
    @Environment(\.dismiss) private var dismiss
    @State private var displayName = ""
    @State private var hostname = ""
    @State private var port = "5900"
    @State private var username = ""
    @State private var password = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $displayName)
                TextField("Host name", text: $hostname)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Port", text: $port)
                    .keyboardType(.numberPad)
                TextField("Mac account", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Screen Sharing password", text: $password)
                if let note = HostAddress.classify(hostname).carBrowserNote, !hostname.isEmpty {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let errorText {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .navigationTitle("Add Mac")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
        }
    }

    private func save() {
        guard !password.isEmpty else {
            errorText = "Enter the Screen Sharing password. It is stored in the Keychain, not in the host list."
            return
        }
        let parsedPort = UInt16(port) ?? 5900
        do {
            try session.save(
                displayName: displayName,
                hostname: hostname,
                port: parsedPort,
                username: username,
                password: password
            )
            dismiss()
        } catch {
            errorText = "Could not save that Mac. Check the host name. The password stays in the Keychain."
        }
    }
}

private struct TeslaHelp: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("The car browser is the interactive fallback. It is parked-only, and it needs a DNS name rather than a private LAN address.")
                    Text("On the Mac, run scripts/tesla-websockify.sh with the Mac's Screen Sharing host, then publish that local port with a tailnet HTTPS address. Open that HTTPS address in the car browser. The page is tesla/web/index.html and it includes an on-screen keyboard because the car's keyboard does not type into the remote desktop.")
                    Text("Keep this phone in Glass mode. The trackpad and keyboard here are the input the car screen does not provide. Both use the same session when you are also connected from the phone.")
                    Text("noVNC is not vendored. scripts/fetch-novnc.sh downloads a pinned release into tesla/web/vendor, which is gitignored.")
                }
                .font(.body)
                .padding()
            }
            .navigationTitle("Car browser")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
