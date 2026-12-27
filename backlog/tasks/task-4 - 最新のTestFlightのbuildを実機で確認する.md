---
id: TASK-4
title: 最新のTestFlightのbuildを実機で確認する
status: In Progress
assignee: []
created_date: '2026-12-23T19:29:01Z'
updated_date: '2026-12-27T06:26:45Z'
labels:
  - check
dependencies: []
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
シミュレータでは確認できない項目を，iPhoneで確認する．

確認済み（0.1.0 (126)，2026-12-27）:
- カメラで撮影して添付
- モデルのシートでUltracodeを切り替え
- 19MBのファイルの送信（Macに届いたファイルが元と一致．回線の種類は未確認）
- 22MBのファイルは添付されず，上限のエラーが出る

確認済み（0.1.0 (132)，2026-12-27）:
- 変更一覧の表示とファイルの検索

残り:
- 携帯回線での20MB近いファイルの送信
- 作業中のClaude CodeとCodexへの画像の送信とmodelの変更
- 隠れた端末がクリップボードを書き換えないこと
- Fit to phoneの復元
- 再接続
- VoiceOver
- spaceを開いてtabとpaneを移ること
- 本物のmodが入ったtab
- アプリ内の通知のタップ
<!-- SECTION:DESCRIPTION:END -->
