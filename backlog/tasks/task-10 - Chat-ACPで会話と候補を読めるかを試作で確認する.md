---
id: TASK-10
title: 'Chat: ACPで会話と候補を読めるかを試作で確認する'
status: Done
assignee: []
created_date: '2026-12-28T03:42:51Z'
updated_date: '2026-12-28T04:58:37Z'
labels:
  - unit:acp-probe
dependencies: []
ordinal: 10000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
問題: agentごとに会話の読み取りを作ると，対応するagentが増えるたびに実装が要る
なぜ: opencode・omp・AntigravityはどれもACPに対応していて，共通化できる可能性がある
終わり: 端末で動作中の会話を，壊さずに，実用的な速さで読めるかが3つのagentで分かる
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 動作中の会話をACPで読んでも，会話の記録と端末の動作が変わらない
- [x] #2 読み込みの時間と，差分だけを読めるかを測る
- [x] #3 端末とsessionの対応付けの方法を決める
- [x] #4 /の候補をsessionを増やさずに取れるかを確認する
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
調査workerに渡した．ACPと保存ファイルのどちらで読むかを決める

結論: opencodeとompは保存ファイルを直接読む．ACPのsession/loadは，ompでは動作中の会話の複製が毎回でき，opencodeでは毎回全文が返る

対応付け: ompはttyからterminal-sessions/<tty>を読む（/newにも追従）．opencodeはtitleとcwdの照合だけで，同名の2つは区別できない

候補: opencodeは/api/commandと/api/skill（location[directory]），skillは$名前．ompはRPCのget_available_commands，skillは/skill:名前

ownerに聞いている: agyの測定用フォルダを信頼してよいか

ownerがagyの測定用フォルダの信頼を許可．agyの残りを測定中

agy: transcript_full.jsonlを差分で読む．対応付けはlsof -p <pid>で開いているpresence/<id>.lock（/newにも追従）．承認待ちはhcのstatusで分かる．候補はSKILL.mdを直接読み，組み込みは固定の一覧が必要．ACPは候補の取得で会話が増え，作業中の読み込みで会話DBのstatusが変わるので使わない

受け入れ条件1は不成立と分かった（ompは複製が増え，agyは作業中の会話DBのstatusが変わる）．このためACPを採らない
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
opencode・omp・Antigravityは，ACPでなく保存ファイルを直接読む方式に決めた
<!-- SECTION:FINAL_SUMMARY:END -->
