# herdr-pocket

A native iPhone and iPad client for herdr-core: read and answer Claude Code and Codex sessions as chat, preview the box's files, and see every agent's state, while the desktop uses the Herdr app on the same herdr-core. The app talks to herdr-core only over SSH, with no resident server or third-party relay. It is a fork of `zzulanas/herdr-ios` (`upstream`); `origin` is `YosukeIida/herdr-pocket`. Why this base was chosen is in `docs/2026-11-01_existing-apps-and-orca-mobile-survey.md`.

## Checks

Run `swift test --package-path Packages/HerdrKit` before every commit, docs-only ones included. Besides HerdrKit's unit tests, `RepoConventionsTests` checks the repo rules a script can see.

## Building

Develop against the iOS simulator on the Mac. The build command and the layout are in README ("Build and run", "Layout"). `scripts/bundle-mods.sh` runs unsandboxed before every build; read any change to it before building. Agents get the devshell from dotfiles' agent-switch shims, which load direnv when `claude` or `codex` starts in the repo.

## Language

English is the source of truth; the tests keep Japanese out of everything but `docs/` and the `<name>.ja.md` translations. Write commit messages and `docs/` in English too, except Codex reviews, which stay as Codex wrote them. Update a translation in the same change as its English file.

## How work is done (the sandwich)

1. Design and implementation: Claude Opus 5.5 (`claude-opus-5-5`).
2. Review: Codex `gpt-6.1-sol`, effort medium. Any Codex account. Review only, read-only sandbox, no edits. Save Codex's final answer to `docs/reviews/<date>-<unit>-codex.md`, not the session log, which carries home paths and private instructions into this public repo.
3. Judgement: Claude Opus 5.5. For each finding, decide fix or no fix and why (`docs/reviews/<date>-<unit>-judgement.md`), and send the fixes back to step 1.

When Codex credits run out, do not skip the review: list the unit in `docs/reviews/PENDING.md` and continue with work that does not depend on it.

## Prior art

- Upstream `zzulanas/herdr-ios` (Apache-2.0): changes we want upstream go as PRs from a branch, not from `main`.
- Heeler, HerdrChat, Ovis and Collie are compared in the survey above; Orca Mobile (`stablyai/orca`) and opencode are references for chat behaviour. Check each license before reusing code, and note the source in any file that reuses it.
