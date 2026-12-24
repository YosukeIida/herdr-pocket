---
id: TASK-3
title: spaceとエージェントの画面を1つにする
status: Done
assignee: []
created_date: '2026-12-23T19:29:01Z'
updated_date: '2026-12-23T23:08:52Z'
labels:
  - feature
dependencies: []
priority: high
ordinal: 3000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
spaceのカードはチャットでもターミナルでもない簡易表示で，エージェントの画面からは別のtabに移れない．spaceを開いたら最後に見ていたpaneの実物を出し，tabの列とpaneの列を同じ画面に並べる．試作: branch proto/one-space-page
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 spaceを開くと，最後に見ていたpaneがチャットかターミナルの続きで出る
- [x] #2 一覧のエージェントから開いても，同じspaceの別のtabへ1タップで移れる
- [x] #3 戻るを1回押すと一覧に戻る
- [x] #4 tabの無いspaceとmodだけのtabでも開ける
<!-- AC:END -->
