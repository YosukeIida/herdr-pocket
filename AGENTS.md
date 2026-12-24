# herdr-pocket

- Run `swift test --package-path Packages/HerdrKit` before every commit, docs-only ones included.
- Target screens: iPhone 16 and 17 sizes. Run UI tests on one of those; the foldable iPhone Duo is not supported, so don't test on it or adjust layouts for it.
- `scripts/bundle-mods.sh` runs unsandboxed before every build; read any change to it before building.
- Run Codex reviews in a read-only sandbox with no edits. Save Codex's final answer to `docs/reviews/<date>-<unit>-codex.md`, not the session log, which carries home paths and private instructions into this public repo.
- Check the license before reusing code from another app, and note the source in any file that reuses it.
- Upstream `zzulanas/herdr-ios` (Apache-2.0): changes we want upstream go as PRs from a branch, not from `main`.
