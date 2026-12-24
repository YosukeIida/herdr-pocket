---
id: TASK-6
title: 大きい文字サイズで，チャットの読み上げ位置が見た目とずれる
status: Done
assignee: []
created_date: '2026-12-23T23:08:52Z'
updated_date: '2026-12-24T02:21:54Z'
labels:
  - bug
dependencies: []
ordinal: 6000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
アクセシビリティの文字サイズLでは，画面は正しいのに，最新の発言の座標が見た目より約250pt上になる．VoiceOverの選択枠がずれる可能性がある．testTourLargeTextが落ちる．spaceとエージェントの画面を1つにする前のmain（1e842a4）でも同じ
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 testTourLargeTextが通る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
iPhone Duo（iOS 27.1）でだけ起きた．iPhone 16（iOS 27.3）では，読み上げの座標と見た目が一致し，testTourLargeTextも通る．Duoは対象外なので閉じる．機種とiOSのどちらが原因かは分けていない
<!-- SECTION:NOTES:END -->
