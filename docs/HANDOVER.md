# Handover

Session handover for herdr-pocket. Overwritten each time; history lives in git.

## State (2026-12-01)

- "0 agents" and the missing Chat button: `labels` events without `data.record` dropped the agent from the list (`docs/2026-11-30_stale-event-stream-hides-chat.md`). Fixed in PR #2 (db95dd7); Codex implemented it and Opus reviewed it, as the owner asked for this unit.
- Installed on the owner's iPhone over Wi-Fi (CoreDevice uses the network once the phone is paired; no extra setting).
- Not yet confirmed: whether this bug caused the "0 agents" seen on the phone on 2026-11-30. The owner is watching for it in daily use.
- The unsandboxed build-time scripts (`scripts/bundle-mods.sh`, `scripts/mods-transform.mjs`, SwiftTerm 1.20.0's build plugin) were last read at 7265dd8; diff against it before building.

## Things on this Mac to undo when done

- `~/.ssh/authorized_keys`: the lines with comment `herdr-pocket-simulator-pair` (`restrict,command=…`), added by
  running `scripts/pair.sh` for `testPairWithPastedCode`.
- `~/.ssh/authorized_keys`: the last line, comment `herdr-pocket-simulator` (the key used by the UI
  tests). Its private key is `docs/private/sim_key` (gitignored); delete both together.
- `~/.ssh/known_hosts`: entries for `127.0.0.1` and the Tailscale IP added while testing
  (`ssh-keygen -R 127.0.0.1`, `ssh-keygen -R $TS_IP`).
- Simulator iPhone 18 Pro: the app, its Keychain items and the saved machine
  (`xcrun simctl uninstall <udid> dev.herdr.ios.unofficial`, `xcrun simctl keychain <udid> reset`).

## Rerunning the UI tests

From the repo root, after `nix develop ./nix -c xcodegen generate`. `D` is the simulator's UDID
(`xcrun simctl list devices`); `B` holds the shared flags.

```sh
B=(-project Herdr.xcodeproj -scheme Herdr -destination "platform=iOS Simulator,id=$D" -derivedDataPath build.noindex/dd
   -skipPackagePluginValidation CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=)
export TEST_RUNNER_HERDR_DEBUG_KEY_PATH=$PWD/docs/private/sim_key
export TS_IP=...   # from docs/private/machine.md
xcodebuild test "${B[@]}" -only-testing:HerdrUITests/HerdrUITests/<test>
```

Each test's doc comment in `UITests/HerdrUITests.swift` names the settings it needs; pass them with the
`TEST_RUNNER_` prefix. Files needs `build.noindex/preview-fixtures/` (gitignored; recreate with textutil,
cupsfilter, sips and openpyxl via uvx; the png must be opaque). Chat send and the blocked dialog need
throwaway agents: `hc run --bg --name claude-chat-test claude --strict-mcp-config` or
`hc run --bg --name codex-chat-test codex`, started in this repo. The per-test commands with the values
that passed on 2026-11-01 (send prompt and expected reply, fixture names) are in `git show 1bab883:docs/HANDOVER.md`.

## Next

- Decided 2026-11-01: finish herdr-pocket instead of adopting Ovis (`docs/2026-11-01_ovis-and-herdr-vs-herdr-pocket.md`, "Decision").
