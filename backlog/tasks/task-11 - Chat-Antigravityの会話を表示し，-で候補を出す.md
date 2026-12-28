---
id: TASK-11
title: 'Chat: Antigravityの会話を表示し，/で候補を出す'
status: Done
assignee: []
created_date: '2026-12-28T03:42:51Z'
updated_date: '2026-12-28T22:32:38Z'
labels:
  - unit:agy-chat
dependencies:
  - TASK-7
  - TASK-10
ordinal: 11000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: Antigravityの端末にはチャット画面が無く，端末の表示だけになる
なぜ: スマホで会話を読めず，skillも選べない
終わり: Antigravityの会話を読んで返信でき，/で候補を選べる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 agyの会話がチャットに表示され，送信できる
- [x] #2 /でagyのcommandとskillが出る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
方式はTASK-10のnotesにある．起動後に足したskillは/newまで使えない

実データの構造を測定してから，Codexが実装中（omp・opencodeの差分が土台）

実装が終わり，agyを起動しない範囲を検証中．実機の確認には信頼の許可が必要

既存18会話での確認はほぼ合格．小さな不具合3件を修正中．実機の確認は信頼の許可待ち

不具合3件の修正を18会話で確認し合格．残りは実際のagyでの確認（信頼の許可待ち）

検証に合格しPRを作成．mergeの承認待ち

PR #29をmerge
<!-- SECTION:NOTES:END -->
