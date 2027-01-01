---
id: TASK-12
title: 起動時の確認で止まったCodexを「Needs you」にする
status: In Progress
assignee: []
created_date: '2026-12-28T04:54:50Z'
updated_date: '2027-01-01T02:21:26Z'
labels:
  - unit:startup-prompt
dependencies: []
priority: low
ordinal: 12000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: Codexがフォルダの信頼確認で止まっても，入力待ちとして表示されない
なぜ: 気付けないので，作業が始まらないまま放置される
終わり: 一覧・チャット・通知で気付けて，チャットから答えられる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 信頼確認で止まったCodexが一覧でNeeds youになる
- [ ] #2 チャットに質問と選択肢が出て，選ぶと進む
- [ ] #3 アプリを閉じていても通知が1回だけ届く
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Codexの実装が終わり，検証中

画面を定期的に読む方式はやめ，hcのrecords（startup/trust）を読む方式で作り直し中

recordsを読む方式で実装が終わり，検証中

検証に合格．commitとPRの承認待ち

PR #25をmerge．#2の実物での回答と，#3の実機への通知の到着は未確認

2027-01-01: 急がないので残す（user）．確認の手順: Macで新しいgitのフォルダを2つ作る．#2は，1つ目のフォルダでCodexをHerdr appから起動し，アプリのチャットに出た信頼の確認に答えて，Codexが進むかを見る．#3は，アプリを閉じてから2つ目のフォルダでCodexを起動し，通知が1回だけ届くかを見る．普段，新しいrepoやworktreeでCodexを起動して信頼の確認が出たときに見てもよい
<!-- SECTION:NOTES:END -->
