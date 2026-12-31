---
id: TASK-30
title: 保存したマシンの一覧が，読めないと空で上書きされる
status: Done
assignee: []
created_date: '2026-12-31T03:10:15Z'
updated_date: '2026-12-31T03:28:09Z'
labels:
  - unit:store
dependencies: []
references:
  - TASK-26
priority: high
ordinal: 30000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: デコードに失敗すると空の配列を保存する
なぜ: 接続先の設定が消える
終わり: 元のデータを残し，読めた分を使う
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 読めないデータを退避し，空で上書きしない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証workerに渡した．次は判定を待ってmergeする
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
読めるマシンを残し，元のデータを別のキーに退避する．前回選んだMacにも戻る（PR #41）
<!-- SECTION:FINAL_SUMMARY:END -->
