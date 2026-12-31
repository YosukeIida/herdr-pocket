# Herdr Pocketの開発

[英語版](development.md)の日本語訳である．コマンドラインでのビルド，TestFlightへのアップロード，modの同梱，テストの実行を説明する．自分のiPhoneに入れる手順は[README](../README.ja.md)，作業の決まりは[AGENTS.md](../AGENTS.md)にある．

## コマンドラインでのビルド

コマンドラインでのビルドには `-skipPackagePluginValidation`（SwiftTerm がビルドプラグインを含むため）と，Xcode の Metal Toolchain（`xcodebuild -downloadComponent MetalToolchain`．SwiftTerm が Metal シェーダを持つため）が必要である．シミュレータ向けには，Keychain が動くようにアドホック署名する．

```sh
xcodebuild build -project Herdr.xcodeproj -scheme Herdr -destination "platform=iOS Simulator,name=iPhone 17" \
  -skipPackagePluginValidation CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
```

シミュレータは Mac 自身の sshd に接続する．sshd が Tailscale のアドレスだけを受け付ける設定なら，127.0.0.1ではなく Mac の Tailscale の IP に接続する．

## TestFlight

`scripts/testflight.sh`は，Releaseビルドをarchiveし，App Store Connectにアップロードする．iPhoneへの導入と更新はTestFlightが行う．有料のApple Developerアカウントと，自分のbundle idのアプリをApp Store Connectに登録しておく必要がある．バージョンは`project.yml`の`MARKETING_VERSION`，build番号はHEADのcommit数なので，先にcommitする．アップロードのたびに`v<version>+<build>`のtagを付ける．TestFlightのビルドは90日で期限が切れる．

exportの前に，スクリプトは同梱のmodを含め，archive内の`.app`の全ファイルを検査する．ホームディレクトリのパスやビルドしたMacのアカウント名を検出した場合，またはファイルやディレクトリを読み取れない場合は，アップロードを中止する．署名の証明書と`TeamName`にはApple Developerの登録名が入り，Macのアカウント名を含むことがあるため，アプリ本体の実行ファイルと`.app`直下の`embedded.mobileprovision`に限り，内容はパスだけを検査する．検出時はファイル名と一致件数だけを表示する．

archive時に`-fmacro-prefix-map`でCとC++の`__FILE__`からホームディレクトリのパスを除く．`-ffile-prefix-map`を使うと，デバッグ情報のパスも変わり，`dsymutil`がプリコンパイル済みモジュールを参照できなくなる．

署名とアップロードには，Xcodeにサインインしたアカウントではなく，App Store ConnectのAPIキーを使う．App Store Connectで「Users and Access → Integrations → App Store Connect API → Team Keys」を開き，Admin権限のキーを作成して`.p8`をダウンロードする（ダウンロードは1回だけできる）．キーはrepoの外に，自分だけが読める権限で置き，その場所を`~/.config/herdr-pocket/asc/env`に書く（別のファイルは`HERDR_POCKET_ASC`で指定できる）．

```sh
ASC_KEY_PATH="$HOME/.config/herdr-pocket/asc/AuthKey_<key id>.p8"
ASC_KEY_ID=<key id>
ASC_ISSUER_ID=<issuer id shown above the key list>
```

## 自分の mod

バンドルする mod を `Config/mods.txt` に1行に1つずつ書く．各行には `~/.config/herdr-app/mods` の中のフォルダ名を書き，デスクトップのレイアウトで使うブロック ID がフォルダ名と異なる場合は，その ID を続けて書く．

```
linear
prs
my-drawer drawer
```

ビルド前の手順で，これらの mod を bun で `App/Resources/Mods` にバンドルする．このフォルダは gitignore の対象であるため，各自が自分の mod を同梱して配布する．マシン固有の mod の `exec` の調整は `Config/host-local.js` に書く．このファイルも gitignore の対象である．

```js
herdrIOS.onExec((cmd, args, on) => ({ cmd, args }))
```

## 構成

```
Packages/HerdrKit     protocol and model (SwiftPM, platform-independent, unit-tested)
  HerdrClient         framing, JSON-RPC, terminal streams with credit, events
  Layout / Names      the herdr-app layout doc: parse and edit, keeping unknown fields
  HerdrTheme          アプリ，端末，modの共通パレット
  herdr-probe         macOS CLI that speaks the protocol over `ssh <host>`
App/Sources
  Net                 Citadel SSH transport, Keychain key store, host-key pinning
  Store               AppStore: connection, live terminals and layout, attention, actions
  UI                  SwiftUI screens, theme, terminal (SwiftTerm)
  Chat                transcript reader and Chat view
  Mods                JavaScriptCore mod host and SwiftUI renderer
  Notify              notification permission, device token hand-off to the box
App/Resources/Notify  herdr-notify and its service setup, both run on the box
scripts/              mod bundling, a headless mod test, pairing, notifier install
```

## テスト

- **プロトコル，モデル，repoの規約:** `cd Packages/HerdrKit && swift test`．
- **UI:** `HerdrUITests`ターゲット．`HerdrUITests`は実際のマシンに対して動く．大半は表示を見るだけだが，`testChatSendGetsReply`はメッセージを送り，`testBlockedDialogButtons`は確認に答えるので，失ってもよいagentに向ける．各テストに必要な設定は，そのテストのdoc commentに書いてあり，`TEST_RUNNER_`の接頭辞を付けてテストランナーに渡す（例: `TEST_RUNNER_HERDR_DEBUG_KEY_PATH`）．`ChatDemoTests`，`DemoExploreTests`と`HerdrUITests/testDemoTour`はデモデータで動き，マシンを必要としない．
- **デモデータ:** `HERDR_DEMO=1` を付けると偽のデータで起動する．FilesとChangesは，このデータでは空のままである．

## Chatとnotifierの仕組み

- **Chat:** マシン上の Claude Code の transcript を，読み取り専用の短い `python3` スクリプトで読む．スクリプトは herdr-core の `machine.exec` を通して実行する．セッションは，terminal のプロセスツリーから `~/.claude/sessions` を介して特定する．transcript は末尾の16 MiB を読むが，iPhone へ送るのは最後の150件だけで，その後は新しく追加されたバイトだけを読む．「Show earlier messages」で，その前の150件を取得する．iPad では，space のカードにも直近の turn を表示する． Codex では，terminal のプロセスが開いている rollout を読む．共有の app-server につながった Codex は rollout を開いていないので，terminal の title（thread の名前）とフォルダから，Codex の state のデータベースで thread を引く．起動したばかりの Codex は，最初のメッセージを送るまで rollout を持たない．
- **Chat を開くとき**は terminal に attach しない．そのため，デスクトップ側のサイズは何も変わらない．

- **notifier:** `herdr-notify` は短い Python スクリプトであり，サービスとして動く（macOS では launchd の agent `dev.herdr.notify`，Linux では systemd の user サービス，どちらも無い環境では nohup で起動する）．`hc events` を追い，agent がブロックされるかターンを終えると，user の APNs 鍵を使って HTTP/2で Apple へ push する．止まっている herdr-core を起動することはなく，core が動き出すまで待つ．notifier 自身が止まっても自動では起動し直さない．止まっている間は Settings → Notifications に not running と表示され，Set up で起動し直せる．
- **通知のタップ**では，`herdr.core`のcore IDと`herdr.t`の端末番号を使う．保存済みのIDに一致するものがなく，IDが未取得のマシンが1台だけなら，そのマシンに接続する．複数ある場合は各マシンに一度ずつ接続するよう案内する．エージェントを開く前にcore IDを再照合する．再接続の試行中と初回のホスト鍵の承認待ちには，通知のタップを保留する．接続の失敗が確定すると，警告を表示して保留中のタップを破棄する．別のcoreでは同じ端末番号が別の端末を指すことがあるため，core IDが変わると表示中のページを閉じる．SSHのホスト，ポート，ユーザーのいずれかを変更すると，保存済みのIDを消去する．IDを含まない通知で端末を開くのは，保存済みのマシンが1台のときに限る．
- **iPhoneの登録先**は`~/.config/herdr-ios/devices/`である．通知が許可されていれば，接続時に登録ファイルがない場合や内容が異なる場合に書き直す．マシンを削除すると，アプリは接続設定と認証情報をiPhoneから直ちに削除する．同じcoreの最後の接続設定であれば，削除前にクライアントを作成し，バックグラウンドでこのiPhoneの登録解除を試みる．クライアントは作成時に読み込んだホスト鍵を削除後も保持する．解除に失敗すると通知が届き続けることがある．
- **Settings → Notifications**に**Check failed**と表示された場合，アプリは通知プログラムの状態を取得できていない．**Retry notifier check**をタップすると，再インストールせずに状態を再確認できる．
- **通知プログラムの更新**は，インストール済みのスクリプトの`NOTIFIER_VERSION`が古いか未定義のときに**Settings → Notifications**に表示される．**Update notifier**をタップすると，既存のAPNs設定を維持したままスクリプトを置き換え，`install-service.sh`を実行する．
- **Macからの導入:** アプリで`.p8`を選ぶ代わりに，`scripts/install-notifier.sh <ssh host> AuthKey_XXXXXXXXXX.p8 <team id> <bundle id>`を実行してもよい．鍵はマシンの`~/.config/herdr-ios`に置かれ，自分だけが読める．
- **通知する内容:** マシンの`~/.config/herdr-ios/notify.json`で決める．既定は`{"on": ["blocked", "done"]}`である．素のshellは通知しない．sub-agentは`"subagents": true`のときだけ通知する．

### notifierのテストと更新

repoのルートで`uv run --no-project python Packages/HerdrKit/Tests/test_notify.py`を実行する．テストでは一時ディレクトリをホームに指定し，`hc`と`curl`はテスト用の実装に置き換える．実際の通知は送信しない．

Macに導入済みのnotifierを更新するには，そのMacのrepoのルートで次のコマンドを実行する．スクリプトを置き換え，インストーラでlaunchdのエージェントを再起動する．APNs鍵，設定，端末登録，通知の状態は維持される．

```sh
install -m 755 App/Resources/Notify/herdr-notify.py "$HOME/.config/herdr-ios/herdr-notify.py" &&
  sh App/Resources/Notify/install-service.sh
```

notifierは新しいスナップショットを`~/.config/herdr-ios/notify-state.json`の保存内容と比較する．ファイルが存在しない場合や読み込めない場合，またはcore IDが変わった場合は，最初のスナップショットを基準とし，すでに回答を待っているエージェントについては通知しない．一時的に送信に失敗した端末にだけ，3秒，15秒，60秒，240秒の間隔で再送する．回答すると，その質問の再送を取り消す．送信待ちや再送待ちの完了通知は，状態が`done`から`idle`に変わっても保持する．エージェントが作業を再開するか，再び回答待ちになると，その完了通知を取り消す．

停止中に質問が発生し，復旧前に解消した場合は，スナップショットから質問を復元できない．Appleが通知を受理しても，応答が届かなかった場合や保存前にnotifierが停止した場合は，再送で通知が重複することがある．
