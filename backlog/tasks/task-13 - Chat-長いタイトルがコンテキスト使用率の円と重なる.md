---
id: TASK-13
title: 'Chat: 長いタイトルがコンテキスト使用率の円と重なる'
status: Done
assignee: []
created_date: '2026-12-28T05:17:39Z'
updated_date: '2026-12-28T09:53:11Z'
labels:
  - unit:title-ring
dependencies: []
ordinal: 13000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: チャット上部の長いタイトルが，コンテキスト使用率の円の下に入り込む
なぜ: タイトルも使用率も読みにくい
終わり: タイトルが円の手前で省略される
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 円が後から表示されても，長いタイトルと重ならない
- [x] #2 短いタイトルと，円の無い画面の表示が変わらない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
原因は戻るスワイプの取り消し後にバーが理想幅を割り当てること．修正と試験が終わり，commitとPRの承認待ち

PR #24をmerge
<!-- SECTION:NOTES:END -->
