# Switching between Chat and the terminal, and between a space's tabs and panes

2026-12-24. Replaces the "Show terminal" / "Show chat" menu items and the app-wide choice of [2026-12-04](2026-12-04_chat-composer-and-session-meta-design.md).

## What changed

- One button at the top right switches between Chat and the terminal. A round trip is 2 taps (it was 4).
- Both views stay in memory while the agent's page is open: draft, images, scroll place, open steps, zoom and "Fit to phone" survive a switch.
- Chat and Terminal share the draft and pending send for each machine and terminal. Both read the screen before sending an agent a message or a numbered answer. The read and send are separate RPCs, so the screen can still change between them. Only a plain shell receives raw text followed by Enter. Retrying a timed-out agent request this way could submit it twice or approve a new prompt.
- A numbered dialog runs from its heading or outer rule through the final option and its wrapped lines. The check includes the command, file, plan or folder above the question. It skips the footer and earlier conversation. When Claude Code cuts off a plan at ↓, the app shows and compares the visible steps above the solid rule. If the opening dashed line is missing, the app requests up to 2,000 lines of terminal history. Chat and Terminal warn above the choices if either end is missing or the app cannot find the subject of the approval. The app compares the visible dialog, process ID, turn, and status message. Changes confined to hidden lines can escape detection.
- A timeout leaves the result unknown. The app never retries automatically. A new tap checks the question again. Both views ignore taps during delivery and after a successful answer to the same question.
- The choice is remembered per terminal, in `view.<machine id>`. An agent never switched opens in Chat. On iPad a space's card previews the view it opens.
- On a phone a space opens straight on the pane last looked at, live, in the view it was left in. It has no page of its own unless it holds no terminal.
- A space with two or more tabs gets a row of them under the bar, whichever list the page was opened from.
- The bar's second line names the space, and the tab too when the space has only one. The folder path is in the ••• menu.
- A tab with two or more panes gets a strip under the bar: each pane's place in the desktop's split, name and status. One tap moves there. Back leaves the page for the list. The last tab and pane are remembered in `view.<machine id>` too.

## How it works

| Part | Decision |
|---|---|
| Keeping views | Each is made when first shown, then hidden by opacity. No tap or VoiceOver reaches a hidden one |
| Hidden terminal | Stays attached, without focus. "Fit to phone" gives the desktop its size back and is applied again on return |
| Hidden chat | Stops polling the transcript, the question and the permission mode. A read cancelled midway is dropped, or its messages would show twice |
| Keyboard | Closes on a switch. No view follows it down, so nothing that was being read moves |
| Seen | Only the pane on screen is marked seen, never one that merely re-attached |
| A tab without a terminal | Its mod opens in a sheet over the page |
| iPad | A space still shows its panes side by side; an agent's page has the same rows as on a phone |
| Pane places | Computed from the layout's weights. Pixel sizes are read against an assumed 1200 × 800 window, because the layout doesn't hold the window's size |
| Pane names | Sub-agent name, telling title, terminal name, program; numbered from the second alike. Home and notifications keep their names |
| Notifications | One about a pane of the space on screen moves there in place |

## Not used

- A segmented control in the bar: at 390 pt the name and the second line no longer fit.
- The terminal as a pushed page: Back would take two taps to reach the list.
- Keeping the space's paged cards on a phone: a still preview, neither Chat nor the terminal, and one more tap before anything can be done.
- A horizontal swipe: the terminal uses it to pan and select.
- Moving the state out of the views: every open step and scroll place would need its own storage.
