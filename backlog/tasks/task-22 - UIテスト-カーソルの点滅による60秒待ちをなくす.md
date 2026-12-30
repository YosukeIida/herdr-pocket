---
id: TASK-22
title: 'UIテスト: カーソルの点滅による60秒待ちをなくす'
status: Done
assignee: []
created_date: '2026-12-30T18:28:29Z'
updated_date: '2026-12-30T19:01:51Z'
labels:
  - unit:caret-blink
dependencies: []
priority: medium
ordinal: 22000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 端末のキーボードを出した後，UIテストの操作が毎回約60秒待つ
なぜ: SwiftTermのカーソルの点滅が終わらず，XCUITestがアイドルを待ち続ける．点滅を止めると約1秒．testLeavingTheTerminalDropsItsKeyboardは265秒
終わり: デモモードのUIテストだけ点滅を止め，実際の利用では点滅したまま
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 該当のUIテスト2件で60秒待ちが起きない
- [x] #2 通常の起動ではカーソルが点滅する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Codexのworker（caret-blink）が実装中

PR #36 をmergeした．UIテスト74件成功，最長の待ちは6秒．配布版には影響しない
<!-- SECTION:NOTES:END -->
