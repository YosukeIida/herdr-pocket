# Develop Herdr Pocket

How to build from the command line, upload to TestFlight, bundle your mods and run the tests. To install the app on your own phone, start with the [README](../README.md). Working rules are in [AGENTS.md](../AGENTS.md).

## Command-line builds

Command-line builds need `-skipPackagePluginValidation` (SwiftTerm ships a build plugin) and Xcode's Metal Toolchain (`xcodebuild -downloadComponent MetalToolchain`; SwiftTerm has Metal shaders). For the simulator, sign ad hoc so the Keychain works:

```sh
xcodebuild build -project Herdr.xcodeproj -scheme Herdr -destination "platform=iOS Simulator,name=iPhone 17" \
  -skipPackagePluginValidation CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

The simulator reaches the Mac's own sshd. If sshd only admits Tailscale addresses, connect to the Mac's Tailscale IP rather than 127.0.0.1.

## TestFlight

`scripts/testflight.sh` archives a Release build and uploads it to App Store Connect, where TestFlight installs and updates it on your phone. It needs a paid Apple Developer account and an app record in App Store Connect for your bundle id. The version is `MARKETING_VERSION` in `project.yml`; the build number is the commit count of HEAD, so commit first. Each upload is tagged `v<version>+<build>`, and TestFlight builds expire after 90 days.

Before export, the script checks every file in the archived `.app`, including bundled mods. It stops the upload if it finds a home directory path or your Mac account name, or if it cannot read a file or directory. For the main executable and `embedded.mobileprovision` at the root of the `.app`, the script checks only paths, because the signing certificate and `TeamName` carry the name of your Apple Developer account, which can contain your Mac account name. It reports file names and match counts without printing the matched text.

The archive build uses `-fmacro-prefix-map` to remove your home directory from C and C++ `__FILE__` strings. Using `-ffile-prefix-map` also rewrites debug paths, which prevents `dsymutil` from finding precompiled modules.

It signs and uploads with an App Store Connect API key, not the account signed in to Xcode, so it needs no Xcode login. In App Store Connect, open Users and Access → Integrations → App Store Connect API → Team Keys, generate a key with the Admin role, and download its `.p8` (it can be downloaded only once). Keep it outside the repo, readable only by you, and write where it is to `~/.config/herdr-pocket/asc/env` (another file can be named with `HERDR_POCKET_ASC`):

```sh
ASC_KEY_PATH="$HOME/.config/herdr-pocket/asc/AuthKey_<key id>.p8"
ASC_KEY_ID=<key id>
ASC_ISSUER_ID=<issuer id shown above the key list>
```

## Your mods

List the mods to bundle in `Config/mods.txt`, one per line. Each line has the folder name in `~/.config/herdr-app/mods`, plus the block id it uses in the desktop layout if that differs from the name:

```
linear
prs
my-drawer drawer
```

The pre-build step bundles them with bun into `App/Resources/Mods`. That folder is gitignored, so each person ships their own mods. Machine-specific tweaks to a mod's `exec` go in `Config/host-local.js`, also gitignored:

```js
herdrIOS.onExec((cmd, args, on) => ({ cmd, args }))
```

## Layout

```
Packages/HerdrKit     protocol and model (SwiftPM, platform-independent, unit-tested)
  HerdrClient         framing, JSON-RPC, terminal streams with credit, events
  Layout / Names      the herdr-app layout doc: parse and edit, keeping unknown fields
  HerdrTheme          shared app, terminal and mod colors
  herdr-probe         macOS CLI that speaks the protocol over `ssh <host>`
App/Sources
  Net                 Citadel SSH transport, Keychain key store, host-key pinning
  Store               AppStore: connection, live terminals and layout, attention, actions
  UI                  SwiftUI screens, theme, terminal (SwiftTerm)
  Chat                transcript reader and Chat view
  Mods                JavaScriptCore mod host and SwiftUI renderer
  Notify              notification permission, device token hand-off to the box
App/Resources/Notify  herdr-notify and its service setup, both run on the box
scripts/              mod bundling, a headless mod test, pairing, notifier install
```

## Tests

- **Protocol, model and repo conventions:** `cd Packages/HerdrKit && swift test`.
- **UI:** the `HerdrUITests` target. `HerdrUITests` drives a real box. Most of it only watches, but `testChatSendGetsReply` sends a message and `testBlockedDialogButtons` answers a prompt, so point it at agents you can lose; each test's doc comment names the settings it needs, passed to the test runner with the `TEST_RUNNER_` prefix (e.g. `TEST_RUNNER_HERDR_DEBUG_KEY_PATH`). `ChatDemoTests`, `DemoExploreTests` and `HerdrUITests/testDemoTour` use demo data and need no box.
- **Demo data:** `HERDR_DEMO=1` launches with fake data; Files and Changes stay empty in it.

## How Chat and the notifier work

- **Chat:** reads Claude Code's transcript on the box with a short read-only `python3` script, run through the core's `machine.exec`. It finds the session from the terminal's process tree via `~/.claude/sessions`. It reads the last 16 MiB of the transcript but sends the phone only the last 150 entries, then new bytes; "Show earlier messages" fetches the 150 before those. On iPad, space cards show the last turns too. For Codex it reads the rollout the terminal's processes have open; a Codex on the shared app-server has none open, so its thread is looked up by the terminal title (the thread name) and folder in Codex's state database. A new Codex has no rollout until the first message.
- **Opening Chat** never attaches to the terminal, so it doesn't resize anything on your desktop.

- **The notifier:** `herdr-notify` is a short Python script running as a service: a launchd agent (`dev.herdr.notify`) on macOS, a systemd user service on Linux, or nohup where neither exists. It follows `hc events` and, when an agent becomes blocked or finishes a turn, pushes to Apple over HTTP/2 with your APNs key. It never starts a stopped herdr-core; it waits until the core runs again. Nothing restarts the notifier itself if it stops: Settings → Notifications then shows it as not running, and Set up starts it again.
- **Notification taps** use the core ID in `herdr.core` and the terminal in `herdr.t`. If no saved ID matches, the app connects to the only machine without a saved ID. With several such machines, it asks you to connect to each one once. The app checks the ID again before opening the agent. The tap stays pending during retries and first-time host key approval. When the connection attempt ends in failure, the app warns you and discards the tap. A change of core ID closes the current page because another core can reuse the same terminal number. Editing the SSH host, port, or user clears the saved ID. A notification without an ID opens a terminal only if you have one saved machine.
- **Phone registration** lives in `~/.config/herdr-ios/devices/`. When notifications are allowed, the app repairs a missing or changed registration on connection. The app removes a machine and its credentials from local storage immediately. For the last entry on a core, the app creates a client before deletion and uses it to unregister this phone in the background. The client keeps the host key that was pinned when the app created it. If removal fails, notifications may continue.
- **Check failed** in **Settings → Notifications** means the app could not determine the notifier status. Tap **Retry notifier check** to check again without reinstalling.
- **Notifier updates** appear in **Settings → Notifications** when the installed script has a lower `NOTIFIER_VERSION` or no version. Tapping **Update notifier** replaces the script and runs `install-service.sh` with the existing APNs settings.
- **Installing from a Mac:** instead of picking the `.p8` in the app, run `scripts/install-notifier.sh <ssh host> AuthKey_XXXXXXXXXX.p8 <team id> <bundle id>`. The key goes to `~/.config/herdr-ios` on the machine, readable only by you.
- **What notifies:** `~/.config/herdr-ios/notify.json` on the machine, `{"on": ["blocked", "done"]}` by default. Plain shells never notify, and sub-agents only with `"subagents": true`.

### Test and update the notifier

From the repo root, run `uv run --no-project python Packages/HerdrKit/Tests/test_notify.py`. The tests use a temporary home directory and fake `hc` and `curl` commands. They send no pushes.

To update an existing installation on a Mac, run these commands from the repo root on that Mac. They replace the script and restart the launchd agent through the installer. They keep the APNs key, settings, device registrations and notification state.

```sh
install -m 755 App/Resources/Notify/herdr-notify.py "$HOME/.config/herdr-ios/herdr-notify.py" &&
  sh App/Resources/Notify/install-service.sh
```

The notifier compares each new snapshot with `~/.config/herdr-ios/notify-state.json`. If the file is missing or unreadable, or the core ID changes, the first snapshot sets the baseline. Agents already waiting stay silent. After a temporary failure, only the affected phones get retries after 3, 15, 60 and 240 seconds. Answering a question cancels retries for that question. A queued completion notification survives the change from `done` to `idle`. It expires when the agent starts working or waits for an answer again.

A snapshot cannot recover a question that appeared and disappeared during an outage. If Apple accepts a push but the notifier loses the response or stops before saving it, a retry can duplicate the push.
