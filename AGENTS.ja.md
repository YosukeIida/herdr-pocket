# herdr-pocket

この文書は`AGENTS.md`の日本語訳である．agentが読むのは英語版で，内容が食い違うときは英語版に従う．

herdr-coreのiPhone・iPad用のネイティブclient．Claude CodeとCodexのセッションをチャットとして読み，返信し，remoteの機体のファイルをプレビューし，全agentの状態を見る．PCでは同じherdr-coreをHerdr appで使う．アプリがherdr-coreと話す経路はSSHだけで，常駐のサーバや第三者のrelayは置かない．`zzulanas/herdr-ios`（`upstream`）のforkで，`origin`は`YosukeIida/herdr-pocket`．この土台を選んだ理由は`docs/2026-11-01_existing-apps-and-orca-mobile-survey.md`にある．

## 検査

commitの前には，文書だけのcommitでも必ず`swift test --package-path Packages/HerdrKit`を実行する．HerdrKitの単体テストに加えて，`RepoConventionsTests`がスクリプトで確かめられるrepoの規則を検査する．

## ビルド

開発はMacのiOS simulatorで行う．ビルドのコマンドと構成はREADMEの「Build and run」と「Layout」にある．`scripts/bundle-mods.sh`は毎回のビルドの前にsandboxなしで動くので，変更があればビルドの前に読む．agentには，dotfilesのagent-switchのshimが，repoで`claude`か`codex`を起動したときにdirenvを読み込んでdevshellを効かせる．

## 言語

正本は英語のファイルである．`docs/`と`<名前>.ja.md`の日本語訳を除くファイルに日本語が無いことは，テストが検査する．commit messageと`docs/`も英語で書く．ただし，Codexのレビューは，Codexが書いたままにする．日本語訳は，英語版と同じ変更で更新する．

## 作業の進め方（サンドイッチ）

1. 設計・実装: Claude Opus 5.5（`claude-opus-5-5`）．
2. レビュー: Codexの`gpt-6.1-sol`，effort medium．Codexのアカウントは問わない．レビューだけを頼み，sandboxは読み取り専用にし，編集はさせない．Codexの最終の回答を`docs/reviews/<日付>-<単位>-codex.md`に置く．セッションのログは，homeのパスと私的な指示文を公開のrepoに持ち込むので置かない．
3. 総合判断: Claude Opus 5.5．指摘ごとに，直す・直さないとその理由を決め（`docs/reviews/<日付>-<単位>-judgement.md`），直すものを1に戻す．

Codexのクレジットが切れても，レビューを省かない．その単位を`docs/reviews/PENDING.md`に載せ，レビューに依存しない作業を進める．

## 先行実装

- upstreamの`zzulanas/herdr-ios`（Apache-2.0）: upstreamに返したい変更は，`main`ではなくbranchからPRにする．
- Heeler，HerdrChat，Ovis，Collieは上記の調査で比べた．Orca Mobile（`stablyai/orca`）とopencodeはチャットの振る舞いの参考である．コードを流用する前にlicenseを確かめ，流用したファイルには出典を残す．
