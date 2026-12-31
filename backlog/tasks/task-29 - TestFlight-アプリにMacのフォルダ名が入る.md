---
id: TASK-29
title: 'TestFlight: アプリにMacのフォルダ名が入る'
status: In Progress
assignee: []
created_date: '2026-12-31T03:10:15Z'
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
- [ ] #1 archiveに個人フォルダのパスが無く，あればuploadの前に止まる
<!-- AC:END -->
