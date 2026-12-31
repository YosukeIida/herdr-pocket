# Chat composer, image attach and session meta (model, effort, context)

Status: implemented on branch `feat/chat-composer` (2026-12-11); the decisions and measurements are in "Decisions and measurements" below. The mock was accepted on 2026-12-05 with the header and menu changes below. The current design base is `specs/001-chat-design-base/mock/`. The mock accepted then, with every screen, part state and transition: https://claude.ai/artifact/44zf3WXtzPMPtYNMEUbEzh (its generator was removed on 2026-12-27; it is in the git history at `24b1afe`). Reference: the Claude app's Claude Code session screen (a screenshot from 2026-12-04). We take its layout and controls, not its branding: no Claude logo, no terracotta accent. Colours and type stay on the app's existing tokens (`HC`, `HF`, Graphite/Paper).

The app's text stays in English, like the rest of the code (decided, Q-02).

## What changes, and what the reference does

| Part | Reference (Claude app) | herdr-pocket now | Proposal |
|---|---|---|---|
| Composer | a card: text on top, a row of `+`, model chip, mic, send/stop below | a one-line pill and a round button beside it | the card, without the mic |
| Attach | `+` adds images | none | `+` opens the photo picker, and Paste in the text box takes images; images go to the box, their paths go in the message |
| Model and effort | chip "Opus 5.5 · medium", tap to switch | none | chip shows them; tap to switch (Claude Code only) |
| Context | ring with a number in the header | none | ring in the header; tap shows the token counts |
| Tool summary | "Ran 3 commands (1 failed), …" with a warning mark | "Worked for 5m 18s · 5 steps" | a summary by kind and failures, then the duration |
| Working row | "··· 17s · Thinking…" | timer and "working" | the timer and what the agent is doing now |

## Wireframes

```
┌──────────────────────────────────────┐
│ ‹   Global time slider        (52) ••• │  header: ring = context used, % of window
│     ~/workspace/github.com/…/webapp/da…│
├──────────────────────────────────────┤
│              ┌──────────────────────┐ │
│              │ Add a global slider… │ │  user bubble (unchanged)
│              └──────────────────────┘ │
│ ▸ Edited 2 files, ran 3 commands (1   │  fold row; failures in the text
│   failed) · 5m 18s                     │
│ Every chart now follows one range…    │  final answer (unchanged)
│                                        │
│ ●●● 0:17  Working                      │  working row
│ ┌────────────────────────────────────┐ │
│ │ [img][img]                          │ │  attachments, × to remove
│ │ Message Global time slider          │ │
│ │ (+)  (Opus 5.5 · medium)       (↑) │ │  empty box: stop while working
│ └────────────────────────────────────┘ │
└──────────────────────────────────────┘
```

Tapping the ring:

```
┌ Context ───────────────────┐
│ 104,922 of 200,000 tokens  │
│ Window assumed (Claude)    │  shown only for Claude, see Data
└────────────────────────────┘
```

## Header and menus (revised 2026-12-05 after the first mock)

- The Chat/Terminal toggle leaves the header. On the chat page, `•••` gets "Show terminal"; on the terminal page, its menu gets "Show chat" (Claude Code and Codex only). The choice stays app-wide (`@AppStorage("agentViewMode")`), so space cards still follow it.
- The subtitle is the folder alone; the terminal address (`t14`) moves to the menu. The title block takes the toggle's width. A path too long for one line keeps `~/`, the first folder and the last two folders, and drops whole folders from the middle (`~/workspace/github.com/…/webapp/dashboard`), chosen with `ViewThatFits` over shortened candidates. Rejected: SwiftUI's `.truncationMode(.middle)`, which cuts inside folder names.
- `•••` on the chat page, in order: the full folder path, which copies itself on tap; Show terminal, Files, Changes. Copy address and Kill terminal stay only in the terminal page's menu.
- Review for overlap (2026-12-05): each fact appears once. The ring's popover gives the token counts only (no bar: the ring is the gauge; no model: the chip has it). A failure shows once, as "(1 failed)" in the fold text, without a separate warning mark. The working row shows the dots, the timer and "Working", not the step name, which is the line above it. The fold lists kinds in a fixed order: edited, ran, read, searched, other. Effort is capitalised the same in the chip and the menu ("Medium").
- The model chip opens a menu: Model (Opus, Sonnet, Haiku), Effort (Low, Medium, High, Xhigh, Max), a check on the current ones, and the footnote "Sends /model or /effort to the agent. Claude Code also keeps it as the default for new sessions." Choices are disabled while the agent works, while it waits for an answer (a `/model` typed into its prompt would answer it), and while a message or command from the composer is still being sent. For Codex the menu is read-only: Codex's `/model` is an interactive picker that the app cannot drive with one paste. The effort rows are the five levels `/effort` accepts (Low, Medium, High, Xhigh, Max; measured, Q-08). Changed on 2026-12-24 and 2026-12-25: see "While the agent works" and "Model sheet" below.

```
┌ ••• ─────────────────────────────┐   ┌ model chip ───────────────┐
│ Folder                           │   │ Model                     │
│ ~/workspace/github.com/acme/     │   │ Opus 5.5               ✓  │
│ webapp/dashboard                 │   │ Sonnet 5.5 · Haiku 5.5    │
│ Show terminal                    │   │ Effort                    │
│ Files · Changes                  │   │ Low · Medium ✓ · High ·   │
│ Copy folder path · Copy address  │   │ Max                       │
│ Kill terminal                    │   │ footnote on the default   │
└──────────────────────────────────┘   └───────────────────────────┘
```

## Design tokens

- Colour: background `background`, card `raised` with glass, text `foreground`/`muted`/`dim`, send `accent`, ring `accent` below 80 %, `working` from 80 %, `blocked` from 95 %. Failure mark `blocked`. No new colours.
- Type: `HF.ui` for text, `HF.mono` only for the timer digits (already so). The ring number uses `HF.ui` semibold with tabular digits.
- Layout: everything left-aligned except the user bubble; the composer card spans the width with the existing 16 pt gutter; corner radius 29 for the card, concentric with its 38 pt circular buttons (10 pt padding + 19 pt radius), and the thumbnail row inset 7 more so the 12 pt thumbnail corners stay parallel; see the Spec page of the canvas.
- The one prominent element is the context ring. Everything else stays quiet: no new animation except the working dots in `WorkingRow` (`StatusMark` shows a spinner, not dots, so the dots are new).

Self-review against the brief: the first draft also copied the reference's mic and the "/ for commands" placeholder. Both were dropped (see Not now). It also put model and effort in the header subtitle; moved to the composer chip, where the reference has them, so the title keeps its width.

## Data

Both transcript scripts gain one entry kind, `meta`, printed after the entries whenever it changed:
`{"k":"meta","model":"claude-opus-5-5","effort":"medium","used":104922,"window":null,"peak":104922}`. Unknown kinds are already dropped by the app (`ChatEntry(line:)` in HerdrKit's `Chat.swift`, `default: return nil`), so the scripts and the app can change in one step.

- Claude Code (`TranscriptScript`): from the last assistant record with `isSidechain` false and a real model (skip `<synthetic>` and records whose usage is all zero): `message.model`, `effort`, and `used = input_tokens + cache_creation_input_tokens + cache_read_input_tokens`; `peak` is the largest `used` of that model in the read. `message.model` never carries `[1m]`; the script adds it when the record's `requestedModel` ends in `[1m]`. The transcript has no window size. The app takes the window `/context` printed for the model (Opus: 500,000; other Claude models: 400,000), 1,000,000 when the model id ends in `[1m]`, and 1,000,000 once `used` or `peak` passes the model's window (a larger count proves a larger window); the ring stops at 100. The app keeps the largest `peak` for the session and model, so a 1,000,000 window inferred before `/compact` stays after it, in one read or across reads; a new session or model starts over. After `/compact` the next assistant record gives the smaller count; until then the ring keeps the old one. A session with no assistant record yet shows no ring; its chip is described under "Box closed until focused".
- Codex (`CodexTranscriptScript`): `turn_context.payload.model` and `.effort`; from the last `token_count` event, `used = info.last_token_usage.total_tokens` and `window = info.model_context_window`. `info` was never null in the 3 most recent rollouts on this Mac (315 events); the script still skips a null one. A read can see a `token_count` without a `turn_context`, and a `turn_context` can lack `effort`, so the script keeps, field by field, the last value a record carried and prints only those fields; the app merges them field by field, so one read and several reads give the same meta.
- The "show earlier" window prints no `meta`, so older counts never replace newer ones. A new session clears the meta and the loaded transcript, also when its transcript file does not exist yet; so does a terminal whose session cannot be found.

Checked on 2026-12-04 against this session: at 13:45Z (the screenshot) the used count was 95k–105k, while the reference ring showed 63. 63 % fits a denominator of about 167k (200k minus an auto-compact buffer of about 33k), but that is a guess. With the rule above (Opus: 500,000) the ring would read about 20. Decided (Q-03): the buffer is not copied.

## Image attach

1. `+` opens `PhotosPicker` (several images). Each image is downscaled to 2048 px on the long side and saved as JPEG (quality 0.8). The text box is a `UITextView` subclass whose `paste(_:)` takes images the same way, because SwiftUI's `TextField` accepts only text and `onPasteCommand` needs iOS 27. When the clipboard also holds text, the words go into the box and a lone URL is dropped. Rejected: a `PasteButton` in a popover on `+`; the standard Paste is where people look.
2. On send, each image goes to the box with the core's `file.write` (`path` = `<dir>/<id>.jpg`, `data` = the JPEG; `<id>` is the first 8 hex digits of a UUID, so the paths in the sent message stay one line each). It makes missing folders and swaps the file in whole. Rejected: `machine.exec` with `sh -c 'mkdir -p "$1" && cat > "$1/$2"'`; it has the same 8 MB limit but needs a shell and quoting.
3. The message becomes the paths, one per line, then the text, and goes out through `store.send` as now. Send stays disabled while picked photos are still loading, and a successful send removes only the images it sent.

Directory: `<agent's project root>/.herdr-pocket/attachments/`, so the agent can read the file without asking for access outside its folder. It must be git-ignored; the app does not touch `.gitignore`. Alternative: `~/.cache/herdr-pocket/`, outside the project, which Claude Code may ask permission to read.

Measured on 2026-12-11 (Q-06, Q-09 below): both `machine.exec` and `file.write` take up to 8 MiB; Claude Code turns the pasted path into an image with no prompt; Codex does not.

## Not now

- The mic: the keyboard's dictation already works.
- A slash-command list ("/ for commands"): not part of this request.
- Opening the tool summary as a separate page like the reference: it stays an inline fold, which already exists.

## Code that changes

- `Packages/HerdrKit/Sources/HerdrKit/TranscriptScript.swift`, `CodexTranscriptScript.swift`: the `meta` entry, and one `tool` entry per changed path of a Codex `FileChange`, so the fold counts files, not patches. Moved from `App/Sources/Chat` so that `swift test` runs them on fixture transcripts (`TranscriptScriptTests`).
- `Packages/HerdrKit/Sources/HerdrKit/Chat.swift`: `ChatEntry.meta` (`SessionMeta`), the parser of the script's lines (moved here from `ChatModel`, so it is unit-tested), and the summary text of a folded turn (`ChatFold.summary`: counts by kind, failures); tests in `Packages/HerdrKit/Tests`. `Names.shortenedPaths` gives the folder candidates for the title.
- `App/Sources/Chat/ChatModel.swift`: keeps the latest meta.
- `App/Sources/Chat/ChatView.swift`: `ChatComposer` (card, `+`, chip, attachments), `FoldRow`, `WorkingRow`.
- `App/Sources/Chat/AgentScreen.swift`: the ring as a toolbar item before `•••`; the toggle removed; the `•••` menu above.
- `App/Sources/UI/TerminalScreen.swift`: `TerminalTitle` (folder only, shortened by folders), `TerminalMenu` gets "Show chat".
- `App/Sources/UI/DemoData.swift`: demo upload and slash commands; the demo meta and chat live in `ChatModel.loadDemo`. Debug settings: `HERDR_DEBUG_ATTACH` (comma-separated codes, one generated image each, through the same downscale and upload as the picker) and `HERDR_DEBUG_UPLOAD_FAIL=1` (demo upload fails).
- `UITests/HerdrUITests.swift` (the `'Worked'` predicate changes; `testChatSendGetsReply` passes `HERDR_DEBUG_ATTACH` on, so `TEST_RUNNER_HERDR_DEBUG_ATTACH=<code>` sends one image with the prompt, and it checks the ring and the chip after the reply), `UITests/ChatDemoTests.swift` (identifier `composer`, `HERDR_DEBUG_DRAFT` kept; the `testMock…` tests walk every mock screen that demo data reaches and, with `TEST_RUNNER_SHOTS_DIR=<dir>`, saves one PNG per screen under the mock's screen name), `docs/screenshots/chat-*.png` (not retaken: the only simulator that runs iOS 27.1 here is the iPhone Duo, whose side rail does not match the other screenshots).

## Order of work

1. Measure the `machine.exec` input limit.
2. `meta` in both scripts, `ChatEntry.meta`, the ring and the chip.
3. The composer card and image attach.
4. The fold summary and the working row.
5. Codex review of each step: `docs/reviews/2026-12-11-chat-composer-codex.md`, run once on the whole unit; findings 2, 3 and 5 were not taken (the box can already write anywhere its user can; a newline in a folder name is not guarded; a draft keeps Send live while the agent works, as before).

## Decisions and measurements (2026-12-11)

The owner accepted the proposals above. Measured on this Mac with hc 0.1.23, Claude Code 2.1.341 and codex-cli 0.175.0.

- Q-01: the chip switches model and effort by sending `/model <alias>` or `/effort <level>` through `terminal.send`, with the footnote above (its second sentence is the row's subtitle, since an iOS menu cuts a long row after three lines). Disabled while the agent works or waits for an answer, or a send from the composer is in flight; the composer sends one message or command at a time and checks the agent's state again when a choice is tapped. Codex: read-only. The chip shows the choice at once and the next reply's meta confirms it. Not tried live: `/model` and `/effort` also write the owner's `~/.claude/settings.json`.
- Q-02: the app's text is English.
- Q-03: the ring's denominator is the full window; Codex uses `model_context_window`. The decision named 200,000 as Claude's window, but `/context` in fresh sessions of Claude Code 2.1.341 printed "69.2k/500k tokens" for Opus 5.5, "69.3k/400k tokens" for Sonnet 5.5 and "70k/400k tokens" for Haiku 5.5. The app follows the decision's rule (the full window) with these measured sizes: 500,000 for Opus, 400,000 for other Claude models, 1,000,000 when the model id ends in `[1m]`. Measured in recent transcripts: some Opus and Sonnet sessions passed these windows, and none of them had `message.model` ending in `[1m]`; `~/.claude.json` records such a session as `claude-opus-5-5[1m]`, which the transcript does not show. So the app also steps up to 1,000,000 once `used` passes the model's window, and clamps the ring at 100. A 1M session below the model's window still reads against that window (see Open questions).
- Q-04: attachments go to `<agent's project root>/.herdr-pocket/attachments/`, where the project root is the terminal's folder. The app never edits `.gitignore`.
- Q-05: no automatic deletion now; later.
- Q-06: `machine.exec` `input`, sent through `herdr-core connect` (the API the app uses): 1,048,576, 4,194,304, 8,000,000 and 8,388,608 bytes were accepted and arrived whole (`wc -c` matched, 0.10 to 0.29 s); 8,388,609 bytes were refused with `invalid_params` "input: base64, at most 8 MB raw". `file.write` behaves the same (8,388,609 bytes: "at most 8 MB per write"). A 2048 px JPEG at quality 0.8 is far below 8 MiB, so the send is as designed.
- Q-07: effort is a group of rows in the chip's menu.
- Q-08: `/effort bogus`, sent through `terminal.send`, printed "Unknown option: bogus. Options: low, medium, high, xhigh, max, auto, ultracode [on|off]"; `claude --help` lists low, medium, high, xhigh, max. The menu shows those five; `auto` and `ultracode` are left out. Codex: `models_cache.json` lists low, medium, high, xhigh, max and ultra for most models; its menu shows the current one only.
- Q-09: with the path and a question sent through `terminal.send`, Claude Code (Haiku 5.5, auto mode) turned the path into `[Image #1]`, the transcript's user record held an `image` block, no tool ran and no prompt appeared; it read the code drawn in the image. Codex kept the path as text, tried to open it with computer use (both actions failed), answered that it could not open the image, and showed no prompt. Q-04 stays as decided.
- Live check on the iOS simulator against this Mac (`testChatSendGetsReply` with `HERDR_DEBUG_ATTACH`): the app wrote one 2048×1536 JPEG (83 KB) to a throwaway Claude Code agent's `.herdr-pocket/attachments/` and sent its path with the question; the agent (Haiku 5.5) answered the code drawn in the image. The ring showed 21 (85,493 of 400,000 tokens), and `/context` in the same agent then printed "85.5k/400k tokens (21%)"; the chip showed "Haiku 5.5 · Medium". The bubble shows Claude Code's own record of the message (`[Image #2]…`), not the path.
- The card shows the command, file, plan, or address before the choices. An ellipsis marks clipped text. “Read full question” opens the dialog with its choices. If part of the prompt is missing, “Read visible lines” opens only the available text. Option labels wrap, and the card scrolls when needed.
- While the agent is `blocked`, both composers keep the draft and refuse to send. Use the Terminal keyboard for text answers. With `force`, `terminal.send` can wait for someone at the computer to finish typing and then submit the answer to a different question. The core accepts only `idle` or `working` as a send condition. The app excludes partially typed answers from numbered replies.
- `hc send` from inside an hc terminal wraps the text in `<hc from="…">`, so a slash command sent that way is not run; `terminal.send` from the app is not wrapped.

## While the agent works (2026-12-24)

Attaching, pasting, model, effort and Codex's lists are now available while the agent works. Measured with Claude Code 2.1.357 and codex-cli 0.180.0, both in the middle of a reply:

- Claude Code queues a message with an image path and reads it as `[Image #1]`. `/model` and `/effort` run at once. Once the conversation is cached, `/model` asks "Switch model?"; the app answers it with option 1, because the choice was already made in the menu.
- Codex takes a path as an image only when it is all that is pasted. A folder with a space needs the path in single quotes. So the app sends each quoted path as its own message, then the text. While Codex works, both join the current turn.
- Codex's `/model` and `/permissions` open a numbered list, also while it works. The app reads the list from the screen and shows it in a sheet; a tap presses the number. Esc closes the list but also stops a working Codex, so the app presses it only while the list is on the screen.
- "Full Access" is left out of the sheet, as Bypass permissions is for Claude Code.
- Claude Code's mode still cannot be switched while it works when the switch passes through Auto: for a moment, Auto could run a command without asking.
- The app shows only the options Codex has on screen: its model list scrolls after eight.

## Box closed until focused (2026-12-25)

- Without focus the box is one row: `+`, the text, send (or stop). Focus, a draft or an image opens the second row with the mode, model and effort. The owner asked for this to leave more of the screen to the chat, as in the Claude app.
- Before the first reply the transcript has no model, so the chip was missing. Claude Code and Codex now always have it. For Claude Code the app reads the name from the screen: the start banner ("Opus 5.6 with medium effort", 2.1.358) or a later "Set model to …" line. When neither is on the screen, and for Codex before its first record, the chip says "Model" and still opens the list.
- A `/model` sent before the first message creates the transcript. The app used to drop the chosen model at that point; it now drops it only when the session changes.
- Sizes and dark colours were measured from the owner's screenshots of the Claude app on 2026-12-25: one row 56 pt high with 16 pt margins, about 102 pt and 8 pt when open, 36 pt buttons filled without a border, a field darker than the chat. No microphone (the owner's choice). The mode button stays, although the Claude app does not show one there. Public copies of the app's design (SuperDuperUI's Figma file, `bryanrg22/claude-ios-ui`) predate its November redesign, so they were not used.

## Model sheet (2026-12-25)

- The chip opens a sheet laid out like the Claude app's: models with a description, then Effort and More models as pages. It replaces the menu for Claude Code; Codex keeps its own list.
- The models come from the newest `~/.claude/cache/model-catalog/*-cc.json` on the box, which Claude Code keeps for its own `/model` list (`section` `main` or `overflow`). The transcript script sends them on a first read. The file is not documented: when it is missing or changes shape, the sheet shows Opus, Fable, Sonnet and Haiku without versions. With several accounts on the box, the newest file may belong to another account.
- The first model of each family is sent by its alias (`/model opus`), because Claude Code saves the choice as the default and a full id would pin that default to one version. Older models are sent by full id.
- Rejected: reading the list from the screen after `/model`, as for Codex. It takes over the terminal and closing it leaves a "Kept model as …" line in the conversation.
- Ultracode was left out at first, because the transcript does not record whether it is on. See "Photos and files, Ultracode, Changes" below.

## Photos and files, Ultracode, Changes (2026-12-25)

The design is `specs/001-chat-design-base/`; its spec holds the owner's four decisions.

- `+` opens a sheet with the camera, recent photos, all photos and files. Photos are still made 2048 px JPEGs; files arrive as they are, named `<id>-<name>` with other characters than letters, digits, `.`, `_` and `-` replaced.
- A file can be 20 MB (20,000,000 bytes). `file.write` takes 8 MiB and cannot append, so the app writes the first 4 MB to `<path>.part`, adds the rest with a Python script through `machine.exec`, and renames the file at the end. Measured against hc on this Mac: 20,000,000 random bytes arrived unchanged in 0.9 s. Not measured over a phone's network.
- Codex gets a photo as its own message, as before; a file's path goes in the text message.
- The Ultracode switch sends `/effort ultracode on` or `off` (needs Claude Code 2.1.284 or later). By the Claude Code docs it holds for the session and leaves the effort as it is, so the app remembers it per agent process. A switch made in the terminal is not seen.
- The Changes pill counts uncommitted lines against HEAD plus the lines of untracked files, for the whole repository, without `.herdr-pocket/`. It is read when the agent stops and when the chat comes back on screen. Because it runs without a tap, it runs no command a repository's config can reach: `core.fsmonitor` and every filter are off, and git may not fetch missing objects. So a changed Git LFS file can be miscounted, and there is no pill when git is older than 2.31 or the clone lacks an object the count needs. It does not look inside submodules.
- The Changes screen, its diffs and the Files search run git under the same limits (`SafeGit.swift`), since opening or searching a folder is enough to run it. On top of that a diff skips `textconv`, and a submodule is listed only when its commit changed. The screen needs python3 and git 2.31 or later on the box; without them it says so, and the search walks the folder instead of asking git.
- The 36 pt buttons take taps in 44 pt. Rejected: `contentShape(.circle.inset(by: -4))`; after a trip to the terminal page the `+` did nothing (5 of 5 launches, iOS 27.3).

## Open questions

- Claude's window for 1M sessions below the model's window (500,000 or 400,000 tokens): the transcript does not say `[1m]`. Reading `~/.claude.json` (`lastModelUsage`) or settings is a guess about the current session; not done.
- Deleting old attachments (Q-05).
