---
id: TASK-33
title: 初期設定と文字の見やすさ
status: Done
assignee: []
created_date: '2026-12-31T03:10:32Z'
updated_date: '2026-12-31T07:31:35Z'
labels:
  - unit:setup
dependencies:
  - TASK-27
  - TASK-31
references:
  - TASK-26
priority: medium
ordinal: 33000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 不正なポートが22に変わり，通知の確認が終わらず，薄い文字が読みにくい
なぜ: 設定で行き詰まる
終わり: 入力を検証し，文字のコントラストを4.5:1以上にする
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 不正なポートを保存せず，通常の文字が4.5:1以上になる
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
TASK-31のbranchの上で実装中．31のmergeの後に統合する

検証で見つかった問題をworkerが修正中．次は再検証

修正済み．27，31，32の修正とまとめて再検証する

4件をpstack/all/workにまとめ，2回目の検証中（v2-answers，v2-rest）

2回目の検証: 接続失敗時に通知のタップが残る点と接続テストのビルドをtap3が修正中．ほかは合格

3回目の検証に合格．TASK-27の残り1件を直してからまとめてmergeする

PR #43でmainに入れた．4回目の検証に合格．実機と実際の通知は未確認
<!-- SECTION:NOTES:END -->
