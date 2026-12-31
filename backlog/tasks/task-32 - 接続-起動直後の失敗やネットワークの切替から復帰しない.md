---
id: TASK-32
title: '接続: 起動直後の失敗やネットワークの切替から復帰しない'
status: To Do
assignee: []
created_date: '2026-12-31T03:10:32Z'
labels:
  - unit:reconnect
dependencies:
  - TASK-27
  - TASK-31
references:
  - TASK-26
priority: medium
ordinal: 32000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 起動後の最初の接続に失敗すると再試行しない
なぜ: 手で接続し直す必要がある
終わり: 一度つながったMacには期限付きで再試行し，切替にも反応する
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 認証の失敗と手動の切断では再試行しない
<!-- AC:END -->
