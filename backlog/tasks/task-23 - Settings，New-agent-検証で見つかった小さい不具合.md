---
id: TASK-23
title: 'Settings，New agent: 検証で見つかった小さい不具合'
status: In Progress
assignee: []
created_date: '2026-12-30T18:28:29Z'
updated_date: '2026-12-30T23:40:13Z'
labels:
  - unit:ui-leftovers
dependencies: []
priority: low
ordinal: 23000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: マシン行のスワイプの「Remove」が赤でなくアクセント色．New agentで「New space in a folder」を選んでもフォルダ欄にフォーカスが入らない．最大の文字サイズでSettingsのマシンのアイコンがアドレスに接し，modのpaneのアイコンが欠ける
なぜ: デザイン統一の前からある
終わり: 4つとも直り，シミュレータで確認できている
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 4つとも修正後の画面がある
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
4件とも直り，差分と画面を確認した．次はTASK-25と一緒に検証workerに渡す
<!-- SECTION:NOTES:END -->
