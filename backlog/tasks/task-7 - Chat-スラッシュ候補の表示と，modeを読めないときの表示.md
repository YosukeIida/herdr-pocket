---
id: TASK-7
title: 'Chat: スラッシュ候補の表示と，modeを読めないときの表示'
status: Done
assignee: []
created_date: '2026-12-28T03:27:59Z'
updated_date: '2026-12-28T05:32:35Z'
labels:
  - unit:slash-mode
dependencies: []
references:
  - /private/tmp/claude-501/s/174600974294/scratchpad/brief-slash-mode.md
ordinal: 7000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: チャットで/を打っても候補が出ない．modeの読み取りに失敗すると⇧⇥が表示される
なぜ: skillの名前を覚えていないと使えず，今のmodeも分からない
終わり: 候補から選んで入力でき，⇧⇥が表示されない
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 /を打つとClaude Codeの候補が出て，選ぶと入力欄に入る
- [x] #2 modeの読み取りに失敗しても，前に読めたmodeが残る
- [x] #3 HerdrKitの試験と，追加したUIテストが通る
- [x] #4 Codexのチャットでも/でskillの候補が出て，選ぶと$skill名が入る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Codexの実装を検証workerに渡した．次は判定を待つ

Codexのskillも対象に加えた．今の検証が終わったら実装workerに渡す

検証で不合格（一覧がキーボード側に開く，試験1件の失敗）．修正とCodexのskill対応を実装workerが進めている．次は再検証

修正とCodexのskill対応の実装が終わり，2回目の検証中

2回目の検証に合格．ownerに聞いている: commitしてPRを出してよいか

PR #23を作成．mergeはowner

PR #23をmainにmergeした．実機での確認は未実施
<!-- SECTION:NOTES:END -->
