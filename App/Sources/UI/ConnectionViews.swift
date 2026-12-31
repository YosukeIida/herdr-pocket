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
    @State private var machine: MachineConfig
    let isFirstRun: Bool
    @State private var password = ""
    @State private var portText: String
    @State private var copied: String?

    init(machine: MachineConfig, isFirstRun: Bool = false) {
        _machine = State(initialValue: machine)
        _portText = State(initialValue: String(machine.port))
        self.isFirstRun = isFirstRun
    }

    var body: some View {
        let invalidPort = MachineConfig.parsePort(portText) == nil
        VStack(alignment: .leading, spacing: 0) {
            if machine.host.isEmpty { PairingCard() }
            SectionLabel(title: "Machine")
            SheetCard {
                field("Name", text: $machine.label, prompt: "my-box")
                SheetDivider()
                field("Host", text: $machine.host, prompt: "100.x.y.z or my-box.local", keyboard: .URL)
                SheetDivider()
                field("Port", text: $portText, prompt: "22", keyboard: .numberPad)
                if invalidPort {
                    Text("Enter a whole number from 1 to 65535, or leave blank for 22.")
                        .font(HF.ui(14)).foregroundStyle(HC.blocked)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 20).padding(.bottom, 12)
                }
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
                        SecureField("Stored in the Keychain", text: $password, prompt: HC.placeholder("Stored in the Keychain"))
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
            .disabled(invalidPort || machine.host.trimmingCharacters(in: .whitespaces).isEmpty || machine.user.isEmpty)
            .padding(.top, 22)
        }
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
        guard let port = MachineConfig.parsePort(portText) else { return }
        var m = machine
        m.host = m.host.trimmingCharacters(in: .whitespaces)
        m.user = m.user.trimmingCharacters(in: .whitespaces)
        if m.label.trimmingCharacters(in: .whitespaces).isEmpty { m.label = m.host }
        m.port = port
        dismiss()
        store.saveMachine(m, password: m.usePassword && !password.isEmpty ? password : nil)
        store.connect(to: m)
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
            TextField(prompt, text: text, prompt: HC.placeholder(prompt))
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
        ScrollView {
            VStack(spacing: 22) {
                Image("HerdrMark").resizable().frame(width: 54, height: 54).clipShape(.rect(cornerRadius: 13))
                VStack(spacing: 6) {
                    Text("Connecting to \(store.machineTitle)")
                        .font(HF.ui(20, .semibold)).foregroundStyle(HC.fg)
                    if let m = store.activeMachine {
                        Text(verbatim: "\(m.user)@\(m.host):\(m.port)").font(HF.mono(14)).foregroundStyle(HC.muted)
                    }
                }
                .multilineTextAlignment(.center)
                SheetCard {
                    ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, step in
                        if i > 0 { SheetDivider() }
                        HStack(spacing: 12) {
                            stepMark(i)
                            Text(step).foregroundStyle(i <= currentIndex ? HC.fg : HC.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .sheetRow()
                    }
                    if currentIndex < 0, case .connecting(let s) = store.phase {
                        SheetDivider()
                        HStack(spacing: 12) {
                            Spinner(color: HC.working, size: 18)
                            Text(s).foregroundStyle(HC.fg)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .sheetRow()
                    }
                }
                Button("Cancel") { store.disconnect() }
                    .buttonStyle(.glass)
            }
            .font(HF.ui(17, .medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .background(HC.canvas)
    }

    private var currentIndex: Int {
        if store.phase == .connected { return Self.steps.count }
        return store.connectStep
    }

    @ViewBuilder private func stepMark(_ i: Int) -> some View {
        if i < currentIndex {
            Image(systemName: "checkmark").foregroundStyle(HC.accent).font(.system(size: 18, weight: .semibold))
                .frame(width: 18)
        } else if i == currentIndex {
            Spinner(color: HC.working, size: 18)
        } else {
            Circle().strokeBorder(HC.idle, lineWidth: 1.5).frame(width: 10, height: 10).frame(width: 18)
        }
    }
}

// MARK: Failure

struct FailureView: View {
    @Environment(AppStore.self) private var store
    @Binding var editing: MachineConfig?
    @State private var confirmForget = false

    private var title: String {
        if store.hostKeyMismatch { return "\(store.machineTitle)'s host key changed" }
        if store.unknownHostKey != nil { return "Check \(store.machineTitle)'s host key" }
        return store.phase == .idle ? "Not connected to \(store.machineTitle)" : "Couldn't reach \(store.machineTitle)"
    }

    var body: some View {
        let needsHostKeyReview = store.hostKeyMismatch || store.unknownHostKey != nil
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: needsHostKeyReview ? "key" : "bolt.horizontal.circle")
                    .font(.system(size: 44, weight: .light)).foregroundStyle(HC.blocked)
                    .padding(.top, 60)
                Text(title)
                    .font(HF.ui(20, .semibold)).foregroundStyle(HC.fg)
                    .multilineTextAlignment(.center)
                if case .failed(let msg) = store.phase {
                    Text(msg).font(HF.ui(14)).foregroundStyle(HC.muted).multilineTextAlignment(.center)
                }
                if let m = store.activeMachine {
                    Text(verbatim: "\(m.user)@\(m.host):\(m.port)").font(HF.mono(14)).foregroundStyle(HC.muted)
                }
                if let key = store.unknownHostKey {
                    SheetCard {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("New host key").font(HF.ui(17, .medium))
                            Text(key.fingerprint)
                                .font(HF.mono(14))
                                .textSelection(.enabled)
                                .accessibilityIdentifier("hostKeyFingerprint")
                            Text("On \(key.host), compare it with: \(key.checkCommand)")
                                .font(HF.ui(14)).foregroundStyle(HC.muted)
                        }
                        .foregroundStyle(HC.fg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .sheetRow(hasSubtitle: true)
                        SheetDivider()
                        Button { store.trustHostKey(key) } label: {
                            Label("Trust and connect", systemImage: "checkmark.shield")
                        }
                        .buttonStyle(HerdrProminentButtonStyle())
                        .font(HF.ui(17, .medium))
                        .sheetRow()
                    }
                }
                if !store.diagnostics.isEmpty {
                    SheetCard {
                        Text("Diagnostics").font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .sheetRow()
                        SheetDivider()
                        ScrollView {
                            Text(store.diagnostics)
                                .font(HF.mono(14)).foregroundStyle(HC.muted)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .sheetRow()
                        }
                        .frame(maxHeight: 220)
                    }
                }
                VStack(spacing: 12) {
                    let retry = Button { store.reconnect() } label: {
                        Label(store.phase == .idle ? "Connect" : "Retry", systemImage: "arrow.clockwise")
                    }
                    if needsHostKeyReview {
                        retry.buttonStyle(.glass)
                    } else {
                        retry.buttonStyle(HerdrProminentButtonStyle())
                    }
                    Button { editing = store.activeMachine ?? MachineConfig() } label: { Label("Edit machine", systemImage: "server.rack") }
                        .buttonStyle(.glass)
                }
                .font(HF.ui(17, .medium))
                .controlSize(.large)
                if store.hostKeyMismatch, let m = store.activeMachine {
                    Button(role: .destructive) { confirmForget = true } label: {
                        Label("Forget host key", systemImage: "key.slash").foregroundStyle(HC.blocked)
                    }
                    .buttonStyle(.glass)
                    .font(HF.ui(17, .medium))
                    .padding(.top, 24)
                    .confirmationDialog("Forget \(m.host)'s host key?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Forget and reconnect", role: .destructive) {
                            store.forgetHostKey(m)
                            store.reconnect()
                        }
                    } message: {
                        Text("Pinned: \(store.hostKeyFingerprint(m) ?? "none"). Only do this if \(m.host) was reinstalled; you will be asked to approve the key it presents next.")
                    }
                }
                if !needsHostKeyReview {
                    Text("Check that the host is reachable (e.g. Tailscale is on), the key is in authorized_keys, and herdr-core is installed in ~/.local/bin.")
                        .font(HF.ui(14)).foregroundStyle(HC.muted).multilineTextAlignment(.center)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(HC.canvas)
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
                TextField("or paste herdr-pair:…", text: $code, prompt: HC.placeholder("or paste herdr-pair:…"))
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
