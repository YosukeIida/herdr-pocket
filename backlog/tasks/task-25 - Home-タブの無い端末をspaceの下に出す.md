---
id: TASK-25
title: 'Home: タブの無い端末をspaceの下に出す'
status: Done
assignee: []
created_date: '2026-12-30T23:28:51Z'
updated_date: '2026-12-31T00:11:41Z'
labels:
  - unit:tabless
dependencies: []
priority: medium
ordinal: 25000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: Herdr appのタブに入っていない端末が，作業中のrepoのspaceと離れて「Other terminals」に出る
なぜ: 分類がタブと親の記録だけを見ている
終わり: 同じrepoのspaceの下に出て，どこにも当てはまらない端末だけが「Other terminals」に残る
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 同じrepoのspaceの下に出る
- [x] #2 どのspaceにも当てはまらない端末は「Other terminals」に残る
- [x] #3 シミュレータの画面で確認している
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
TASK-23とまとめて検証workerに渡した．次は判定を待つ
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
タブの無い端末を，label・checkout・repo・フォルダの順でspaceに結び付けて出す（PR #37）．実際の接続とiPadは未確認
<!-- SECTION:FINAL_SUMMARY:END -->
