# Switching between Chat and the terminal, and between a tab's panes

2026-12-24. Replaces the "Show terminal" / "Show chat" menu items and the app-wide choice of [2026-12-04](2026-12-04_chat-composer-and-session-meta-design.md).

## What changed

- One button at the top right switches between Chat and the terminal. A round trip is 2 taps (it was 4).
- Both views stay in memory while the agent's page is open: draft, images, scroll place, open steps, zoom and "Fit to phone" survive a switch.
- The choice is remembered per terminal, in `view.<machine id>`. An agent never switched opens in Chat. A space's card previews the view it opens.
- The bar's second line reads "space › tab". The folder path is in the ••• menu.
- A tab with two or more panes gets a strip under the bar: each pane's place in the desktop's split, name and status. One tap moves there; Back still leaves the page, and the space shows the card of the pane last looked at.

## How it works

| Part | Decision |
|---|---|
| Keeping views | Each is made when first shown, then hidden by opacity. No tap or VoiceOver reaches a hidden one |
| Hidden terminal | Stays attached, without focus. "Fit to phone" gives the desktop its size back and is applied again on return |
| Hidden chat | Stops polling the transcript, the question and the permission mode. A read cancelled midway is dropped, or its messages would show twice |
| Keyboard | Closes on a switch. No view follows it down, so nothing that was being read moves |
| Seen | Only the pane on screen is marked seen, never one that merely re-attached |
| Pane places | Computed from the layout's weights. Pixel sizes are read against an assumed 1200 × 800 window, because the layout doesn't hold the window's size |
| Pane names | Sub-agent name, telling title, terminal name, program; numbered from the second alike. Home and notifications keep their names |
| Notifications | One about a pane of the tab on screen moves there in place |

## Not used

- A segmented control in the bar: at 390 pt the name and the second line no longer fit.
- The terminal as a pushed page: Back would take two taps to reach the list.
- A horizontal swipe: the terminal uses it to pan and select.
- Moving the state out of the views: every open step and scroll place would need its own storage.
