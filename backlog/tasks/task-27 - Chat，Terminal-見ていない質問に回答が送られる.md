---
id: TASK-27
title: 'Chat，Terminal: 見ていない質問に回答が送られる'
status: In Progress
assignee: []
created_date: '2026-12-31T03:10:15Z'
labels:
  - unit:answers
dependencies: []
references:
  - TASK-26
priority: high
ordinal: 27000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 画面を読み直さずにキーを送り，送信に失敗すると本文とEnterを打ち込む
なぜ: 見ていない承認を通すおそれがある
終わり: 表示中の質問と一致するときだけ送る
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 質問が変わったとき，読めないとき，通信が切れたときは何も送らない
<!-- AC:END -->
