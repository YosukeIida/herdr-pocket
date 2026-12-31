---
id: TASK-32
title: '接続: 起動直後の失敗やネットワークの切替から復帰しない'
status: Done
assignee: []
created_date: '2026-12-31T03:10:32Z'
updated_date: '2026-12-31T07:31:35Z'
labels:
  - unit:reconnect
dependencies:
  - TASK-27
  - TASK-31
references:
  - TASK-26
priority: medium
ordinal: 32000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 起動後の最初の接続に失敗すると再試行しない
なぜ: 手で接続し直す必要がある
終わり: 一度つながったMacには期限付きで再試行し，切替にも反応する
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 認証の失敗と手動の切断では再試行しない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
TASK-31のbranchの上で実装中．31のmergeの後に統合する

検証で見つかった問題をworkerが修正中．次は再検証

4件をpstack/all/workにまとめ，2回目の検証中（v2-answers，v2-rest）

2回目の検証: 接続失敗時に通知のタップが残る点と接続テストのビルドをtap3が修正中．ほかは合格

3回目の検証に合格．TASK-27の残り1件を直してからまとめてmergeする

PR #43でmainに入れた．4回目の検証に合格．実機と実際の通知は未確認
<!-- SECTION:NOTES:END -->
