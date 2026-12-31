---
id: TASK-29
title: 'TestFlight: アプリにMacのフォルダ名が入る'
status: Done
assignee: []
created_date: '2026-12-31T03:10:15Z'
updated_date: '2026-12-31T03:23:56Z'
labels:
  - unit:paths
dependencies: []
references:
  - TASK-26
priority: high
ordinal: 29000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: Releaseの実行ファイルに個人フォルダのパスが約180件ある
なぜ: 配布先にアカウント名が見える
終わり: 配布前の検査で0件になる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 archiveに個人フォルダのパスが無く，あればuploadの前に止まる
<!-- AC:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ビルド設定でCの__FILE__からフォルダ名を除き，配布前に全ファイルを検査する（PR #39）
<!-- SECTION:FINAL_SUMMARY:END -->
