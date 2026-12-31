# Agents and Chat disappear while the connection stays open (2026-11-30)

## Symptom

After the app has been open for a while, the home screen says "0 agents" and the Chat button disappears from the agent's page. The terminal still opens. In this incident, leaving the app in the background for more than 8 seconds and then returning to it triggered a reconnect. The agent reappeared in the list, and Chat showed the correct state (working).

## Why Chat disappears

- Chat is available only when `store.programKey(of:)` returns `claude` or `codex` (`AgentScreen.swift:15`). For an existing terminal, `programKey` gets the key through `programName(of:)` and `Programs.identify`. That lookup uses a nonempty `status.app` first and falls back to argv (`Components.swift:269`, `AppStore.swift:343`, `Programs.swift:48` and `:74`). If the terminal's effective argv is only the shell, such as `["/bin/zsh","-l"]`, and `status.app` is absent, the lookup yields a shell key and Chat disappears. The effective argv comes from `foreground.argv` when it is an array, with the terminal's `argv` as the fallback (`Contracts.swift:75`).
- The home screen counts the rows from `AppStore.agentRows()` (`MainView.swift:240–241`). A terminal must be in `terminals`, be live, and have a non-nil `statusWord` (`AppStore.swift:309`). `statusWord` reads the JSON string at `status.state` (`Contracts.swift:68`). With "0 agents", each expected terminal was absent from `terminals`, was not marked live, or had no readable `status.state` string. A missing or null `status` leaves both `statusWord` and `statusApp` nil (`Contracts.swift:68–69`). Losing only `status.app` leaves the count unchanged.

## What was observed

Times are local time on the box.

| Time | Observation |
|---|---|
| 14:13:34 | The phone opens a connection (`herdr-core connect`). |
| until 14:20 | The phone shows 0 agents. |
| 14:20:12 | A fresh `events.subscribe` on the box returns a snapshot with `status.app = "claude-code"` for the agent's terminal. `hc get` agrees. The process for the phone's 14:13 connection is still running. |
| 14:20:45 | After the background/foreground cycle, the phone opens a new connection. Its snapshot restores the agent to the list, and Chat works. |

The fresh snapshot reported the agent correctly. The app's state on the old connection did not reflect that snapshot. The core may have stopped delivering status events to the old subscription even though the connection process was still running.

It is still unknown whether the phone showed 0 agents immediately after connecting at 14:13 or dropped to 0 later, and whether status events or heartbeats continued to reach the old subscription.

## December 1 capture and fix

An approximately 3-minute unframed subscription to herdr-core 0.1.22 captured 3,433 events. Event seq increased by one from `136532` to `139964`. No event carried `machine`. All 19 `status` events had a top-level `status` key in `params.data`. The only explicit nulls were two updates for `t1fb`, followed by that terminal's `finished` event. Every `status` event named a terminal present in the initial snapshot.

All five `labels` events carried only `data.labels`. Replaying the capture through the pre-fix `EventLines` wiped the records for `t188`, `t1c0`, and `t1b8`. The full-replacement branch used a ternary whose `nil` became `JSONValue.null` through `ExpressibleByNilLiteral`, then was wrapped in an optional. That value passed the optional binding and replaced the whole record. As a result, later updates for the erased addresses were dropped. The fix selects the full-replacement branch for `labels` only when `data.record` is non-null. Otherwise it updates only the labels of the existing terminal, preserving its status. Both forms have regression tests (`testLabelsWithoutRecordPreserveTerminalStatus` and `testLabelsWithRecordReplaceTerminalRecord` in `HerdrKitTests.swift`).

Starting from 13 agents, the pre-fix replay ended at 9. With the fix, the same replay preserved all three records and ended at 12. The remaining drop was `t1fb`, whose status was cleared before it finished. Whether the same `labels` bug caused the phone's November 30 "0 agents" incident is unconfirmed. The capture was from a separate unframed subscription. Verification on the phone requires evidence from its own framed connection.

## Where to look

1. **Check the phone's event payloads.** Inspect `labels` around the first disappearance and check what the affected terminal's `status` events carried. For a known terminal, `EventLines.apply` still copies `status`, `records`, and `reported` from `data`. A missing or explicit null `status` clears both `statusWord` and `statusApp` (`EventLines.swift:129`, `JSONValue.swift:15`).
2. **Check the phone's seq filter.** `EventLines.push` skips events whose seq decodes as `uint64` and is at or below the stored seq. It can apply events again once a seq exceeds the stored value, or after a `missed` message replaces the snapshot and supplies a new seq (`EventLines.swift:77–85`).
3. **A missed flush is unlikely on a live subscription.** `flushIfReady` returns before clearing `scheduled` if `onUpdate` is nil (`HerdrClient.swift:557`). `AppStore.wire` always installs `onUpdate`, and its `didSet` queues another `flushIfReady` regardless of `scheduled` (`AppStore.swift:653`, `HerdrClient.swift:501`). The callback starts unset and is cleared by cancellation or client teardown (`HerdrClient.swift:529`, `AppStore.swift:629`).
4. **Check whether the events channel closed.** When `onClose` fires for the current generation and the client is still available, the handler installed by `AppStore.wire` tries to subscribe again. On success, it checks the generation before wiring the replacement and applying its snapshot (`AppStore.swift:659–669`). Whether that path ran on the old connection is unknown.

Credit exhaustion from the client failing to replenish consumed credit is ruled out by the receive path. The client grants 1 MiB when subscribing and returns credit equal to the payload size for every events data frame, including when the frame produces no update (`HerdrClient.swift:299` and `:409`–`:413`).

## How to reproduce without the phone

- Start a separate unframed `hc connect` session on the box and send the two lines below. Keep stdin open while an agent changes state. In the raw event lines, check the shape of `params.data` for `labels` and `status` events, whether their terminals are known from the snapshot or subsequent events, and whether seq falls behind. This checks the payload on a diagnostic subscription. To check delivery on the affected connection, capture the phone's framed event data before `EventLines.push` parses it (`HerdrClient.swift:411` and `:537`).

  ```json
  {"jsonrpc":"2.0","id":0,"method":"hello","params":{"generation":1}}
  {"jsonrpc":"2.0","id":1,"method":"events.subscribe","params":{}}
  ```

- Run `herdr-probe --host <ssh-host> events 3600` while agents start, finish, and change status. This uses the same `HerdrClient` as the app. The probe prints applied events and a final line count. Extend its logging to record `lineCount`, the number of delivered `EventUpdate`s, and each terminal's program key every minute. Compare the terminal state with `hc ls --json` and `hc get <t> --json`.
- To diagnose the issue on the phone, add the line count, applied update count, and last seq to the diagnostics screen. These counters can distinguish a stream that has stopped delivering lines from one that still delivers lines without updating the store.

## Workaround until fixed

Leave the app in the background for more than 8 seconds and then return. The app closes a live connection after 8 seconds in the background. On return it reconnects and reads a fresh snapshot. If you return during a connection attempt, the app cancels that attempt and starts another. Returning also restarts retries after the timeout. A network change resets the 180-second timer. Retries stop after a total of 360 seconds, excluding time between a timeout and the next network change. A manual disconnect, SSH authentication failure or unverified host key blocks automatic reconnection.

## A separate cause of "fewer agents" on the same day

The core on the box was replaced and restarted at 13:40. The incident report records that the agents running before the restart were gone and their terminals came back as shells. That earlier drop in the count was a separate incident.
