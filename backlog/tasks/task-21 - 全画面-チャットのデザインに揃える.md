---
id: TASK-21
title: '全画面: チャットのデザインに揃える'
status: Done
assignee: []
created_date: '2026-12-30T06:48:26Z'
updated_date: '2026-12-30T18:28:29Z'
labels:
  - unit:design-unify
dependencies:
  - TASK-20
priority: medium
ordinal: 21000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: チャット以外の画面がfork元の見た目のまま
なぜ: 画面ごとに閉じ方，行，余白が違う
終わり: シートの枠，行，フォーム，端末の入力欄，ホームがチャットの部品を使う．ownerの決定: Settingsは左の×，プログラム選択は行の一覧，端末の入力欄は見た目だけ揃える，ホームは行の大きさを保ちカードの形だけ揃える
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 シートの枠と閉じ方が全画面で同じ
- [x] #2 行の部品が1つになっている
- [x] #3 ownerの4つの決定どおりになっている
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
3つのPRに分ける: シートの枠と行 → New agentと接続のフォーム → 端末の入力欄とホーム．1つ目をCodexが実装中

3つとも実装済み（sheets，forms，home-look）．Claudeがシミュレータで検証中．次は指摘を直し，順にPRとmerge

PR #33，#34，#35をmergeした．検証はiPhone 17のシミュレータ．実機とVoiceOverは未確認
<!-- SECTION:NOTES:END -->
