<p align="center"><img src="docs/images/icon.png" width="112" height="112" alt=""></p>

<h1 align="center">Herdr Pocket</h1>

<p align="center">
  A native iPhone and iPad app (SwiftUI) for <a href="https://herdr.dev">herdr</a>, the desktop terminal app and daemon (<code>herdr-core</code>) that runs coding agents such as Claude Code and Codex. Connect to your machine's <code>herdr-core</code> over SSH to check running agents, reply to them, and operate terminals.
</p>

<p align="center">
  Build and install from source with Xcode; there is no App Store or public TestFlight distribution. Herdr Pocket is an unofficial app, forked from <a href="https://github.com/zzulanas/herdr-ios">zzulanas/herdr-ios</a> and not affiliated with the herdr project.
</p>

<p align="center">
  <a href="#installation"><strong>Build with Xcode</strong></a> ·
  <a href="#features">Features</a> ·
  <a href="#security">Security</a> ·
  <a href="docs/development.md">Development</a> ·
  <a href="README.ja.md">Japanese</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-blue" alt="iOS 26+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache--2.0-blue" alt="Apache-2.0"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/home-dark.webp">
    <img src="docs/images/home-light.webp" width="270" alt="Herdr Pocket Home screen listing agents grouped by Needs you, Working, and Idle, followed by Spaces">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/chat-dark.webp">
    <img src="docs/images/chat-light.webp" width="270" alt="Herdr Pocket Chat screen showing formatted agent responses, a table, collapsed work summaries, and a context window indicator">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/permission-dark.webp">
    <img src="docs/images/permission-light.webp" width="270" alt="Herdr Pocket permission prompt displaying a confirmation question with numbered action buttons">
  </picture>
</p>

## Features

Herdr Pocket is built with SwiftUI and supports both light and dark appearance.

### Home

Home groups agents by status. **Needs you** lists every agent waiting for a reply or reporting an error. **Working** comes next, followed by **Done** (finished and not yet viewed) and **Idle**.

Sub-agents appear under their parents at any depth. A sub-agent gets its own row in its status section if its parent is missing or less urgent. **Done** and **Idle** have equal priority. Each section counts all agents in that state, including those nested elsewhere, and a section without rows of its own is hidden.

Below the agent list, **Spaces** displays the same spaces as the herdr desktop app and groups Git worktrees under their original checkout. Row tags on the right, such as `t14`, identify herdr terminal numbers.

If a terminal has no tab in the desktop app, Home lists it under its space with a **No tab** label. Tap the row to open the terminal. Only terminals without a matching space appear in **Other terminals**.

### Chat

Follow agent conversations as formatted messages with tables rather than raw terminal output. Completed work collapses into a single summary line (such as `Edited 2 files, ran 3 commands · 5m 18s`) that expands when tapped, and a ring in the header indicates context window usage when available. Opening Chat does not connect to the terminal, so the desktop terminal size stays unchanged.

- **Supported agents**: Claude Code, Codex, OpenCode, Antigravity, and omp. Other programs are used through Terminal.
- **Session controls**: Change permission mode, model, and effort directly from the app for Claude Code and Codex. If Claude Code asks a question during a mode change, the app stops cycling through modes.
- **Slash commands**: Type `/` in the input field to get command and skill suggestions for any of the 5 supported agents.
- **Attachments**: Attach photos, camera captures, or files, or paste images from the clipboard (up to 20 MB per item). Files are saved to `.herdr-pocket/attachments/` in the machine's working directory and their paths are passed to the agent.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/slash-dark.webp">
    <img src="docs/images/slash-light.webp" width="400" alt="Slash command and skill autocomplete list above the Chat input bar with model and effort controls">
  </picture>
</p>

### Permission prompts

Chat and Terminal show buttons for choices you can answer with a number. When the question or command does not fit on the card, tap **Read full question** in Chat. If part of the prompt is off screen, **Read visible lines** shows only what the app can check. Make the terminal taller on your computer to see more. Before sending a number, the app checks the question, approval details, choices and highlighted option again. If any of these changed, the app shows the current question and tells you the answer was not sent. For a scrolled Claude Code plan, the app checks the visible steps and ignores the timer above the plan.

Chat and Terminal share your draft for each machine and terminal. While the agent waits for an answer, both message boxes keep your draft without sending it. To type an answer, open Terminal and tap **Show keyboard**. A failed send leaves the draft in place. If you see **May have been sent**, check Terminal before trying again.

### New agent

Choose Claude Code, Codex, Shell, or another supported agent and start it in a space or a new folder, with an optional initial prompt (except for Shell).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/new-dark.webp">
    <img src="docs/images/new-light.webp" width="400" alt="Herdr Pocket New agent screen for choosing a program, space or folder, and optional initial task">
  </picture>
</p>

### Terminal, Files, and Changes

**Terminal** shows the live terminal and lets you operate it directly. It opens at the desktop terminal's dimensions; pinch to zoom, or select **Fit to phone** to match the iPhone screen width. An accessory bar above the keyboard provides `esc`, `tab`, `⇧tab`, `ctrl`, `alt`, arrow keys, and `^C`.

**Files** lets you browse the agent's project directory and search by filename or contents. It opens PDF, Word, Excel, PowerPoint, images, and text files, and renders Markdown with formatting, up to 256 MiB.

**Changes** displays uncommitted Git changes as color-coded, per-file diffs (read-only).

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/terminal-dark.webp">
    <img src="docs/images/terminal-light.webp" width="270" alt="Herdr Pocket Terminal screen displaying live shell output with an accessory bar of terminal keys above the keyboard">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/files-dark.webp">
    <img src="docs/images/files-light.webp" width="270" alt="Herdr Pocket Files screen listing project folders and files with a search bar">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/changes-dark.webp">
    <img src="docs/images/changes-light.webp" width="270" alt="Herdr Pocket Changes screen displaying a color-coded Git diff for a modified file">
  </picture>
</p>

### Notifications

When an agent waits for a reply or finishes a task, a notification arrives even while the app is closed, and tapping it opens that agent. Notifications are sent directly from your machine to Apple (APNs) with no relay server in between. Replying directly from a notification is not supported.

The app learns each machine's core ID when you connect. Tap a notification to switch to the saved machine that sent it. If no ID matches and only one saved machine lacks an ID, the app connects to it. The agent opens only if the IDs match. If several machines lack IDs, connect to each one once. If the machine is unknown or the terminal has closed, the app shows a message. If the connection fails, the app shows “We couldn't connect to the machine that sent this notification.” Retrying the connection won’t open the agent automatically. With multiple saved machines, notifications without a core ID cannot open an agent. Connect to the sender and tap **Settings → Notifications → Update notifier**.

### Mods

Custom mods written for the herdr desktop app can be bundled at build time to run on iPhone, with partial API support.

## Installation

### Requirements

- **Mac**: Xcode 26.2 or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen)
- **iPhone or iPad**: iOS 26 or later
- **Target machine (macOS or Linux)**: `herdr-core` 0.1.11 or later, an SSH server, and Python 3 (used by Chat, Files, and Changes). The machine must be reachable from your iPhone; to connect from outside your network, use a VPN such as Tailscale.

### 1. Build

```sh
git clone https://github.com/YosukeIida/herdr-pocket && cd herdr-pocket
cp Config/Local.example.xcconfig Config/Local.xcconfig
xcodegen generate
open Herdr.xcodeproj
```

Set your Team ID and bundle ID in `Config/Local.xcconfig`, then run the `Herdr` scheme on your iPhone in Xcode. With a free Apple account, uncomment the `HERDR_ENTITLEMENTS` line in the same file; notifications are unavailable in this configuration.

### 2. Pairing

Run `scripts/pair.sh` from this repository on the target machine to generate a QR code (requires `qrencode` or `nix`). In the app, go to **Add machine → Scan pairing code** to scan the QR code, or paste the code directly. The code grants access to the machine, so read [Security](#security) first.

If you prefer not to use pairing, add the public key displayed in the app to `~/.ssh/authorized_keys`, or log in with a password or an existing SSH key. On the first connection, verify the host key fingerprint before proceeding.

For manual setup, leave **Port** blank for SSH port 22 or enter a whole number from 1 to 65535. The app ignores spaces and line breaks around the number.

### 3. Notifications (optional)

Notifications require an APNs key (`.p8`) created with a paid Apple Developer account. In the app, go to **Settings → Notifications → Set up on** `<machine>` and select the key to install a small notification program on the target machine.

Selecting `AuthKey_ABCDE12345.p8` or a copy named `AuthKey_ABCDE12345 2.p8` fills **Key ID** with `ABCDE12345`. If you change the ID, it stays when you choose another file. Clear the field before selecting a file to use its ID again. If the notifier status reads **Check failed**, tap **Retry notifier check**.

### Automatic reconnection

If a connection drops, the app keeps the last screen visible and retries for up to 180 seconds in the foreground. It also retries if it cannot reach a previously connected machine at launch. A network change restarts the 180-second timer. The app retries for at most 360 seconds in total, excluding time after a timeout while it waits for a network change. Tap **Retry** or return to the foreground to start a new round.

The app waits for you if the machine has never connected, SSH authentication fails, the host key is unknown or has changed, or you disconnect manually.

## Security

> [!WARNING]
> The pairing QR code contains an SSH private key. Anyone who obtains the code can execute commands on the target machine. Do not show it to others. To revoke access, remove that line from `~/.ssh/authorized_keys`.

- The pairing key can only invoke `herdr-core connect`; however, `herdr-core` allows running commands and operating terminals.
- Connections use direct SSH between your iPhone and the target machine with no relay server. Keys and host keys are stored in the iPhone Keychain.
- Notification text may include project names and agent questions, and passes through Apple's APNs.
- HTML file previews allow scripts and network loading.

## Limitations

- Herdr Pocket is an early-stage application.
- If two Codex conversations in the same folder share the same name, Chat may mix them up.
- Other machines added to `herdr-core` via `hc machine add` are not visible; register each machine individually in the app.

## Development

For developer documentation, see [docs/development.md](docs/development.md).

## Acknowledgments

- Forked from [zzulanas/herdr-ios](https://github.com/zzulanas/herdr-ios) by Zach Zulanas (`zzulanas`).
- Icons, themes, and program icons originate from [herdr](https://herdr.dev) and [herdr-app](https://github.com/herdrdev/herdr-app).
- The Chat interface drew inspiration from [Heeler](https://github.com/ZingerLittleBee/Heeler).

## License

Licensed under [Apache-2.0](LICENSE). See [NOTICE](NOTICE) for third-party licenses.
