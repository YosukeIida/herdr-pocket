---
id: TASK-27
title: 'Chat，Terminal: 見ていない質問に回答が送られる'
status: Done
assignee: []
created_date: '2026-12-31T03:10:15Z'
updated_date: '2026-12-31T07:31:35Z'
labels:
  - unit:answers
dependencies: []
references:
  - TASK-26
priority: high
ordinal: 27000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: 画面を読み直さずにキーを送り，送信に失敗すると本文とEnterを打ち込む
なぜ: 見ていない承認を通すおそれがある
終わり: 表示中の質問と一致するときだけ送る
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 質問が変わったとき，読めないとき，通信が切れたときは何も送らない
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証workerに渡した．次は判定を待ってmergeする

検証で見つかった問題をworkerが修正中．次は再検証

4件をpstack/all/workにまとめ，2回目の検証中（v2-answers，v2-rest）

2回目の検証で3件（長いプランの本文が出ない，テストのビルド，PCで入力中の自由記述）．answers3が修正中

3回目: スクロールした長いプランの承認が送れない点をanswers4が修正中

PR #43でmainに入れた．4回目の検証に合格．実機と実際の通知は未確認
<!-- SECTION:NOTES:END -->
