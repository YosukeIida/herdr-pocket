---
id: TASK-19
title: 'Home: sub-agentが起動したagentが行に出ない'
status: In Progress
assignee: []
created_date: '2026-12-30T05:19:38Z'
updated_date: '2026-12-31T00:11:41Z'
labels:
  - unit:deep-agents
dependencies:
  - TASK-25
priority: low
ordinal: 19000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 3段目のagentは件数に入るが，ホームの行に出ない
なぜ: 承認待ちで止まっても気付けない
終わり: 何段目のagentも行に出る
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 3段目のagentの行がホームに出る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
保留: TASK-25と同じSpaceTree+Agents.swiftを触るので，25の後

Codexが実装中．TASK-25の版を土台にしている

実装と差分の確認が済み，検証workerに渡した
<!-- SECTION:NOTES:END -->
