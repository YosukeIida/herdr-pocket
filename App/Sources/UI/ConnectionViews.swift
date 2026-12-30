import SwiftUI
import HerdrKit
import VisionKit

// MARK: Onboarding

struct OnboardingView: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    VStack(spacing: 12) {
                        Image("HerdrMark").resizable().frame(width: 64, height: 64)
                            .clipShape(.rect(cornerRadius: 15))
                        Text("Herdr Pocket").font(HF.ui(30, .semibold, relativeTo: .largeTitle)).foregroundStyle(HC.fg)
                        Text("Your agents and terminals, from your pocket.\nConnect to a machine running herdr-core.")
                            .font(HF.ui(14)).foregroundStyle(HC.muted).multilineTextAlignment(.center)
                    }
                    .padding(.top, 24)

                    MachineForm(machine: store.machines.first ?? MachineConfig(), isFirstRun: true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(HC.canvas)
        }
    }
}

/// Add / edit a machine. Shows the app's public key with a copyable install line.
struct MachineForm: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var machine: MachineConfig
    var isFirstRun = false
    @State private var password = ""
    @State private var portText = ""
    @State private var copied: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if machine.host.isEmpty { PairingCard() }
            SectionLabel(title: "Machine")
            SheetCard {
                field("Name", text: $machine.label, prompt: "my-box")
                SheetDivider()
                field("Host", text: $machine.host, prompt: "100.x.y.z or my-box.local", keyboard: .URL)
                SheetDivider()
                field("Port", text: $portText, prompt: "22", keyboard: .numberPad)
                SheetDivider()
                field("User", text: $machine.user, prompt: "username")
                SheetDivider()
                Toggle(isOn: $machine.usePassword.animation(.smooth)) {
                    Text("Use a password").font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                }
                .sheetRow()
                if machine.usePassword {
                    SheetDivider()
                    fieldRow("Password") {
                        SecureField("Stored in the Keychain", text: $password)
                            .textContentType(.password)
                    }
                }
            }

            if !machine.usePassword { keySection }

            Button(action: connect) {
                Text(isFirstRun ? "Connect" : "Save and connect")
                    .font(HF.ui(17, .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(HerdrProminentButtonStyle())
            .controlSize(.large)
            .disabled(machine.host.trimmingCharacters(in: .whitespaces).isEmpty || machine.user.isEmpty)
            .padding(.top, 22)
        }
        .onAppear { portText = String(machine.port) }
    }

    @ViewBuilder private var keySection: some View {
        let key = store.publicKeyLine(for: machine.id)
        SectionLabel(title: "This device's key")
        SheetCard {
            VStack(alignment: .leading, spacing: 8) {
                if store.isPaired(machine.id) {
                    Text("Paired with a code: this machine has its own key, so importing or regenerating the app key doesn't change it.")
                }
                Text("Add this line to ~/.ssh/authorized_keys on \(machine.label.isEmpty ? "the machine" : machine.label):")
                Text(key.isEmpty ? "Generating key…" : key)
                    .font(HF.mono(14)).foregroundStyle(HC.fg)
                    .textSelection(.enabled)
            }
            .font(HF.ui(14)).foregroundStyle(HC.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheetRow(hasSubtitle: true)
            SheetDivider()
            Button { copy(key, as: "key") } label: {
                SheetRowLabel(title: copied == "key" ? "Copied" : "Copy key",
                              symbol: copied == "key" ? "checkmark" : "doc.on.doc", accessory: .none)
            }
            .disabled(key.isEmpty)
            SheetDivider()
            ShareLink(item: key) {
                SheetRowLabel(title: "Share key", symbol: "square.and.arrow.up", accessory: .none)
            }
            .disabled(key.isEmpty)
            SheetDivider()
            VStack(alignment: .leading, spacing: 8) {
                Text("The command appends the key with the right permissions:").font(HF.ui(14))
                Text(installLine(key.isEmpty ? "ssh-ed25519 AAAA… herdr-ios" : key))
                    .font(HF.mono(14)).textSelection(.enabled)
            }
            .foregroundStyle(HC.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .sheetRow(hasSubtitle: true)
            SheetDivider()
            Button { copy(installLine(key), as: "line") } label: {
                SheetRowLabel(title: copied == "line" ? "Copied" : "Copy command",
                              symbol: copied == "line" ? "checkmark" : "terminal", accessory: .none)
            }
            .disabled(key.isEmpty)
        }
        .buttonStyle(.plain)
    }

    private func installLine(_ key: String) -> String {
        "mkdir -p ~/.ssh && chmod 700 ~/.ssh && echo '\(key)' >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
    }

    private func copy(_ s: String, as tag: String) {
        UIPasteboard.general.string = s
        withAnimation { copied = tag }
        Task { try? await Task.sleep(for: .seconds(2)); withAnimation { if copied == tag { copied = nil } } }
    }

    private func connect() {
        var m = machine
        m.host = m.host.trimmingCharacters(in: .whitespaces)
        m.user = m.user.trimmingCharacters(in: .whitespaces)
        if m.label.trimmingCharacters(in: .whitespaces).isEmpty { m.label = m.host }
        m.port = Int(portText) ?? 22
        store.saveMachine(m, password: m.usePassword && !password.isEmpty ? password : nil)
        store.connect(to: m)
        dismiss()
    }

    private func fieldRow(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(HF.ui(17, .medium))
            content().font(HF.ui(17))
        }
        .foregroundStyle(HC.fg)
        .sheetRow(hasSubtitle: true)
    }

    private func field(_ label: String, text: Binding<String>, prompt: String, keyboard: UIKeyboardType = .default) -> some View {
        fieldRow(label) {
            TextField(prompt, text: text)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }
}

// MARK: Connecting

struct ConnectingView: View {
    @Environment(AppStore.self) private var store

    private static let steps = ["Opening SSH", "Starting herdr-core", "Subscribing to events", "Reading the layout"]

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            Image("HerdrMark").resizable().frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 13))
            VStack(spacing: 6) {
                Text("Connecting to \(store.machineTitle)")
                    .font(HF.ui(19, .semibold)).foregroundStyle(HC.fg)
                if let m = store.activeMachine {
                    Text(verbatim: "\(m.user)@\(m.host):\(m.port)").font(HF.mono(12.5)).foregroundStyle(HC.dim)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, step in
                    HStack(spacing: 12) {
                        stepMark(i)
                        Text(step).font(HF.ui(15)).foregroundStyle(i <= currentIndex ? HC.fg : HC.dim)
                    }
                }
                if currentIndex < 0, case .connecting(let s) = store.phase {
                    HStack(spacing: 12) { Spinner(color: HC.working, size: 14); Text(s).font(HF.ui(15)).foregroundStyle(HC.fg) }
                }
            }
            .padding(18)
            .frame(maxWidth: 320, alignment: .leading)
            .herdrCard()
            Spacer()
            Button("Cancel") { store.disconnect() }
                .buttonStyle(.glass)
                .font(HF.ui(15, .medium))
                .padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }

    private var currentIndex: Int {
        if store.phase == .connected { return Self.steps.count }
        return store.connectStep
    }

    @ViewBuilder private func stepMark(_ i: Int) -> some View {
        if i < currentIndex {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(HC.connected).font(.system(size: 15))
                .frame(width: 16)
        } else if i == currentIndex {
            Spinner(color: HC.working, size: 14).frame(width: 16)
        } else {
            Circle().strokeBorder(HC.idle, lineWidth: 1.5).frame(width: 10, height: 10).frame(width: 16)
        }
    }
}

// MARK: Failure

struct FailureView: View {
    @Environment(AppStore.self) private var store
    @State private var editing = false
    @State private var confirmForget = false

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "bolt.horizontal.circle")
                    .font(.system(size: 44, weight: .light)).foregroundStyle(HC.blocked)
                    .padding(.top, 60)
                Text(store.unknownHostKey != nil ? "Check \(store.machineTitle)'s host key" : store.phase == .idle ? "Not connected to \(store.machineTitle)" : "Couldn't reach \(store.machineTitle)")
                    .font(HF.ui(20, .semibold)).foregroundStyle(HC.fg)
                    .multilineTextAlignment(.center)
                if case .failed(let msg) = store.phase {
                    Text(msg).font(HF.ui(15)).foregroundStyle(HC.muted).multilineTextAlignment(.center)
                }
                if let m = store.activeMachine {
                    Text(verbatim: "\(m.user)@\(m.host):\(m.port)").font(HF.mono(12.5)).foregroundStyle(HC.dim)
                }
                if !store.diagnostics.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Diagnostics").herdrSectionHeader()
                        ScrollView {
                            Text(store.diagnostics)
                                .font(HF.mono(11.5)).foregroundStyle(HC.muted)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 220)
                    }
                    .padding(14)
                    .herdrCard()
                }
                GlassEffectContainer {
                    HStack(spacing: 12) {
                        Button { editing = true } label: { Label("Edit machine", systemImage: "server.rack") }
                            .buttonStyle(.glass)
                        Button { store.reconnect() } label: {
                            Label(store.phase == .idle ? "Connect" : "Retry", systemImage: "arrow.clockwise").padding(.horizontal, 8)
                        }
                        .buttonStyle(HerdrProminentButtonStyle())
                    }
                    .font(HF.ui(15.5, .semibold))
                    .controlSize(.large)
                }
                .padding(.top, 6)
                if let key = store.unknownHostKey {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("New host key").font(HF.ui(15, .semibold))
                        Text(key.fingerprint)
                            .font(HF.mono(12.5))
                            .textSelection(.enabled)
                            .accessibilityIdentifier("hostKeyFingerprint")
                        Text("On \(key.host), compare it with: \(key.checkCommand)")
                            .font(HF.ui(13)).foregroundStyle(HC.muted)
                        Button { store.trustHostKey(key) } label: {
                            Label("Trust and connect", systemImage: "checkmark.shield")
                        }
                        .buttonStyle(HerdrProminentButtonStyle())
                        .font(HF.ui(15, .medium))
                    }
                    .padding(14)
                    .herdrCard()
                }
                if store.hostKeyMismatch, let m = store.activeMachine {
                    Button(role: .destructive) { confirmForget = true } label: {
                        Label("Forget host key", systemImage: "key.slash")
                    }
                    .buttonStyle(.glass)
                    .font(HF.ui(15, .medium))
                    .confirmationDialog("Forget \(m.host)'s host key?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Forget and reconnect", role: .destructive) {
                            store.forgetHostKey(m)
                            store.reconnect()
                        }
                    } message: {
                        Text("Pinned: \(store.hostKeyFingerprint(m) ?? "none"). Only do this if \(m.host) was reinstalled; you will be asked to approve the key it presents next.")
                    }
                }
                Text("Check that the host is reachable (e.g. Tailscale is on), the key is in authorized_keys, and herdr-core is installed in ~/.local/bin.")
                    .font(HF.ui(13)).foregroundStyle(HC.dim).multilineTextAlignment(.center)
                    .padding(.top, 6)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .sheet(isPresented: $editing) {
            SheetFrame(title: "Machine", close: SheetClose(label: "Cancel")) {
                ScrollView { MachineForm(machine: store.activeMachine ?? MachineConfig()).padding(18) }
            }
            .presentationDetents([.large])
        }
    }
}

// MARK: Pairing

/// Adds a machine from the code `scripts/pair.sh` shows on it: scanned with the camera, or pasted.
struct PairingCard: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var scanning = false
    @State private var code = ""
    @State private var error: String?

    var body: some View {
        SectionLabel(title: "Pair with a code")
        SheetCard {
            Text("On the machine, run scripts/pair.sh from herdr-pocket. It authorizes a key for herdr-core only and shows a QR code.")
                .font(HF.ui(14)).foregroundStyle(HC.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .sheetRow()
            if PairingScanner.available {
                SheetDivider()
                Button { scanning = true } label: {
                    SheetRowLabel(title: "Scan pairing code", symbol: "qrcode.viewfinder", accessory: .none)
                }
                .buttonStyle(.plain)
            }
            SheetDivider()
            HStack(spacing: 10) {
                TextField("or paste herdr-pair:…", text: $code)
                    .font(HF.mono(14)).foregroundStyle(HC.fg)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("pairingCode")
                Button("Pair") { use(code) }.buttonStyle(.glass).disabled(code.isEmpty)
                    .font(HF.ui(17, .medium)).fixedSize()
            }
            .sheetRow()
            if let error {
                SheetDivider()
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(HF.ui(14)).foregroundStyle(HC.blocked)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .sheetRow()
            }
        }
        .fullScreenCover(isPresented: $scanning) {
            PairingScanner { text in scanning = false; use(text) }
                .ignoresSafeArea()
                .overlay(alignment: .topTrailing) {
                    Button("Cancel", systemImage: "xmark") { scanning = false }.buttonStyle(.glass).padding(20)
                }
        }
    }

    private func use(_ text: String) {
        do {
            try store.pair(PairingOffer.decode(text))
            error = nil
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}



/// The camera, reporting the first QR code it reads.
struct PairingScanner: UIViewControllerRepresentable {
    var onCode: (String) -> Void

    static var available: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .accurate,
                                           isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let b) in items {
                guard !done, let s = b.payloadStringValue, s.hasPrefix(PairingOffer.prefix) else { continue }
                done = true
                scanner.stopScanning()
                onCode(s)
            }
        }
    }
}
