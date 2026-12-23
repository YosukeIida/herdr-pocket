---
id: TASK-1
title: 隠れた端末への入力とクリップボードの書き換えを止める
status: Done
assignee: []
created_date: '2026-12-23T19:29:01Z'
updated_date: '2026-12-23T22:30:16Z'
labels:
  - bug
dependencies: []
priority: high
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
キーボードを出したまま別のpaneやチャットに移ると，入力が隠れた端末に届き続ける．隠れた端末のプログラムはクリップボードも書き換えられる．branch: fix/hidden-terminal-input
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 通知でpaneが替わるとキーボードが閉じる
- [x] #2 チャットから戻った後，キーボードのボタンが1回目のタップで効く
- [x] #3 隠れた端末はクリップボードを書き換えない
<!-- AC:END -->
