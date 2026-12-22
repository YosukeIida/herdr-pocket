# Headscale 0.29.6環境で iPhone の SSH 接続がタイムアウトした事例

2026年12月6日，Herdr Pocket の「Starting herdr-core」で表示が止まった．アプリは SSH 接続を開く前にこの表示に切り替わる．同じ iPhone の別の SSH クライアントでも，Mac Studio ともう1台への接続がタイムアウトした．Mac からもう1台への SSH 接続は通り，Mac 上の herdr-core はアプリと同じ hello 要求に応答した．

Tailscale のバージョンは iPhone が1.106.4，Mac Studio が1.102.4，比較先が1.96.4だった．調整サーバーは Headscale v0.29.6+dirty を返した．Mac が受け取ったネットワークマップでは，3台とも対応機能を示す値が142だった．Mac から iPhone への端末発見用 ping は DERP 経由で応答したが，WireGuard を通る TSMP はタイムアウトした．直後の Mac 側の記録は，iPhone 宛てに312バイト送信，受信0バイト，ハンドシェイクの成立記録なしだった．Mac の iPhone 宛ての経路は Tailscale に向き，TCP 22番も待ち受けていた．

この挙動は [Headscale の修正 #3724](https://github.com/juanfont/headscale/pull/3724) と一致する．該当する版では，ネットワークマップを受け取る端末自身の対応機能が相手端末の情報にも入る．Tailscale 1.106で新しい鍵交換方式が加わり，対応機能の誤通知によって旧版の端末とトンネルを確立できなくなる条件が生じた．iPhone の更新時刻と，iPhone 自身が受け取ったマップは未確認である．

各リリースのソースにある `CurrentCapabilityVersion` は，iPhone の1.106.4が152，Mac の1.102.4が142，比較先ルーターの1.96.4が133である．Mac に届いた値は3台とも142で，対応機能の誤通知を実測で確認できた．上流の修正によると，新しい鍵交換方式を使う条件は相手の値が152以上である．ルーターは独立した SSH 接続試験の宛先として使用した．Mac の DERP マップには東京の中継先として Tailscale 運営のホストが載っていた．

この修正は [Headscale v0.29.8](https://github.com/juanfont/headscale/releases/tag/v0.29.8) に入っている．共用サーバーを更新する際は現行ビルドの作成方法を確認し，[公式の更新手順](https://headscale.net/stable/setup/upgrade/) に従って設定とデータベースをバックアップする．復旧の判定には，端末ごとの対応機能の値，WireGuard のハンドシェイク成立，iPhone の Herdr Pocket でのセッション表示を確認する．診断時点では復旧確認は未了である．

12月6日，[macOS スタンドアロン版の Stable 更新フィード](https://pkgs.tailscale.com/stable/appcast.xml) では，macOS 13.0以降に1.106.4が配布されていた．日本の App Store の配布版は macOS 用が1.104.7，iOS 用が1.106.4だった．Mac Studio の OS は27.2.1で，スタンドアロン版のアプリ本体と稼働中のネットワーク拡張はどちらも1.102.4だった．更新の手動確認は日本時間15時20分に記録されている．画面に表示された判定結果はログからは確認できなかった．
