---
id: TASK-26
title: 'fork元: 分岐後の13件を取り込むか決める'
status: Done
assignee: []
created_date: '2026-12-30T23:29:33Z'
updated_date: '2026-12-30T23:40:13Z'
labels:
  - unit:upstream-survey
dependencies: []
priority: medium
ordinal: 26000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: fork元のzzulanas/herdr-iosに，分岐後の13件のPRが入っている
なぜ: 接続や通知の不具合の修正を逃しているかもしれず，放っておくほど取り込みにくくなる
終わり: 1件ずつ，取り込む・考え方だけ使う・見送るが根拠つきで決まる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 13件すべてに判定と根拠がある
- [x] #2 modsの対応が両者でどう違うか分かる
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
13件と#16を調査．10件は考え方を使って書き直す，4件（Review cards）は見送りを推奨．modsの実行機能は分岐前から両方にあり，取り込むものは無い．採否はownerの判断待ち
<!-- SECTION:FINAL_SUMMARY:END -->
