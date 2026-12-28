---
id: TASK-14
title: 'Codexの権限の一覧: Full Accessを選べるようにし，余白を直す'
status: Done
assignee: []
created_date: '2026-12-28T05:19:43Z'
updated_date: '2026-12-28T09:53:11Z'
labels:
  - unit:codex-picker
dependencies: []
ordinal: 14000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: Full Accessが一覧に出ない．行が見出しに詰まって表示される
なぜ: 端末を開かないとFull Accessにできず，一覧も読みにくい
終わり: Codexの確認を経てFull Accessにでき，ほかのシートと同じ見た目になる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Full Accessを選ぶと警告が全文出て，承認したときだけ有効になる
- [x] #2 警告の途中で閉じると有効にならない
- [x] #3 一覧がmodeやmodelのシートと同じ見た目になる
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装が終わり，検証中

検証で不合格．幅や日本語によって警告文が欠けるため，固定の警告文に変える修正中

修正が終わり，2回目の検証中

2回目の検証で，確認画面が残ったまま送信するとYesが確定する経路が見つかり，修正中

3回目の検証で安全面は合格．最大文字で案内が警告文を隠す点を直し，再確認中

検証に合格．commitとPRの承認待ち．実際にYesを選んだ後の動作は未確認

PR #27をmerge
<!-- SECTION:NOTES:END -->
