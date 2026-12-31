import SwiftUI
import UniformTypeIdentifiers
import HerdrKit

/// Settings → Notifications: permission, this phone's registration, and the
/// notifier on the box (install with your APNs key, test, status).
struct NotificationSection: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var push = Push.shared
    @State private var notifier: NotifierState = .unknown
    @State private var showSetup = false
    @State private var testing = false
    @State private var updating = false
    @State private var outdated = false

    enum NotifierState: Equatable { case unknown, failed, notInstalled, noKey, stopped, running }

    var body: some View {
        SheetSection(title: "Notifications", footer: "\(store.machineTitle) sends the notifications: it pushes to Apple directly when an agent needs you or finishes, so they arrive even when Herdr is closed.") {
            row("Permission", value: permissionText, ok: push.authorization == .authorized)
            row("This phone", value: push.registered(on: store.activeMachine) ? "Registered on \(store.machineTitle)" : (push.token == nil ? "No push token yet" : "Not registered"),
                ok: push.registered(on: store.activeMachine))
            row("Notifier on \(store.machineTitle)", value: notifierText, ok: notifier == .running)
            if notifier == .failed {
                Button("Retry notifier check") { Task { await refresh() } }
            }
            if push.authorization == .denied {
                Button("Allow in iOS Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                }
            } else if push.authorization == .notDetermined {
                Button("Allow notifications") { Task { await push.requestIfNeeded(); await push.upload(to: store) } }
            }
            if outdated {
                Button("Update notifier on \(store.machineTitle)") {
                    updating = true
                    Task {
                        defer { updating = false }
                        do {
                            try await store.connectedClient().installNotifier()
                            await refresh()
                            store.toast("Notifier updated", level: "success")
                        } catch {
                            store.toast("Update failed", body: error.localizedDescription, level: "error")
                        }
                    }
                }
                .disabled(updating || store.phase != .connected)
            }
            Button(notifier == .running ? "Reinstall on \(store.machineTitle)…" : "Set up on \(store.machineTitle)…") { showSetup = true }
                .disabled(updating || store.phase != .connected)
                .sheet(isPresented: $showSetup, onDismiss: { Task { await refresh() } }) { NotifierSetup() }
            if notifier == .running {
                Button { test() } label: {
                    HStack { Text("Send a test notification"); if testing { Spacer(); ProgressView() } }
                }
                .disabled(testing || !push.registered(on: store.activeMachine))
            }
        }
        .task(id: store.phase) {
            outdated = false
            notifier = .unknown
            await push.refreshAuthorization()
            if store.phase == .connected { await push.upload(to: store); await refresh() }
        }
    }

    private var permissionText: String {
        switch push.authorization {
        case .authorized, .provisional, .ephemeral: "Allowed"
        case .denied: "Off"
        default: "Not asked"
        }
    }

    private var notifierText: String {
        switch notifier {
        case .unknown: store.phase == .connected ? "Checking…" : "Not connected"
        case .failed: "Check failed"
        case .notInstalled: "Not set up"
        case .noKey: "Needs an APNs key"
        case .stopped: "Installed, not running"
        case .running: "Running"
        }
    }

    private func row(_ title: String, value: String, ok: Bool) -> some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
        return layout {
            Text(title).font(HF.ui(17, .medium)).foregroundStyle(HC.fg)
            if !stacked { Spacer() }
            Text(value).font(HF.ui(14)).foregroundStyle(ok ? HC.done : HC.muted)
                .multilineTextAlignment(stacked ? .leading : .trailing)
        }
    }

    private func refresh() async {
        guard !Task.isCancelled, store.phase == .connected else { return }
        notifier = .unknown
        outdated = false
        let script = #"""
        d="$HOME/.config/herdr-ios"
        [ -f "$d/herdr-notify.py" ] || { echo none; exit 0; }
        [ -f "$d/apns.json" ] || { echo nokey; exit 0; }
        if systemctl --user is-active --quiet herdr-notify 2>/dev/null || pgrep -f '[h]erdr-notify.py$' >/dev/null; then echo running; else echo stopped; fi
        grep '^NOTIFIER_VERSION = ' "$d/herdr-notify.py" || :
        """#
        let result = try? await store.exec(argv: ["sh", "-c", script], cwd: nil, on: nil, timeout: 10, input: nil)
        guard !Task.isCancelled, store.phase == .connected else { return }
        guard let r = result, r.code == 0 else { notifier = .failed; return }
        let status = String(decoding: r.stdout, as: UTF8.self)
        func version(_ text: String) -> Int {
            guard let match = text.firstMatch(of: /NOTIFIER_VERSION = ([0-9]+)/) else { return 0 }
            return Int(match.1) ?? 0
        }
        switch status.split(separator: "\n").first {
        case "running": notifier = .running
        case "stopped": notifier = .stopped
        case "nokey": notifier = .noKey
        case "none": notifier = .notInstalled
        default: notifier = .failed
        }
        if let url = Bundle.main.url(forResource: "herdr-notify", withExtension: "py"),
           let bundled = try? String(contentsOf: url, encoding: .utf8) {
            outdated = (notifier == .running || notifier == .stopped) && version(status) < version(bundled)
        }
    }

    private func test() {
        testing = true
        Task {
            await push.upload(to: store)
            let r = try? await store.exec(argv: ["sh", "-c", #"python3 "$HOME/.config/herdr-ios/herdr-notify.py" --test"#], cwd: nil, on: nil, timeout: 30, input: nil)
            testing = false
            if r?.code == 0 {
                store.toast("Test sent", body: "It should arrive in a few seconds. Lock the phone to see it as a notification.", level: "success")
            } else {
                let err = r.map { String(decoding: $0.stderr + $0.stdout, as: UTF8.self) } ?? "Not connected"
                store.toast("Test failed", body: String(err.suffix(200)), level: "error")
            }
        }
    }
}

/// Installs herdr-notify on the box with the person's APNs key.
private struct NotifierSetup: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var keyID = APNsKeyID()
    @State private var teamID = Push.shared.teamID ?? ""
    @State private var keyPEM: String?
    @State private var keyName: String?
    @State private var picking = false
    @State private var step: String?
    @State private var error: String?

    var body: some View {
        SheetFrame(title: "Notifications", close: SheetClose(label: "Cancel")) {
            Form {
                SheetSection(title: "APNs key", footer: "Create one at developer.apple.com → Certificates, IDs & Profiles → Keys, with Apple Push Notifications service enabled. It's stored only on \(store.machineTitle) (~/.config/herdr-ios, readable by you alone).") {
                    Button { picking = true } label: {
                        HStack {
                            Label(keyName ?? "Choose AuthKey_….p8", systemImage: "key")
                            Spacer()
                            if keyPEM != nil { Image(systemName: "checkmark").font(.system(size: 18, weight: .semibold)).foregroundStyle(HC.accent) }
                        }
                    }
                    TextField("Key ID", text: $keyID.value, prompt: HC.placeholder("Key ID"))
                        .foregroundStyle(HC.fg)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(HF.mono(17, .medium))
                    TextField("Team ID", text: $teamID, prompt: HC.placeholder("Team ID"))
                        .foregroundStyle(HC.fg)
                        .textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .font(HF.mono(17, .medium))
                }
                SheetSection(footer: "Copies herdr-notify (a short Python script) to \(store.machineTitle), runs it as a service (launchd on macOS, systemd on Linux), and sends a test notification.") {
                    Button { install() } label: {
                        HStack {
                            Text("Install on \(store.machineTitle)")
                            if let step { Spacer(); Text(step).font(HF.ui(14)).foregroundStyle(HC.muted); ProgressView() }
                        }
                    }
                    .disabled(!canInstall)
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(HC.blocked).font(HF.ui(14))
                    }
                }
            }
            .sheetForm()
            .fileImporter(isPresented: $picking, allowedContentTypes: [UTType(filenameExtension: "p8") ?? .data, .data]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let text = try? String(contentsOf: url, encoding: .utf8), text.contains("BEGIN PRIVATE KEY") else {
                    error = "That file isn't an APNs .p8 key."; return
                }
                keyPEM = text; keyName = url.lastPathComponent; error = nil
                keyID.select(url.lastPathComponent)
            }
        }
    }

    private var canInstall: Bool {
        step == nil && keyPEM != nil && keyID.value.count == 10 && teamID.count == 10 && store.phase == .connected
    }

    private func install() {
        guard let keyPEM else { return }
        error = nil
        let apns: [String: Any] = ["key_id": keyID.value, "team_id": teamID, "bundle_id": Bundle.main.bundleIdentifier ?? "",
                                   "key_path": "~/.config/herdr-ios/AuthKey.p8"]
        Task {
            do {
                let client = try store.connectedClient()
                step = "Key"
                try await client.put("AuthKey.p8", Data(keyPEM.utf8), mode: "600")
                step = "Config"
                try await client.put("apns.json", try JSONSerialization.data(withJSONObject: apns, options: [.prettyPrinted, .sortedKeys]), mode: "600")
                step = "Service"
                try await client.installNotifier()
                step = "Test"
                await Push.shared.upload(to: store)
                try await client.sh(#"python3 "$HOME/.config/herdr-ios/herdr-notify.py" --test"#)
                step = nil
                store.toast("Notifications are on", body: "A test notification is on its way.", level: "success")
                dismiss()
            } catch {
                self.error = "\(step ?? "Install") failed: \(error.localizedDescription)"
                step = nil
            }
        }
    }
}

private extension HerdrClient {
    func installNotifier() async throws {
        guard let script = Bundle.main.url(forResource: "herdr-notify", withExtension: "py"),
              let service = Bundle.main.url(forResource: "install-service", withExtension: "sh") else {
            throw HerdrError(message: "The notifier script is missing from the app.")
        }
        try await put("herdr-notify.py", Data(contentsOf: script), mode: "755")
        try await sh("sh -s", input: Data(contentsOf: service))
    }

    func put(_ name: String, _ data: Data, mode: String) async throws {
        try await sh(#"d="$HOME/.config/herdr-ios"; mkdir -p "$d" && chmod 700 "$d" && cat > "$d/$1" && chmod "$2" "$d/$1""#, args: [name, mode], input: data)
    }

    func sh(_ script: String, args: [String] = [], input: Data? = nil) async throws {
        let r = try await exec(argv: ["sh", "-c", script, "sh"] + args, timeout: 30, input: input)
        guard r.code == 0 else {
            let msg = String(decoding: r.stderr + r.stdout, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            throw HerdrError(message: msg.isEmpty ? "exit \(r.code.map(String.init) ?? "signal")" : String(msg.suffix(300)))
        }
    }
}
