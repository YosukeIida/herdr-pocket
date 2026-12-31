---
id: TASK-28
title: '通知: 再起動や送信失敗の間の通知が失われる'
status: Done
assignee: []
created_date: '2026-12-31T03:10:15Z'
updated_date: '2026-12-31T03:28:09Z'
labels:
  - unit:notifier
dependencies: []
references:
  - TASK-26
priority: high
ordinal: 28000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: hc eventsの再起動中の変化と，APNsへの送信失敗を取り戻せない
なぜ: 承認待ちに気付けない
終わり: 状態を保存して比べ，失敗した端末にだけ再送する
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 停止中の変化を1回だけ通知し，一時的な失敗は再送する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証workerに渡した．次は判定を待ってmergeする
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
状態を保存して比べ，失敗した端末にだけ再送する（PR #40）．Macで動いているnotifierの入れ替えはTASK-31の後
<!-- SECTION:FINAL_SUMMARY:END -->
