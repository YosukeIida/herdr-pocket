# Feature Specification: Chat design base

**Feature Branch**: `none` (drawn on `feat/compact-composer`)

**Created**: 2026-12-25

**Status**: Draft

**Input**: User description: "Merge the design in the screenshots with claude-ios-ui, draw it as a stage 2 mock, and use it as the base for later design work."

## What it is built from

| Source | What we take |
|---|---|
| The owner's screenshots of the Claude app (Code tab, dark, 2026-12-25) | The one-row message box, the open box, the Model sheet with Effort, Ultracode and More models, the pill with changed lines |
| `bryanrg22/claude-ios-ui` (MIT, commit 449bf9d, the app as of October 2026) | What the screenshots do not show: the sheet behind `+` (camera, recent photos, rows below) and the Effort page. Layout only, no code |
| This app | Colours, type, header, fold row, question card, mode sheet, menus |

Where they disagree, the screenshots win over claude-ios-ui, and the app's own colours and type win over both. We take placement and interaction, not Claude's logo or terracotta.

Left out: the bottom tabs (this app moves between agents from Home), the microphone (the owner's choice), and the running tasks row (the app has no such data).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Read with the most room, write when needed (Priority: P1)

The owner reads an agent's reply on a phone. The message box takes one row. Tapping it opens the second row with the mode, model and effort.

**Why this priority**: Reading is what the page is used for most.

**Independent Test**: Open a chat, scroll, tap the box, type, send, and watch the box close.

**Acceptance Scenarios**:

1. **Given** an empty box without focus, **When** the chat is shown, **Then** the box is one row with `+`, the text and send.
2. **Given** the closed box, **When** the owner taps the text, **Then** the box opens and shows the mode and the model with its effort.
3. **Given** a draft or an attached image, **When** the keyboard leaves, **Then** the box stays open.
4. **Given** a working agent and an empty box, **When** the chat is shown, **Then** Stop takes the place of send.

---

### User Story 2 - Choose the model and effort (Priority: P1)

The owner opens the Model sheet from the chip, before or after the first message, and chooses a model by its versioned name, an effort, Ultracode or an older model.

**Why this priority**: The model decides cost and quality, and a new session needs it first.

**Independent Test**: In a new session, open the sheet and choose another model; the chip shows it.

**Acceptance Scenarios**:

1. **Given** a new session, **When** the owner taps the chip, **Then** the sheet lists the models Claude Code offers, with the current one checked.
2. **Given** the sheet, **When** the owner chooses a model, **Then** the sheet closes, the chip changes and a toast says it is also the default for new sessions.
3. **Given** an agent that waits for an answer, **When** the sheet is open, **Then** the choices are off and a note says why.

---

### User Story 3 - Attach photos and files (Priority: P2)

The owner taps `+` and picks a recent photo, takes one, or opens the photo or file picker.

**Why this priority**: Attaching photos works today; this shortens it and adds files.

**Independent Test**: Tap `+`, tap a recent photo, add it, send.

**Acceptance Scenarios**:

1. **Given** the Add sheet, **When** the owner taps a recent photo, **Then** it is checked and a button adds it.
2. **Given** a failed upload, **When** the toast appears, **Then** the text and all attachments are still in the box.
3. **Given** a file over 20 MB, **When** the owner picks it, **Then** it is not added and a toast gives its size and the limit.

### Edge Cases

- No model is known yet: the chip says "Model" and still opens the sheet.
- The model list cannot be read: the sheet shows the four families without versions, and no More models.
- Photo access is refused: the recent photos are not shown; Camera, All photos and Files stay.

## Screens

Everything here is built (2026-12-25). Later designs mark what the app does not have yet as "proposed".

| Screen | User stories | Visible states | Mock |
|---|---|---|---|
| Chat | US1 | box closed, steps open, new session, context popover, working, agent asks, Changes pill | [mock](mock/index.html#Chat) |
| Message box, open | US1, US3 | empty, draft, sending, images, a file, uploading, failed | [mock](mock/index.html#Chat-Focused) |
| Model sheet | US2 | models, effort, more models, switched, Ultracode off and on | [mock](mock/index.html#Model) |
| Mode sheet | US1 | the four modes | [mock](mock/index.html#Mode) |
| Add sheet | US3 | recent photos, one picked, system pickers | [mock](mock/index.html#Add) |
| More menu | US1 | menu, path copied, Files, Changes | [mock](mock/index.html#Chat-More) |

## Screen questions

The owner answered all four on 2026-12-25.

| ID | Screen | Question | Decision | FR / user story |
|---|---|---|---|---|
| SQ-1 | [Model](mock/index.html#sq-1) | The transcript does not record Ultracode. What does the switch show? | Off until this app turns it on; it sends `/effort ultracode on` or `off`. Remembered per agent process, because the command holds for one session | FR-005 / US2 |
| SQ-2 | [Add](mock/index.html#sq-2) | Does `+` open this sheet, or the photo picker directly as today? | The sheet: `+` is for photos and files. Recent photos show after the owner allows photo access | FR-006 / US3 |
| SQ-3 | [Add-Files](mock/index.html#sq-3) | Which files can be attached, and how large? | Any file up to 20 MB. One write to the machine takes 8 MB, so larger files go in 4 MB pieces | FR-006 / US3 |
| SQ-4 | [Chat](mock/index.html#sq-4) | Does the chat show a Changes pill after an answer? | Yes, below the last answer when files have uncommitted changes; it opens the existing Changes sheet | FR-007 / US1 |

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: The message box MUST be one row while it has no focus, no draft, no image and no sheet opened from it.
- **FR-002**: The open box MUST show the mode, the model and the effort next to `+` and send.
- **FR-003**: The model chip MUST be available before the first message.
- **FR-004**: The Model sheet MUST name models with their versions when the machine provides them.
- **FR-005**: The Model sheet MUST offer Effort, Ultracode and More models below the models.
- **FR-006**: `+` MUST offer the camera, recent photos, all photos and files of up to 20 MB.
- **FR-007**: When files changed, the chat MUST show how many lines changed below the last answer and open the changes from there.
- **FR-008**: Colours and type MUST come from the app's tokens in both themes.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: At rest the message box takes 56 px of height, about half of the open box.
- **SC-002**: Changing the model takes three taps from the closed box: the box, the chip, the model.
- **SC-003**: Attaching a recent photo takes three taps from the closed box: `+`, the photo, Add.
- **SC-004**: Every later change to the chat page starts from this mock and changes it in the same pull request.

## Assumptions

- The mock is changed only in `mock/gen.py`; `mock/index.html` is built from it. Colours are read from `App/Sources/UI/Theme.swift` at build time. Sizes are written in both places and must be changed together.
- The page is drawn at 390 × 844. The target phones are the iPhone 16 and 17 sizes.
- The current Claude app's `+` menu, Effort page, light theme and animations have not been compared: there are no screenshots of them.
