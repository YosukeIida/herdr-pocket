---
id: TASK-8
title: 'Chat: opencodeの会話を表示し，/で候補を出す'
status: Done
assignee: []
created_date: '2026-12-28T03:37:16Z'
updated_date: '2026-12-28T22:32:38Z'
labels:
  - unit:opencode-chat
dependencies:
  - TASK-7
  - TASK-10
ordinal: 8000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: opencodeの端末にはチャット画面が無く，端末の表示だけになる
なぜ: スマホで会話を読めず，skillも選べない
終わり: opencodeの会話を読んで返信でき，/で候補を選べる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 TUIで動くopencodeの会話がチャットに表示され，送信できる
- [x] #2 同じフォルダに複数のsessionがあっても，その端末の会話を表示する
- [x] #3 /でそのフォルダのcommandとskillが出る
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
ompの差分を土台に，Codexが実装中

実装が終わり，検証中

検証で不合格．既定の設定で返答とtoolが出ない（session_part表を読んでいない），停止が効かない，/undoの後の表示，を修正中

2回目の検証は，返答が始まる前の停止だけ不合格．修正中

返答前の停止の修正が終わり，3回目の検証中

検証に合格．既知の制限: 新しい会話の題名が付く前（約2〜8秒）に停止すると，次の送信とつながる．ompのPRの後にcommitとPRの承認を求める

検証に合格しPRを作成．mergeの承認待ち

PR #28をmerge
<!-- SECTION:NOTES:END -->
