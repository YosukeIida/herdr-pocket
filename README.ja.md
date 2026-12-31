<p align="center"><img src="docs/images/icon.png" width="112" height="112" alt=""></p>

<h1 align="center">Herdr Pocket</h1>

<p align="center">
  <a href="https://herdr.dev">herdr</a>は、Claude CodeやCodexなどのコーディングエージェントを動かすデスクトップ端末アプリおよびデーモン（<code>herdr-core</code>）です。Herdr Pocketは、自分のマシンの<code>herdr-core</code>にSSHで接続し、稼働中のエージェントの状態確認、返答、端末操作を行えるiPhone・iPad向けネイティブアプリ（SwiftUI）です。
</p>

<p align="center">
  Xcodeでソースからビルドして導入します（App Storeや公開TestFlightでの一般配布はありません）。<a href="https://github.com/zzulanas/herdr-ios">zzulanas/herdr-ios</a>をフォークした非公式のアプリで、herdrプロジェクトとは提携していません。
</p>

<p align="center">
  <a href="#インストール"><strong>Xcodeでビルド</strong></a> ·
  <a href="#主な機能">主な機能</a> ·
  <a href="#安全性">安全性</a> ·
  <a href="docs/development.ja.md">開発</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/iOS-26%2B-blue" alt="iOS 26+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-Apache--2.0-blue" alt="Apache-2.0"></a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/home-dark.webp">
    <img src="docs/images/home-light.webp" width="270" alt="Needs you、Working、Idleごとにエージェントを分類し、下部にSpacesを表示するHerdr PocketのHome画面">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/chat-dark.webp">
    <img src="docs/images/chat-light.webp" width="270" alt="表や書式付きの返答、折り畳まれた作業サマリー、ヘッダーのコンテキストウィンドウ使用量を表示するChat画面">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/permission-dark.webp">
    <img src="docs/images/permission-light.webp" width="270" alt="質問と番号付きの選択ボタンを表示する許可の確認画面">
  </picture>
</p>

## 主な機能

SwiftUIで構築されており、ライトとダークの両方の外観に対応しています。

### Home

Homeでは、返事待ちかエラーの状態にあるエージェントをすべて**Needs you**に表示します。その下に**Working**、**Done**（完了済みで未確認）、**Idle**が続きます。

サブエージェントは階層の深さにかかわらず、親エージェントの下に表示されます。親が一覧にない場合や親より緊急度が高い場合は、自分の状態に対応する区分に独立した行が表示されます。**Done**と**Idle**の緊急度は同じです。件数はエージェント自身の状態で集計します。たとえば、返事待ちの親の下にある作業中のサブエージェントは、**Working**の件数に含まれます。表示する行がない区分は、見出しも表示されません。

続けてherdrのデスクトップアプリと同じ**Spaces**が並び、Git worktreeは元のチェックアウトの下にまとまります。各行の右に表示される`t14`などのラベルは、herdrの端末番号です。

デスクトップアプリのどのタブにも属さない端末は、該当するスペースの下に**No tab**と表示されます。行をタップすると端末が開きます。**Other terminals**に並ぶのは、該当するスペースがない端末だけです。

### Chat

エージェントとの会話を、端末画面そのままではなく表や書式付きのメッセージとして表示します。完了した作業は`Edited 2 files, ran 3 commands · 5m 18s`のように1行に折り畳まれており、タップすると展開できます。ヘッダーのリングには、取得できる場合にコンテキストウィンドウの使用量が表示されます。Chatを開いても端末には接続しないため、デスクトップ側の端末サイズは変わりません。

- **対応エージェント**: Claude Code、Codex、OpenCode、Antigravity、ompの5種類に対応しています。その他のプログラムはTerminalで操作します。
- **セッション設定**: 権限モード、モデル、effortをアプリから変更できます（Claude CodeとCodexのみ対応）。権限モードの変更中にClaude Codeが回答待ちになった場合は、モードの切り替えを中止します。
- **スラッシュコマンド**: 入力欄に`/`を入力すると、コマンドとスキルの候補が表示されます（対応する5種類すべてで利用できます）。
- **添付ファイル**: 写真、カメラ撮影、ファイルを添付でき、クリップボードの画像も貼り付けられます（1件あたり20 MBまで）。添付ファイルはマシンの作業フォルダの`.herdr-pocket/attachments/`に保存され、そのパスがエージェントに渡されます。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/slash-dark.webp">
    <img src="docs/images/slash-light.webp" width="400" alt="Chat入力欄の上にコマンドとスキルの候補、下部にモデルとeffortの設定を表示する画面">
  </picture>
</p>

### 許可の確認

番号で回答できるときはChatとTerminalに回答ボタンが表示されます。質問や承認対象がカードに収まらないときは、Chatの「Read full question」で全文を確認してください。質問や承認対象の一部が画面外にあるときは、「Read visible lines」でアプリが照合できる範囲を確認できます。画面外の行を読むにはパソコンで端末の表示領域を縦に広げてください。回答ボタンを押すと、質問、承認対象、選択肢、選択位置を再確認します。Claude Codeのプランをスクロールした場合は、表示中の手順を照合します。プランの上に表示される経過時間は照合対象に含めません。変更があれば現在の質問を表示し、回答を送らなかったことを知らせます。

ChatとTerminalはマシンと端末の組ごとに下書きを共有します。エージェントが回答を待っている間は、どちらの入力欄でもメッセージを送信せず、下書きを残します。文章で回答するにはTerminalで「Show keyboard」をタップしてください。送信に失敗しても下書きは残ります。「May have been sent」と表示されたときは、再送する前にTerminalで送信結果を確認してください。

### New agent

Claude Code、Codex、Shell、その他対応するエージェントを選び、spaceまたは新しいフォルダで起動できます。Shellを除き、最初の指示を付けて起動することもできます。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/new-dark.webp">
    <img src="docs/images/new-light.webp" width="400" alt="起動するプログラム、配置先のspaceまたはフォルダ、最初の指示を設定するNew agent画面">
  </picture>
</p>

### Terminal、Files、Changes

**Terminal**では、実際の端末画面をそのまま表示して操作できます。最初はデスクトップ側と同じサイズで表示され、ピンチ操作で拡大できます。**Fit to phone**を選ぶとiPhoneの画面幅に合わせて表示されます。キーボードの上部には`esc`、`tab`、`⇧tab`、`ctrl`、`alt`、矢印、`^C`の各キーが並びます。

**Files**では、エージェントのプロジェクト内のファイルを参照し、ファイル名または中身で検索できます。PDF、Word、Excel、PowerPoint、画像、テキストファイルを開けるほか、Markdownは書式付きで表示できます（256 MiBまで対応）。

**Changes**では、コミットしていないGitの変更をファイルごとの色付き差分として確認できます（読み取り専用）。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/terminal-dark.webp">
    <img src="docs/images/terminal-light.webp" width="270" alt="端末出力とキーボード上部の拡張キーを表示するHerdr PocketのTerminal画面">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/files-dark.webp">
    <img src="docs/images/files-light.webp" width="270" alt="検索欄とプロジェクト内のフォルダ・ファイル一覧を表示するHerdr PocketのFiles画面">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/changes-dark.webp">
    <img src="docs/images/changes-light.webp" width="270" alt="変更されたファイルの色付きGit差分を表示するHerdr PocketのChanges画面">
  </picture>
</p>

### 通知

エージェントが返事を待つときや作業を終えたときに、アプリを閉じていても通知が届き、タップするとそのエージェントが開きます。通知は自分のマシンからApple（APNs）へ直接送信され、中継サーバーはありません。通知から直接返答することはできません。

アプリは接続時にマシンのcore IDを記録します。通知をタップすると、保存済みの送信元マシンに切り替わります。保存済みのIDに一致するものがなく、core IDが未取得のマシンが1台だけなら、そのマシンに接続し、IDが一致した場合にエージェントを開きます。未取得のマシンが複数ある場合は、各マシンに一度ずつ接続してください。送信元が不明な場合や端末がすでに終了している場合は、理由を表示します。送信元のマシンに接続できなかった場合は、その旨を表示します。その後で再接続しても、エージェントは自動で開きません。複数のマシンを保存していると、core IDを含まない通知からはエージェントを開けません。送信元に接続し、**Settings → Notifications → Update notifier**をタップしてください。

### Mods

herdrのデスクトップアプリ用に作成した自作modをビルド時に同梱し、iPhoneで動作させられます。対応しているAPIは一部のみです。

## インストール

### 必要な環境

- **Mac**: Xcode 26.2以降、[XcodeGen](https://github.com/yonaskolb/XcodeGen)
- **iPhoneまたはiPad**: iOS 26以降
- **接続先マシン（macOSまたはLinux）**: `herdr-core` 0.1.11以降、SSHサーバー、Python 3（Chat、Files、Changesで使用）。iPhoneから到達できる環境で利用します（外部から接続する場合はTailscaleなどのVPNを使います）。

### 1. ビルド

```sh
git clone https://github.com/YosukeIida/herdr-pocket && cd herdr-pocket
cp Config/Local.example.xcconfig Config/Local.xcconfig
xcodegen generate
open Herdr.xcodeproj
```

`Config/Local.xcconfig`に自分のTeam IDとbundle IDを設定し、Xcodeで`Herdr` schemeをiPhone向けに実行します。無料のAppleアカウントを使う場合は、同じファイル内の`HERDR_ENTITLEMENTS`の行のコメントを外します（この場合、通知は利用できません）。

### 2. ペアリング

接続先マシンでこのリポジトリの`scripts/pair.sh`を実行すると、QRコードが表示されます（`qrencode`または`nix`が必要です）。アプリで**Add machine → Scan pairing code**を開いて読み取るか、コードを貼り付けます。QRコードの扱いについては[安全性](#安全性)を確認してください。

ペアリングを使わない場合は、アプリに表示される公開鍵を`~/.ssh/authorized_keys`に追加するか、パスワードまたは既存の鍵でログインします。初回接続時は、ホストキーのフィンガープリントを確認してから進みます。

手動で設定する場合、**Port**を空欄にするとSSHのポート番号は22になります。別のポートを使う場合は1から65535までの整数を入力してください。番号の前後にある空白や改行は無視されます。

### 3. 通知（任意）

有料のApple Developerアカウントで作成するAPNsの鍵（`.p8`）が必要です。アプリで**Settings → Notifications → Set up on** `<マシン名>`を開いて鍵を選択すると、接続先マシンに通知用の小さなプログラムがインストールされます。

`AuthKey_ABCDE12345.p8`やそのコピーの`AuthKey_ABCDE12345 2.p8`を選択すると、**Key ID**に`ABCDE12345`が入ります。手動で変更したIDはファイルを選び直しても変わりません。ファイル名から再度入力するには、**Key ID**を空欄にしてからファイルを選択してください。通知の状態が**Check failed**の場合は、**Retry notifier check**をタップしてください。

### 自動再接続

通信が途切れると、アプリは直前の画面を表示したまま、フォアグラウンドで最長180秒間、再接続を試みます。以前に接続したマシンなら、アプリの起動時に接続できなかったときも再試行します。ネットワークが切り替わった場合の再試行期間は、切り替えから最長180秒間です。時間切れで停止していた時間を除き、再試行は累計360秒で終了します。時間切れになったら「Retry」をタップしてください。アプリに戻ったときも再試行します。

初めてのマシンに接続できなかった場合、SSH認証に失敗した場合、ホストキーが未確認または変更された場合、手動で切断した場合は、自動で再接続しません。

## 安全性

> [!WARNING]
> ペアリング用のQRコードにはSSHの秘密鍵が含まれています。このコードを入手した人は、接続先マシンでコマンドを実行できます。他者には見せないでください。アクセスを取り消すには、`~/.ssh/authorized_keys`から該当行を削除します。

- ペアリング用の鍵で起動できるのは`herdr-core connect`のみですが、`herdr-core`を通じてコマンドの実行と端末の操作ができます。
- 接続はiPhoneと接続先マシンの間のSSHのみで、中継サーバーはありません。鍵とホストキーはiPhoneのKeychainに保存されます。
- 通知の本文にはプロジェクト名やエージェントの質問が含まれることがあり、AppleのAPNsを経由します。
- HTMLファイルのプレビューでは、スクリプトとネットワークの読み込みが許可されます。

## 制限

- 初期段階のアプリです。
- 同じフォルダに同じ名前のCodexの会話が2つあると、Chatが取り違えることがあります。
- `herdr-core`に追加したほかのマシン（`hc machine add`）は表示されません。アプリに1台ずつ登録する必要があります。

## 開発

開発者向けの情報は[docs/development.ja.md](docs/development.ja.md)を参照してください。

## クレジット

- Zach Zulanas（`zzulanas`）による[zzulanas/herdr-ios](https://github.com/zzulanas/herdr-ios)のフォークです。
- アイコン、テーマ、プログラムのアイコンは[herdr](https://herdr.dev)および[herdr-app](https://github.com/herdrdev/herdr-app)を基にしています。
- Chat画面は[Heeler](https://github.com/ZingerLittleBee/Heeler)を参考にしています。

## ライセンス

[Apache-2.0](LICENSE)ライセンスで公開しています。第三者のライセンスは[NOTICE](NOTICE)を参照してください。
