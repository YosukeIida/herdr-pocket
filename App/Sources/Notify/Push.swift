import SwiftUI
import UserNotifications
import HerdrKit

/// Push notifications. The box sends them (herdr-notify, a small script the
/// app installs there): iOS closes our SSH connection in the background, so
/// only the box can see an agent start waiting. This side asks permission,
/// gets the device token, hands it to the box over the open connection, and
/// opens the agent when a notification is tapped.
@MainActor @Observable
final class Push {
    static let shared = Push()

    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    private(set) var token: String?
    @ObservationIgnored private var registrations: [String: Task<Bool, Never>] = [:]
    private var registeredMachine: UUID?
    private var registeredToken: String?

    /// One stable id per install names this phone's file on the box.
    let deviceID: String = {
        if let id = UserDefaults.standard.string(forKey: "push.deviceID") { return id }
        let id = UUID().uuidString.lowercased()
        UserDefaults.standard.set(id, forKey: "push.deviceID")
        return id
    }()

    /// "sandbox" for development-signed builds and the simulator, else "production"
    /// (from the embedded provisioning profile's aps-environment; App Store and
    /// TestFlight builds may ship without a profile).
    let environment: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let start = raw.range(of: Data("<?xml".utf8)), let end = raw.range(of: Data("</plist>".utf8)),
              let plist = try? PropertyListSerialization.propertyList(from: raw[start.lowerBound..<end.upperBound], format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any]
        else {
            #if targetEnvironment(simulator)
            return "sandbox"
            #else
            return "production"
            #endif
        }
        return (ent["aps-environment"] as? String) == "production" ? "production" : "sandbox"
    }()

    /// The signing team, to prefill the APNs setup.
    let teamID: String? = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url),
              let start = raw.range(of: Data("<?xml".utf8)), let end = raw.range(of: Data("</plist>".utf8)),
              let plist = try? PropertyListSerialization.propertyList(from: raw[start.lowerBound..<end.upperBound], format: nil) as? [String: Any]
        else { return nil }
        return (plist["TeamIdentifier"] as? [String])?.first
    }()

    func refreshAuthorization() async {
        authorization = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// Ask once (after the first good connection), then register for a token.
    func requestIfNeeded() async {
        await refreshAuthorization()
        if authorization == .notDetermined {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorization()
        }
        if authorization == .authorized || authorization == .provisional || authorization == .ephemeral {
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func didRegister(_ deviceToken: Data) {
        token = deviceToken.map { String(format: "%02x", $0) }.joined()
    }

    /// Writes this phone's token to the box (~/.config/herdr-ios/devices/<id>.json).
    func upload(to store: AppStore) async {
        guard !AppStore.isDemoMode, let id = store.activeMachineID else { return }
        await refreshAuthorization()
        guard let core = store.hello?.coreID else { return }
        while let pending = registrations[core] { _ = await pending.value }
        guard [.authorized, .provisional, .ephemeral].contains(authorization),
              let token, store.phase == .connected, let machine = store.activeMachine,
              machine.id == id, store.hello?.coreID == core,
              let client = try? store.connectedClient() else { return }
        let body = ["token": token, "env": environment, "name": UIDevice.current.name,
                    "bundle": Bundle.main.bundleIdentifier ?? ""]
        guard let json = try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]) else { return }
        let script = #"""
        set -eu
        umask 077
        d="$HOME/.config/herdr-ios/devices"
        mkdir -p "$d"
        file="$d/$1.json"
        tmp=
        trap 'rm -f "$tmp"' EXIT
        trap 'exit 129' HUP
        trap 'exit 130' INT
        trap 'exit 143' TERM
        tmp=$(mktemp "$d/.registration.XXXXXX")
        IFS= read -r registration || test -n "$registration"
        printf '%s' "$registration" > "$tmp"
        cmp -s "$tmp" "$file" || mv -f "$tmp" "$file"
        """#
        let result = await updateRegistration(core, client: client, script: script, input: json)
        guard store.activeMachine == machine else { return }
        registeredMachine = result ? id : nil
        registeredToken = token
    }

    func unregister(_ machine: MachineConfig, from store: AppStore, using client: HerdrClient) async throws {
        let core = try await client.connect().coreID
        guard machine.coreID == nil || core == machine.coreID else { throw HerdrError.lost }
        while let pending = registrations[core] { _ = await pending.value }
        if store.machines.contains(where: {
            (!core.isEmpty && $0.coreID == core) ||
            ($0.host, $0.port, $0.user) == (machine.host, machine.port, machine.user)
        }) { return }
        let script = #"rm -f "$HOME/.config/herdr-ios/devices/$1.json""#
        guard await updateRegistration(core, client: client, script: script, input: nil) else {
            throw HerdrError(message: "Could not remove registration")
        }
    }

    private func updateRegistration(_ core: String, client: HerdrClient, script: String, input: Data?) async -> Bool {
        let task = Task {
            defer { registrations[core] = nil }
            let result = try? await client.exec(argv: ["sh", "-c", script, "sh", deviceID],
                                                timeout: input == nil ? 8 : 15, input: input)
            return result?.code == 0
        }
        registrations[core] = task
        return await task.value
    }

    func registered(on machine: MachineConfig?) -> Bool {
        registeredMachine != nil && registeredMachine == machine?.id && token == registeredToken
    }
}

/// Registers for pushes and routes taps to the agent they're about.
final class HerdrAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor private static weak var store: AppStore?
    @MainActor private static var launchTarget: PushTarget?

    @MainActor static func attach(_ store: AppStore) {
        self.store = store
        if let target = launchTarget {
            launchTarget = nil
            store.receive(target)
        }
    }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in
            Push.shared.didRegister(deviceToken)
            if let store = Self.store { await Push.shared.upload(to: store) }
        }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("push registration failed: \(error)")
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let sender = PushTarget(userInfo: notification.request.content.userInfo)?.coreID
        return await MainActor.run {
            let store = Self.store
            let connected = store?.phase == .connected ? store?.hello?.coreID : nil
            return PushTarget.shouldShowBanner(senderCoreID: sender, connectedCoreID: connected,
                                               savedMachineCount: store?.machines.count ?? 0) ? [.banner] : []
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let target = PushTarget(userInfo: response.notification.request.content.userInfo) else { return }
        await MainActor.run {
            if let store = Self.store { store.receive(target) }
            else { Self.launchTarget = target }
        }
    }
}
