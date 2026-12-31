---
id: TASK-31
title: '通知: 別のMacの同じ番号の端末が開く'
status: Done
assignee: []
created_date: '2026-12-31T03:10:32Z'
updated_date: '2026-12-31T07:31:35Z'
labels:
  - unit:origin
dependencies:
  - TASK-27
  - TASK-28
  - TASK-30
references:
  - TASK-26
priority: high
ordinal: 31000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 通知に端末番号しか無く，接続中のMacの同じ番号を開く
なぜ: 別のagentに回答するおそれがある
終わり: 通知を送ったMacの端末を開き，分からなければ開かない
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Aの通知をBに接続中に開いても，Bの端末を開かない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証workerに渡した．次は判定を待ってmergeする

検証で見つかった2件をworkerが修正中．次は再検証

4件をpstack/all/workにまとめ，2回目の検証中（v2-answers，v2-rest）

2回目の検証: 接続失敗時に通知のタップが残る点と接続テストのビルドをtap3が修正中．ほかは合格

3回目の検証に合格．TASK-27の残り1件を直してからまとめてmergeする

PR #43でmainに入れた．4回目の検証に合格．実機と実際の通知は未確認
<!-- SECTION:NOTES:END -->
