---
id: TASK-15
title: 'Spaces: worktreeをrepoの下に階層で並べる'
status: Done
assignee: []
created_date: '2026-12-29T07:42:40Z'
updated_date: '2026-12-29T22:34:02Z'
labels:
  - unit:space-tree
dependencies: []
ordinal: 15000
---

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 本体のspaceが開いていれば，worktreeのspaceがその下に字下げで並ぶ
- [x] #2 本体のspaceが無ければ，repo名の見出しの下に並ぶ
- [x] #3 gitを読めないときは，今までどおり平らに並ぶ
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
PR #30でmergeし，0.1.0 (164) としてTestFlightに上げた．実機のiPhoneと，実際のMacにつないだ状態は未確認
<!-- SECTION:NOTES:END -->
