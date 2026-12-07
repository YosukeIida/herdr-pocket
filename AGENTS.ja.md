# herdr-pocket

- commitの前には，文書だけのcommitでも必ず`swift test --package-path Packages/HerdrKit`を実行する．
- `scripts/bundle-mods.sh`は毎回のビルドの前にsandboxなしで動くので，変更があればビルドの前に読む．
- Codexのレビューではsandboxを読み取り専用にし，編集はさせない．Codexの最終の回答を`docs/reviews/<日付>-<単位>-codex.md`に置く．セッションのログは，homeのパスと私的な指示文を公開のrepoに持ち込むので置かない．
- 他のアプリのコードを流用する前にlicenseを確かめ，流用したファイルには出典を残す．
- upstreamの`zzulanas/herdr-ios`（Apache-2.0）: upstreamに返したい変更は，`main`ではなくbranchからPRにする．
