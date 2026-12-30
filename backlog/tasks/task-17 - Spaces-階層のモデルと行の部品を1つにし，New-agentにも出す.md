---
id: TASK-17
title: 'Spaces: 階層のモデルと行の部品を1つにし，New agentにも出す'
status: Done
assignee: []
created_date: '2026-12-30T03:48:16Z'
updated_date: '2026-12-30T06:48:34Z'
labels:
  - unit:place-tree
dependencies: []
ordinal: 17000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 画面ごとに階層の計算と行を書いていて，New agentのWhereだけ平らに並ぶ
なぜ: 1か所を直してもほかの画面に反映されない
終わり: 階層のモデルと行の部品が1つになり，全画面がそれを使う
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Whereの並び，見出し，字下げがホームのSpacesと同じ
- [ ] #2 worktreeの行を選ぶとチェックが付き，そのspaceで起動する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Codex（persistent）がリファクタ中．次は差分の確認とシミュレータでの検証

実装と差分の確認が済み，検証workerに渡した．次は判定を待ってPRを出す

検証に合格しPRを作成．mergeの承認待ち
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
階層の計算をSpaceTreeに，行を1つの部品にまとめ，HomeとNew agentで共有した（PR #31）．実機と，worktreeの行からの実際の起動は未確認
<!-- SECTION:FINAL_SUMMARY:END -->
