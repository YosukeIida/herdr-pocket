---
id: TASK-9
title: 'Chat: ompの会話を表示し，/で候補を出す'
status: In Progress
assignee: []
created_date: '2026-12-28T03:37:16Z'
updated_date: '2027-01-01T00:32:18Z'
labels:
  - unit:omp-chat
dependencies:
  - TASK-7
  - TASK-10
priority: low
ordinal: 9000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: ompの端末にはチャット画面が無く，端末の表示だけになる
なぜ: スマホで会話を読めず，skillも選べない
終わり: ompの会話を読んで返信でき，/で候補を選べる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ompの会話がチャットに表示され，送信できる
- [ ] #2 personalとlabteamのどちらのprofileでも，その端末の会話を表示する
- [x] #3 /でompのcommandとskillが出る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装workerに渡した．PR #23の上に作る

実装が終わり，PR #23の最新に統合して検証中

検証で不合格．実際のompで会話が出ない，候補が別のprofileから取られる，skillの発言が出ない，の3件を修正中

3件の修正が終わり，2回目の検証中

2回目の検証に合格．commitとPRの承認待ち．新規agentのシートは既定のprofileでompを起動する

PR #26をmerge．#2はpersonalだけ実物で確認した．labteamは，試験で起動するとompが古いログを消すため未確認

2027-01-01: userはlabteamとpersonalを使い分けているので，#2は条件に残す．ompを使う頻度は低いため，優先度をLowにした．複数のprofileの見分けは自動テスト（ompFollowsTheTTYAndOpenDatabase，ompCommandsUseTheTerminalsProfile）で確認済み．次にlabteamでompを使うときに，アプリでその会話と/の候補が出るかを見る
<!-- SECTION:NOTES:END -->
