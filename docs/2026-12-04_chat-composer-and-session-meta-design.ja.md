# チャットの入力欄，画像の添付，セッションの情報（モデル・effort・コンテキスト）

状態: ブランチ `feat/chat-composer` で実装した（2026-12-11）．決定と計測の結果は下の「決定と計測」にある．2026-12-05にモックが了承され，下記のヘッダーとメニューの変更を加えた．現在のデザインの基準は `specs/001-chat-design-base/mock/` である．当時了承されたモック（全画面・パーツの状態・遷移を含む）: https://claude.ai/artifact/44zf3WXtzPMPtYNMEUbEzh（生成スクリプトは2026-12-27に削除した．gitの履歴の `24b1afe` にある）．参考: ClaudeアプリのClaude Codeのセッション画面（2026-12-04のスクリーンショット）．取り入れるのは配置と操作で，ブランドは取り入れない（Claudeのロゴもテラコッタのアクセント色も使わない）．色と書体は，アプリの既存のトークン（`HC`，`HF`，Graphite/Paper）のままにする．

アプリの表示は，コードのほかの部分と同じく英語にする（決定済み，Q-02）．

## 変える部分と，参考の画面の形

| 部分 | 参考（Claudeアプリ） | herdr-pocketの現状 | 提案 |
|---|---|---|---|
| 入力欄 | 枠の中に，上に入力欄，下に `+`・モデル・マイク・送信／停止の行 | 1行の入力欄と，その横の丸いボタン | 枠の形にする．マイクは置かない |
| 添付 | `+` で画像を添付 | 無し | `+` で写真を選ぶか，入力欄に画像をペーストする．画像はMacに書き込み，メッセージにはそのパスを入れる |
| モデルとeffort | 「Opus 5.5 · medium」の表示，タップで切り替え | 無し | 表示し，タップで切り替える（Claude Codeだけ） |
| コンテキスト | ヘッダーの数字入りの円 | 無し | ヘッダーに円を置く．タップでトークン数を出す |
| ツールの要約 | 「3件のコマンドを実行（1件失敗）…」と警告の印 | 「Worked for 5m 18s · 5 steps」 | 種類ごとの件数と失敗数，その後に所要時間 |
| 作業中の表示 | 「··· 17秒・思考中…」 | 経過時間と「working」 | 経過時間と，いま何をしているか |

## ワイヤーフレーム

```
┌──────────────────────────────────────┐
│ ‹   Global time slider        (52) ••• │  ヘッダー: 円 = コンテキストの使用率（上限に対する%）
│     ~/workspace/github.com/…/webapp/da…│
├──────────────────────────────────────┤
│              ┌──────────────────────┐ │
│              │ Add a global slider… │ │  userの吹き出し（変更なし）
│              └──────────────────────┘ │
│ ▸ Edited 2 files, ran 3 commands (1   │  折りたたみの行．失敗は文の中で示す
│   failed) · 5m 18s                     │
│ Every chart now follows one range…    │  最後の回答（変更なし）
│                                        │
│ ●●● 0:17  Working                      │  作業中の行
│ ┌────────────────────────────────────┐ │
│ │ [img][img]                          │ │  添付．× で外す
│ │ Message Global time slider          │ │
│ │ (+)  (Opus 5.5 · medium)       (↑) │ │  空のとき作業中は停止
│ └────────────────────────────────────┘ │
└──────────────────────────────────────┘
```

円をタップしたとき:

```
┌ Context ───────────────────┐
│ 104,922 of 200,000 tokens  │
│ Window assumed (Claude)    │  Claudeのときだけ出す（「データ」の節を参照）
└────────────────────────────┘
```

## ヘッダーとメニュー（2026-12-05，最初のモックを受けて改訂）

- Chat/Terminalの切り替えボタンをヘッダーから外す．チャットの画面では `•••` に「Show terminal」を，端末の画面ではそのメニューに「Show chat」を置く（Claude CodeとCodexのときだけ）．選択はアプリ全体で1つのまま（`@AppStorage("agentViewMode")`）なので，spaceのカードもこれに従う．
- 副題はフォルダだけにし，端末のアドレス（`t14`）はメニューに移す．タイトルの欄は，切り替えボタンの分だけ広げる．1行に収まらないパスは，`~/`，最初のフォルダ，最後の2つのフォルダを残し，途中のフォルダを丸ごと省く（`~/workspace/github.com/…/webapp/dashboard`）．省いた候補を `ViewThatFits` で並べて選ぶ．採らなかった案: SwiftUIの `.truncationMode(.middle)`．フォルダ名の途中で切れるためである．
- チャットの画面の `•••` は次の順: フォルダの全体のパス（タップでコピーする），Show terminal，Files，Changes．Copy addressとKill terminalは，端末の画面のメニューにだけ置く．
- 重複の見直し（2026-12-05）: 1つの情報は1か所にだけ出す．円のポップオーバーはトークン数だけにする（円そのものが使用率を示すので棒は置かない．モデルは入力欄の表示にある）．失敗は折りたたみの文の「(1 failed)」で1回だけ示し，警告の印は付けない．作業中の行は点・経過時間・「Working」だけにし，ステップの名前は出さない（直前の行に出ている）．折りたたみの文は，種類を決まった順（edited，ran，read，searched，other）で並べる．effortの表記は，入力欄の表示とメニューで同じ大文字始まり（「Medium」）にそろえる．
- モデルの表示をタップするとメニューを開く: Model（Opus，Sonnet，Haiku），Effort（Low，Medium，High，Xhigh，Max），今の値に印，注記「Sends /model or /effort to the agent. Claude Code also keeps it as the default for new sessions.」．agentの作業中，入力待ちのあいだ（プロンプトに打ち込んだ `/model` が答えになってしまう），入力欄からのメッセージやコマンドを送っている途中は選べない．Codexでは表示だけにする．Codexの `/model` は対話式の選択画面で，アプリから1回の貼り付けでは操作できないためである．effortの行は，`/effort` が受け付ける5つの段階（Low，Medium，High，Xhigh，Max）にする（計測済み，Q-08）．2026-12-24に変更した．下の「作業中の操作」を参照．

```
┌ ••• ─────────────────────────────┐   ┌ モデルの表示 ─────────────┐
│ Folder                           │   │ Model                     │
│ ~/workspace/github.com/acme/     │   │ Opus 5.5               ✓  │
│ webapp/dashboard                 │   │ Sonnet 5.5 · Haiku 5.5    │
│ Show terminal                    │   │ Effort                    │
│ Files · Changes                  │   │ Low · Medium ✓ · High ·   │
│ Copy folder path · Copy address  │   │ Max                       │
│ Kill terminal                    │   │ 既定になることの注記      │
└──────────────────────────────────┘   └───────────────────────────┘
```

## デザインのトークン

- 色: 背景は `background`，入力欄の枠は `raised` にガラスの効果，文字は `foreground`・`muted`・`dim`，送信は `accent`．円は80%未満で `accent`，80%から `working`，95%から `blocked`．失敗の印は `blocked`．新しい色は足さない．
- 書体: 文字は `HF.ui`，経過時間の数字だけ `HF.mono`（現状どおり）．円の数字は `HF.ui` のsemiboldで，等幅の数字にする．
- 配置: userの吹き出しのほかは左寄せ．入力欄の枠は既存の16ptの余白で横幅いっぱいにする．角の半径は枠を29にし，隅の38ptの円のボタンと同心にする（余白10pt＋半径19pt）．画像の行はさらに7内側に置き，12ptの角を枠の角と平行にする．詳細はキャンバスのSpecのページにある．
- 目立たせるのはコンテキストの円の1か所だけにする．ほかは控えめにし，新しい動きは `WorkingRow` の作業中の点だけにする（`StatusMark` は点ではなく回転の印を出すので，点は新しく足した）．

依頼との照合: 最初の案は，参考のマイクと「/ でコマンドを表示」の案内文も写していた．どちらも外した（「今回は作らないもの」を参照）．モデルとeffortをヘッダーの副題に置く案も，参考と同じ入力欄の表示に移した．タイトルの幅を保つためである．

## データ

2つのtranscriptのスクリプトに，エントリの種類 `meta` を1つ足す．値が変わったときに，エントリの後に出す:
`{"k":"meta","model":"claude-opus-5-5","effort":"medium","used":104922,"window":null,"peak":104922}`．アプリは知らない種類を既に読み捨てる（HerdrKitの `Chat.swift` にある `ChatEntry(line:)` の `default: return nil`）ので，スクリプトとアプリは1回の変更で変えられる．

- Claude Code（`TranscriptScript`）: `isSidechain` がfalseで，実在のモデルの（`<synthetic>` とusageがすべて0のものを除く）最後のassistantのレコードから，`message.model`，`effort`，`used = input_tokens + cache_creation_input_tokens + cache_read_input_tokens` を取る．`peak` は，その読み取りの中の同じモデルのレコードで最大の `used` である．`message.model` が `[1m]` で終わることは無い．スクリプトは，レコードの `requestedModel` が `[1m]` で終わるときに `[1m]` を付ける．transcriptにはコンテキストの上限が無い．アプリは，`/context` がそのモデルについて出した上限（Opusは500,000，ほかのClaudeのモデルは400,000）を使い，モデルのidが `[1m]` で終わるとき，または `used` か `peak` がモデルの上限を超えたときは1,000,000とする（それより大きい使用量は，上限がそれより大きいことを示す）．円は100で止める．アプリはセッションとモデルごとに最大の `peak` を持ち続けるので，`/compact` の前に1,000,000と推定した上限は，1回で読んでも複数回に分けて読んでも，`/compact` の後に変わらない．セッションかモデルが替わると推定をやり直す．`/compact` の後は，次のassistantのレコードで小さい値になり，それまでは前の値を出す．assistantのレコードがまだ無いセッションでは，円を出さない．モデルの表示は「入力欄はフォーカスするまで1行にする」に書く．
- Codex（`CodexTranscriptScript`）: `turn_context.payload.model` と `.effort`．最後の `token_count` のイベントから，`used = info.last_token_usage.total_tokens`，`window = info.model_context_window`．このMacの直近3本のrollout（315件のイベント）では `info` がnullのものは無かった．それでもスクリプトはnullを読み飛ばす．1回の読み取りで `turn_context` の無い `token_count` を読むことがあり，`effort` の無い `turn_context` もあるので，スクリプトは項目ごとに，値を持つ最後のレコードの値を残し，その項目だけを出す．アプリは項目ごとに前の値と合わせるので，1回で読んでも複数回に分けて読んでも同じmetaになる．
- 「Show earlier messages」で読む前の範囲では `meta` を出さない．古い値が新しい値を上書きしないためである．セッションが替わると，transcriptのファイルがまだ無いときも含めて，metaと読み込んだtranscriptを消す．端末のセッションが見つからないときも同じである．

2026-12-04にこのセッションで確かめた結果: 13:45Z（スクリーンショットの時刻）の使用量は95k〜105kトークンで，参考の円は63であった．63%は，分母を約167k（200kから自動の圧縮の余白の約33kを引いた値）とすれば合うが，推測である．上の規則（Opusは500,000）では，円は約20になる．余白は真似ないことにした（Q-03）．

## 画像の添付

1. `+` で `PhotosPicker` を開く（複数選べる）．画像は長辺2048pxに縮め，JPEG（品質0.8）にする．入力欄は `UITextView` のサブクラスで，`paste(_:)` で受けた画像も同じように扱う．SwiftUIの `TextField` は文字しか受けず，`onPasteCommand` はiOS 27以降でしか使えないためである．クリップボードに文字もあるときは，文章は入力欄に貼り，URLだけの文字は捨てる．採らなかった案: `+` のpopoverに `PasteButton` を置く方法．画像を貼る人は標準の「ペースト」を使うためである．
2. 送信のとき，coreの `file.write` で各画像をMacに書き込む（`path` は `<dir>/<id>.jpg`，`data` はJPEG．`<id>` はUUIDの先頭の16進8桁で，送るメッセージのパスが1行に収まるようにした）．無いフォルダを作り，ファイルを丸ごと入れ替える．採らなかった案: `machine.exec` で `sh -c 'mkdir -p "$1" && cat > "$1/$2"'` を動かす方法．上限は同じ8MBだが，シェルと引用符の扱いが必要である．
3. メッセージは，パスを1行に1つずつ並べ，その後に本文を置いて，今と同じ `store.send` で送る．選んだ写真の読み込みが終わるまでは送信できない．送信に成功したら，送った画像だけを入力欄から外す．

置き場所: `<agentのproject root>/.herdr-pocket/attachments/`．agentが自分のフォルダの外へのアクセスを求めずに読めるようにするためである．git-ignoreが必要だが，アプリは `.gitignore` を変更しない．代わりの案は，projectの外の `~/.cache/herdr-pocket/`．こちらはClaude Codeが読むときに許可を求める可能性がある．

2026-12-11に計測した（下のQ-06，Q-09）: `machine.exec` と `file.write` は8MiBまで受け付ける．Claude Codeは貼り付けたパスを許可を求めずに画像に変える．Codexは変えない．

## 今回は作らないもの

- マイク: キーボードの音声入力で足りる．
- スラッシュコマンドの一覧（「/ でコマンドを表示」）: 今回の依頼に含まれない．
- 参考のように，ツールの要約を別の画面で開くこと: 既にある折りたたみのまま，その場で開く．

## 変えるコード

- `Packages/HerdrKit/Sources/HerdrKit/TranscriptScript.swift`，`CodexTranscriptScript.swift`: `meta` のエントリと，Codexの `FileChange` の変更したパスごとに1つの `tool` のエントリ（折りたたみがパッチではなくファイルを数えるため）．`swift test` で試験用のtranscriptに対して動かすために，`App/Sources/Chat` から移した（`TranscriptScriptTests`）．
- `Packages/HerdrKit/Sources/HerdrKit/Chat.swift`: `ChatEntry.meta`（`SessionMeta`），スクリプトの行の読み取り（`ChatModel` から移し，単体テストの対象にした），折りたたんだターンの要約の文（`ChatFold.summary`: 種類ごとの件数，失敗数）．テストは `Packages/HerdrKit/Tests`．タイトルのフォルダの候補は `Names.shortenedPaths` が出す．
- `App/Sources/Chat/ChatModel.swift`: 最新のmetaを持つ．
- `App/Sources/Chat/ChatView.swift`: `ChatComposer`（枠，`+`，モデルの表示，添付），`FoldRow`，`WorkingRow`．
- `App/Sources/Chat/AgentScreen.swift`: 円を `•••` の前のtoolbarの項目として置く．切り替えボタンを外し，上記の `•••` のメニューにする．
- `App/Sources/UI/TerminalScreen.swift`: `TerminalTitle`（フォルダだけ，フォルダ単位で省略），`TerminalMenu` に「Show chat」を足す．
- `App/Sources/UI/DemoData.swift`: デモの書き込みとスラッシュコマンド．デモのmetaとチャットは `ChatModel.loadDemo` にある．デバッグ用の設定: `HERDR_DEBUG_ATTACH`（コンマ区切りの符号．符号ごとに画像を1枚作り，写真の選択と同じ縮小と書き込みを通す）と `HERDR_DEBUG_UPLOAD_FAIL=1`（デモの書き込みを失敗させる）．
- `UITests/HerdrUITests.swift`（`'Worked'` で探す条件が変わる．`testChatSendGetsReply` は `HERDR_DEBUG_ATTACH` を渡すので，`TEST_RUNNER_HERDR_DEBUG_ATTACH=<符号>` で質問に画像を1枚付けて送る．返答の後に円とモデルの表示を確かめる），`UITests/ChatDemoTests.swift`（identifierの `composer` と `HERDR_DEBUG_DRAFT` は残す．`testMock…` の各テスト はデモのデータで行けるモックの画面を順に開き，`TEST_RUNNER_SHOTS_DIR=<dir>` を付けると，画面ごとにモックの画面名でPNGを保存する），`docs/screenshots/chat-*.png`（撮り直していない．ここでiOS 27.1を動かせるシミュレータはiPhone Duoだけで，横のレールがほかのスクリーンショットと合わないためである）．

## 作業の順

1. `machine.exec` のinputの上限を計測する．
2. 両スクリプトの `meta`，`ChatEntry.meta`，円とモデルの表示．
3. 入力欄の枠と画像の添付．
4. 折りたたみの要約と作業中の行．
5. 各段階のCodexのレビュー: `docs/reviews/2026-12-11-chat-composer-codex.md`．単位の全体に1回行った．指摘2，3，5は採らなかった（機体側はuserが書ける場所ならどこにでも書ける．フォルダ名の改行は防がない．作業中でも下書きがあればSendを出す挙動は従来どおり）．

## 決定と計測（2026-12-11）

ownerは上の提案を了承した．計測はこのMacで，hc 0.1.23，Claude Code 2.1.341，codex-cli 0.175.0を使って行った．

- Q-01: モデルの表示から，`terminal.send` で `/model <別名>` か `/effort <段階>` を送ってモデルとeffortを切り替える．注記は上のとおり（iOSのメニューは長い行を3行で切るので，2文目を行の副題にした）．agentの作業中，入力待ちのあいだ，入力欄から送っている途中は選べない．入力欄はメッセージとコマンドを1つずつ送り，選んだときにもagentの状態を確かめ直す．Codexは表示だけにする．選んだ値はすぐ表示に出し，次の返答のmetaで確かめる．このMacのagentでは試していない: `/model` と `/effort` はownerの `~/.claude/settings.json` も書き換えるためである．
- Q-02: アプリの表示は英語にする．
- Q-03: 円の分母は上限そのままにする．Codexは `model_context_window` を使う．決定はClaudeの上限を200,000としていたが，Claude Code 2.1.341の新しいセッションで `/context` を実行すると，Opus 5.5は「69.2k/500k tokens」，Sonnet 5.5は「69.3k/400k tokens」，Haiku 5.5は「70k/400k tokens」と出た．アプリは決定の規則（上限そのまま）に従い，この計測した大きさを使う: Opusは500,000，ほかのClaudeのモデルは400,000，モデルのidが `[1m]` で終わるときは1,000,000．計測: 直近のtranscriptには，この上限を超えたOpusとSonnetのセッションがあり，どれも `message.model` が `[1m]` で終わっていなかった．`~/.claude.json` はこのようなセッションを `claude-opus-5-5[1m]` と記録しているが，transcriptには出ない．そこでアプリは，`used` がモデルの上限を超えたら1,000,000に上げ，円を100で止める．モデルの上限未満の1Mのセッションは，その上限を分母にしたままになる（「未決定の問い」を参照）．
- Q-04: 添付は `<agentのproject root>/.herdr-pocket/attachments/` に置く．project rootは端末のフォルダとする．アプリは `.gitignore` を変更しない．
- Q-05: 自動の削除は今は作らない．後で扱う．
- Q-06: `machine.exec` の `input` を，`herdr-core connect`（アプリと同じAPI）で送った: 1,048,576，4,194,304，8,000,000，8,388,608バイトは受け付けられ，欠けずに届いた（`wc -c` が一致，0.10〜0.29秒）．8,388,609バイトは `invalid_params`「input: base64, at most 8 MB raw」で断られた．`file.write` も同じであった（8,388,609バイトで「at most 8 MB per write」）．長辺2048px・品質0.8のJPEGは8MiBより十分小さいので，送信は設計どおりにする．
- Q-07: effortは，モデルの表示のメニューに行のまとまりとして置く．
- Q-08: `terminal.send` で `/effort bogus` を送ると，「Unknown option: bogus. Options: low, medium, high, xhigh, max, auto, ultracode [on|off]」と出た．`claude --help` はlow，medium，high，xhigh，maxを挙げる．メニューにはこの5つを出し，`auto` と `ultracode` は出さない．Codex: `models_cache.json` は，多くのモデルでlow，medium，high，xhigh，max，ultraを挙げる．Codexのメニューは今の値だけを出す．
- Q-09: パスと質問を `terminal.send` で送ると，Claude Code（Haiku 5.5，auto mode）はパスを `[Image #1]` に変え，transcriptのuserのレコードに `image` のブロックが入った．ツールは動かず，許可も求めなかった．画像に描いた符号を読み取った．Codexはパスを文のまま受け取り，computer useで開こうとして2つの操作とも失敗し，画像を開けなかったと答えた．許可は求めなかった．Q-04は決めたとおりにする．
- このMacで動くagentに対して，iOSシミュレータで確認した（`HERDR_DEBUG_ATTACH` を付けた `testChatSendGetsReply`）: アプリは2048×1536のJPEG（83KB）を1枚，使い捨てのClaude Codeのagentの `.herdr-pocket/attachments/` に書き込み，そのパスと質問を送った．agent（Haiku 5.5）は画像に描いた符号を答えた．円は21（400,000トークンのうち85,493）で，その後に同じagentで `/context` を実行すると「85.5k/400k tokens (21%)」と出た．モデルの表示は「Haiku 5.5 · Medium」であった．吹き出しには，パスではなくClaude Codeが記録したメッセージ（`[Image #2]…`）が出る．
- カードの選択肢の上に承認対象のコマンド，ファイル，計画，アドレスを表示し，収まらない部分は省略記号で示す．「Read full question」で選択肢を含む全文を開く．質問や承認対象の一部が欠けているときは「Read visible lines」で取得できた部分だけを開く．選択肢は折り返し，収まらない場合はカード内をスクロールできる．
- エージェントが`blocked`の間は，ChatとTerminalの入力欄からの送信を拒否し，下書きを残す．文章で回答するときはTerminalのキーボードを使う．`terminal.send`に`force`を指定すると，パソコンでの入力が終わるまで送信が保留され，次の質問に回答が届く場合がある．送信条件に指定できるのは`idle`と`working`だけである．入力途中のテキストは番号で回答できる選択肢に含めない．
- hcの端末の中から `hc send` で送ると，本文が `<hc from="…">` で囲まれ，スラッシュコマンドとして動かない．アプリの `terminal.send` では囲まれない．

## 作業中の操作（2026-12-24）

画像の添付，貼り付け，model，effort，Codexの選択画面を，agentの作業中も使えるようにした．Claude Code 2.1.357とcodex-cli 0.180.0で，どちらも返答の途中に計測した．

- Claude Codeは，画像のパスを含むメッセージを順番待ちに入れ，`[Image #1]` として読む．`/model` と `/effort` はすぐ実行される．会話がキャッシュされた後の `/model` は「Switch model?」と確認する．メニューで選び終えているので，アプリが1番で答える．
- Codexは，貼り付けた内容がパスだけのときに限り，画像として扱う．フォルダ名に空白があるときは，パスを一重引用符で囲む必要がある．そのためアプリは，引用符で囲んだパスを1件ずつ送り，その後に本文を送る．Codexの作業中は，どちらも進行中のターンに加わる．
- Codexの `/model` と `/permissions` は，作業中でも番号付きの一覧を開く．アプリは画面から一覧を読み取ってシートに出し，タップされた番号のキーを送る．Escは一覧を閉じるが，作業中のCodexを止めるキーでもあるため，一覧が画面にあるときだけ送る．
- 「Full Access」はシートに出さない．Claude CodeのBypass permissionsと同じ扱いである．
- Claude Codeのmodeは，途中でAutoを通る切り替えを，作業中は今までどおり断る．一瞬でもAutoになると，確認なしでコマンドが実行されうるためである．
- シートに出るのは，Codexの画面に見えている選択肢だけである．modelの一覧は9件目からスクロールが必要になる．

## 入力欄はフォーカスするまで1行にする（2026-12-25）

- フォーカスが無いとき，入力欄は `+`，本文，送信（または停止）の1行にする．フォーカス，書きかけの本文，画像のどれかがあると，mode，model，effortの行を出す．Claudeのアプリと同じく会話の表示範囲を広くしたい，というownerの要望による．
- 最初の返答より前はtranscriptにモデルの記録が無く，モデルの表示が出なかった．Claude CodeとCodexでは常に出すようにした．Claude Codeでは，起動時のバナー（「Opus 5.6 with medium effort」，2.1.358）か，その後の「Set model to …」の行を画面から読み取る．どちらも画面に無いときと，Codexの最初の記録より前は「Model」と表示し，その状態でも一覧を開ける．
- 最初のメッセージより前に `/model` を送ると，transcriptが作られる．以前はその時点で，選んだモデルの表示を破棄していた．今はセッションが変わったときだけ破棄する．
- 寸法とダークモードの色は，ownerが2026-12-25に撮ったClaudeアプリの画面から計測した．1行のとき高さ56pt・左右の余白16pt，開いたとき約102pt・8pt，ボタンは枠線なしの塗りで36pt，入力欄は会話の背景より暗い．マイクは置かない（ownerの判断）．modeのボタンは，Claudeアプリの入力欄には無いが残した．公開されている再現（SuperDuperUIのFigma，`bryanrg22/claude-ios-ui`）は11月の刷新より前のものなので使わなかった．

## モデルのシート（2026-12-25）

- モデルの表示をタップすると，Claudeアプリと同じ配置のシートを開く．説明付きのモデルの一覧があり，EffortとMore modelsは次のページに出る．Claude Codeのメニューはこれに置き換えた．Codexは自身の一覧のままにする．
- モデルの一覧は，機体側の `~/.claude/cache/model-catalog/*-cc.json` のうち最新のものから取得する．Claude Codeが自身の `/model` の一覧のために保存しているファイルで，`section` が `main` か `overflow` である．transcriptのスクリプトが最初の読み取りで送る．このファイルの仕様は公開されていない．ファイルが無いか形式が変わったときは，Opus，Fable，Sonnet，Haikuをバージョン無しで出す．機体に複数のアカウントがあると，最新のファイルが別のアカウントのものである場合がある．
- 各系列の先頭のモデルは別名（`/model opus`）で送る．Claude Codeは選択を既定として保存するので，完全なidで送ると既定が1つのバージョンに固定されるためである．古いモデルは完全なidで送る．
- 採らなかった方法: Codexと同じく `/model` の画面から一覧を読み取る．端末の画面を占有し，閉じると会話に「Kept model as …」の行が残る．
- Ultracodeは，有効かどうかがtranscriptに記録されないため，最初はシートに出さなかった．下の「写真とファイル，Ultracode，Changes」を参照．

## 写真とファイル，Ultracode，Changes（2026-12-25）

デザインは `specs/001-chat-design-base/` にあり，ownerの4件の決定はそのspecにある．

- `+` で，カメラ，最近の写真，すべての写真，ファイルを選ぶシートを開く．写真は今までどおり2048pxのJPEGにする．ファイルは元のまま送り，名前は `<id>-<名前>` とする．文字，数字，`.`，`_`，`-` 以外は置き換える．
- ファイルは20MB（20,000,000バイト）まで．`file.write` は8MiBまでで追記もできない．そのため，最初の4MBを `<path>.part` に書き，残りをPythonのスクリプトで `machine.exec` から追記し，最後に名前を変える．このMacのhcで計測すると，乱数の20,000,000バイトが0.9秒で変化なく届いた．携帯の回線では計測していない．
- Codexには，写真は今までどおり1件ずつ別のメッセージで送る．ファイルのパスは本文のメッセージに入れる．
- Ultracodeのスイッチは `/effort ultracode on` か `off` を送る（Claude Code 2.1.284以降が必要）．Claude Codeのdocsによると，セッションの間だけ効き，effortは変わらない．そのためagentのプロセスごとに覚える．端末で切り替えた場合は反映されない．
- Changesのピルは，repo全体について，HEADからのcommitしていない行数と，追跡していないファイルの行数を数える．`.herdr-pocket/` は除く．agentが止まったときと，チャットが画面に戻ったときに読む．操作なしに実行するので，repositoryの設定から届くコマンドは実行しない．`core.fsmonitor`とすべてのfilterを無効にし，足りないobjectのfetchも禁止する．そのため，変更したGit LFSのファイルの数え方がずれることがある．gitが2.31より古いときと，集計に要るobjectがcloneに無いときは，ピルを出さない．submoduleの中は見ない．
- 変更一覧の画面，そのdiff，ファイルの検索も，同じ制限で`git`を実行する（`SafeGit.swift`）．画面を開くか検索するだけで`git`が動くためである．加えて，diffは`textconv`を使わず，submoduleはcommitが変わったときだけ一覧に出る．変更一覧にはMacのpython3とgit 2.31以上が要り，無ければその旨を表示する．gitが古いとき，検索は`git`を使わずフォルダをたどる．
- 36ptのボタンは44ptの範囲でタップを受ける．採らなかった方法: `contentShape(.circle.inset(by: -4))`．端末の画面から戻ると `+` が反応しなくなった（5回の起動のうち5回，iOS 27.3）．

## 未決定の問い

- モデルの上限（500,000か400,000トークン）未満の1MのセッションでのClaudeの上限: transcriptには `[1m]` が出ない．`~/.claude.json`（`lastModelUsage`）や設定を読むのは，今のセッションについての推測になるので，行っていない．
- 古い添付の削除（Q-05）．
