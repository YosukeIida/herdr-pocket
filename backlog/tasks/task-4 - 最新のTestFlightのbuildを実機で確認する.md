---
id: TASK-4
title: 最新のTestFlightのbuildを実機で確認する
status: In Progress
assignee: []
created_date: '2026-12-23T19:29:01Z'
updated_date: '2027-01-01T02:21:26Z'
labels:
  - check
dependencies: []
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
シミュレータでは確認できない項目を，iPhoneで確認する．実装は終わっていて，残りは実機での確認だけである．

#1〜#4は0.1.0 (126)，#5は0.1.0 (132)で，2026-12-27に確認した．#2は，Macに届いたファイルが元と一致した（回線の種類は未確認）．残りは0.1.0 (132)以降で確認する．
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 カメラで撮影して添付できる
- [x] #2 19MBのファイルを送信できる
- [x] #3 22MBのファイルは添付されず，上限のエラーが出る
- [x] #4 モデルのシートでUltracodeを切り替えられる
- [x] #5 変更一覧の表示とファイルの検索ができる
- [ ] #6 再接続すると，チャットの続きが表示される
- [ ] #7 作業中のClaude CodeとCodexに画像を送り，modelを変えられる
- [ ] #8 アプリ内の通知をタップすると，該当するチャットが開く
- [ ] #9 携帯回線で20MB近いファイルを送信できる
- [ ] #10 隠れた端末がクリップボードを書き換えない
- [ ] #11 Fit to phoneを解除すると，元の大きさに戻る
- [ ] #12 VoiceOverで操作できる
- [ ] #13 spaceを開いてtabとpaneを移れる
- [ ] #14 本物のmodが入ったtabを開ける
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2027-01-01: userが0.1.0 (265)を実機で確認した．#6〜#14のどれを見たかは未確認なので，チェックは付けていない
<!-- SECTION:NOTES:END -->
