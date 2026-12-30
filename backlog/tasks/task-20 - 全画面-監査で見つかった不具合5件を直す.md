---
id: TASK-20
title: '全画面: 監査で見つかった不具合5件を直す'
status: Done
assignee: []
created_date: '2026-12-30T06:48:26Z'
updated_date: '2026-12-30T18:28:29Z'
labels:
  - unit:ui-bugs
dependencies: []
priority: high
ordinal: 20000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 通知設定のシートが勝手に閉じる，キーボードを隠すボタンが矢印キーに重なる，ダークの主ボタンの文字が読みにくい，Changesの追加行の色が画面で違う，Kimiのアイコンがライトで消える
なぜ: 通知の設定が最後まで進められず，ほかも操作や判読を妨げる
終わり: 5件とも直り，シミュレータで確認できている
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 通知設定のシートが開いたままになる
- [x] #2 5件とも修正後の画面がある
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
PR #32をmergeした．残り2つ: キーがHide keyboardに重なる描画（端末の見た目の変更で解消する見込み），ダークのStartの矢印が白い

残り2つはPR #35で解消（キーの重なり，Startの矢印）．PR #32の分は0.1.0 (181) で配布済み
<!-- SECTION:NOTES:END -->
