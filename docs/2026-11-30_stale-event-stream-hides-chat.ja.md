# 接続が続いている間に agent と Chat が消える（2026-11-30）

## 症状

アプリをしばらく開いていると，ホーム画面に「0 agents」と表示され，agent の画面から Chat ボタンが消える．端末は引き続き開ける．今回の事象ではアプリを8秒より長くバックグラウンドに置いてから戻すと再接続した．agent が一覧に戻り，Chat にも正しい状態（working）が表示された．

## Chat が消える理由

- Chat が使えるのは，`store.programKey(of:)` が `claude` または `codex` を返す場合に限る（`AgentScreen.swift:15`）．端末のレコードがある場合，`programKey` は `programName(of:)` を経由して `Programs.identify` からキーを取得する．この判定では空文字列でない `status.app` を優先し，値がなければ argv を使う（`Components.swift:269`，`AppStore.swift:343`，`Programs.swift:48` と `:74`）．判定に使う argv が `["/bin/zsh","-l"]` のように shell だけを示し，`status.app` がなければ，キーは shell になり Chat が消える．argv には配列として取得できる `foreground.argv` を使い，取得できなければ端末の `argv` を使う（`Contracts.swift:75`）．
- ホーム画面は `AppStore.agentRows()` が返した行数を表示する（`MainView.swift:240–241`）．対象になるのは，`terminals` にあり，live で，`statusWord` が nil でない端末である（`AppStore.swift:309`）．`statusWord` は JSON の `status.state` を文字列として読む（`Contracts.swift:68`）．「0 agents」と表示された時点で，該当する端末はいずれも `terminals` に存在しないか，live と記録されていないか，`status.state` を文字列として取得できない状態だった．`status` が欠落しているか null の場合は，`statusWord` と `statusApp` がともに nil になる（`Contracts.swift:68–69`）．`status.app` だけが欠落しても，件数は変わらない．

## 観測したこと

時刻は box の現地時刻である．

| 時刻 | 観測 |
|---|---|
| 14:13:34 | スマートフォンが接続（`herdr-core connect`）を開く． |
| 14:20まで | スマートフォンに0 agents と表示される． |
| 14:20:12 | box で新たに `events.subscribe` を呼ぶと，agent の端末に `status.app = "claude-code"` を含むスナップショットが返る．`hc get` の結果も一致する．スマートフォンが14:13に開いた接続のプロセスは，まだ動いていた． |
| 14:20:45 | バックグラウンドから戻したあと，スマートフォンが新しい接続を開く．新しいスナップショットを取り込むと agent が一覧に戻り，Chat も使えるようになる． |

新しいスナップショットには agent が正しく記録されていた．古い接続を使っていた間のアプリの状態には，その内容が反映されていなかった．接続プロセスが動いていても，core が古い購読への `status` イベントの配信を止めていた可能性はある．

14:13の接続直後から0 agents だったのか，途中で0になったのかは未確認である．古い購読に `status` イベントや heartbeat が届き続けていたかも分かっていない．

## 12月1日の収録結果と修正

herdr-core 0.1.22に unframed で約3分間接続し，3,433件のイベントを収録した．イベントの seq は `136532` から `139964` まで1ずつ増えた．`machine` を含むイベントはなかった．`status` イベント19件すべてで `params.data` の直下に `status` キーがあった．null を明示したのは `t1fb` 宛ての2件だけで，その後この端末には `finished` が届いた．全件の対象端末が初回スナップショットに含まれていた．

`labels`イベント5件にはいずれも`data.labels`だけがあった．修正前の`EventLines`に収録データを通すと，`t188`，`t1c0`，`t1b8`の端末レコードが消えた．レコード全体の置換を選ぶ三項演算子の`nil`が，`ExpressibleByNilLiteral`によって`JSONValue.null`になり，さらにOptionalに包まれていた．その値がOptional bindingを通過し，レコード全体を置き換えていた．このため，消えた端末宛ての後続の更新も適用されなかった．修正後は`data.record`がnullでない`labels`イベントだけがレコード全体を置き換える．それ以外は既存の端末のラベルだけを更新し，状態を保持する．両方のイベント形式に回帰テストを追加した（`HerdrKitTests.swift`の`testLabelsWithoutRecordPreserveTerminalStatus`と`testLabelsWithRecordReplaceTerminalRecord`）．

開始時の agent 数は13件で，修正前の再生では9件に減った．修正後に同じ収録を再生すると，3端末のレコードはすべて保持され，終了時は12件だった．減った1件は，終了前に状態が消えた `t1fb` である．同じ `labels` の不具合が11月30日にスマートフォンで「0 agents」と表示された原因かどうかは未確認である．今回の収録は別に開いた unframed 購読によるもので，実機での検証にはスマートフォン自身の framed 接続での記録が必要になる．

## 調べる箇所

1. **スマートフォンが受け取ったイベントのペイロードを確認する．** 端末が最初に消えた前後の `labels` と，対象端末の `status` イベントの内容を確認する．登録済みの端末については，`EventLines.apply` は引き続き `status`，`records`，`reported` を `data` からコピーする．`status` が欠落しているか明示的に null なら，`statusWord` と `statusApp` はともに nil になる（`EventLines.swift:129`，`JSONValue.swift:15`）．
2. **スマートフォンでの seq フィルタを確認する．** `EventLines.push` は，`uint64` として取得した seq が保存済みの seq 以下のイベントを読み飛ばす．保存値を超える seq が届くか，`missed` メッセージがスナップショットを置き換えて新しい seq を渡せば，イベントを再び適用できる（`EventLines.swift:77–85`）．
3. **稼働中の購読で flush が止まる可能性は低い．** `onUpdate` が nil の場合，`flushIfReady` は `scheduled` を解除する前に戻る（`HerdrClient.swift:557`）．`AppStore.wire` は必ず `onUpdate` を設定し，その `didSet` は `scheduled` の値にかかわらず `flushIfReady` を再度キューに入れる（`AppStore.swift:653`，`HerdrClient.swift:501`）．コールバックの初期値は nil で，購読のキャンセル時やクライアントの teardown 時にも nil になる（`HerdrClient.swift:529`，`AppStore.swift:629`）．
4. **イベントチャネルが閉じたかを確認する．** 現在の generation で `onClose` が呼ばれ，クライアントがまだあれば，`AppStore.wire` が設定したハンドラが再購読を試みる．成功すると，generation を確認したうえで新しい購読を設定し，そのスナップショットを適用する（`AppStore.swift:659–669`）．古い接続でこの処理が走ったかは未確認である．

クライアントが消費済みの credit を補充しないことで credit が枯渇する可能性は，受信処理の実装から除外できる．クライアントは購読時に1 MiB の credit を付与し，イベントのデータフレームを受け取るたびに，更新が発生しない場合もペイロードのバイト数に相当する credit を返す（`HerdrClient.swift:299` と `:409`〜`:413`）．

## スマートフォンなしで再現する方法

- box で別の `hc connect` セッションを unframed モードで開始し，以下の2行を送る．標準入力を開いたまま agent の状態が変わるのを待つ．生のイベント行で，`labels` と `status` の各イベントの `params.data` の構造，対象の端末がスナップショットや後続イベントで登録済みか，seq が保存値を下回っていないかを確認する．この手順で調べるのは診断用に開いた購読のペイロードである．問題が起きる接続への配信を確認するには，スマートフォン側で `EventLines.push` が解析する前の framed イベントデータを取得する（`HerdrClient.swift:411` と `:537`）．

  ```json
  {"jsonrpc":"2.0","id":0,"method":"hello","params":{"generation":1}}
  {"jsonrpc":"2.0","id":1,"method":"events.subscribe","params":{}}
  ```

- agent を起動・終了させ，状態を変えながら `herdr-probe --host <ssh-host> events 3600` を実行する．アプリと同じ `HerdrClient` を使う．probe は適用済みのイベントと終了時点の受信行数を出力する．ログ出力を追加し，`lineCount`，配信された `EventUpdate` の件数，端末ごとのプログラムキーを1分ごとに記録する．端末の状態を `hc ls --json` と `hc get <t> --json` の結果と比較する．
- スマートフォンで診断する場合は，受信行数，適用した更新数，最後の seq を診断画面に追加する．これらの値から，行の受信が止まった場合と，受信が続いてもストアが更新されない場合を区別できる．

## 修正までの回避策

アプリを8秒より長くバックグラウンドに置いてから戻す．接続中のアプリはバックグラウンドに移って8秒後に切断し，復帰時に再接続して新しいスナップショットを読み込む．接続処理中に復帰すると，進行中の接続をキャンセルして接続し直す．時間切れで再試行が停止した場合も，復帰時に再試行を開始する．ネットワークが切り替わると，その時点から最長180秒間，再接続を試みる．再試行の上限は，時間切れで停止していた時間を除いて累計360秒である．手動で切断した場合や，SSH認証またはホストキーの確認に失敗した場合は，自動で再接続しない．

## 同じ日に agent が減った別の原因

この日の13:40に，box の core を入れ替えて再起動した．当時の報告によると，再起動前に稼働していた agent は終了し，端末は shell として復帰した．このときの件数の減少は別の事象である．
