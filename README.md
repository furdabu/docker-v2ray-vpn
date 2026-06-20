# Docker V2Ray/Xray VPN (VLESS + Reality)

Docker 上で Xray-core を動かし、**VLESS + Reality (XTLS-Vision)** で通信する VPN です。

- 高度な暗号化: Xray-core による最新の TLS/uTLS 実装
- トラフィック難読化: Reality が実在サイトの TLS ハンドシェイクを借用し、検出を回避
- 証明書不要: 独自証明書の発行は不要(Reality が借用先の証明書を利用)
- Cloudflare 不経由: グローバルIPへ直接接続
- カスタムポート: 既定は `9443`(変更可)
- Shadowrocket 対応: iOS Shadowrocket にリンク/QR で取り込み可能
- 既存 Caddy 非干渉: 443 を使わないため、稼働中の Caddy や各サイトに影響しません

## 構成

```
docker-v2ray-vpn/
├── docker-compose.yml        # Xray サービス定義 (9443/tcp)
├── config/
│   ├── config.template.json  # 設定テンプレート(プレースホルダ入り・コミット対象)
│   └── config.json           # 生成物(gen-keys.sh が作成・コミット禁止)
├── scripts/
│   ├── gen-keys.sh           # 鍵/UUID/shortId 生成 + config.json 生成
│   └── gen-client.sh         # クライアント接続情報の生成
├── client/                   # 接続リンク・QR の出力先(コミット禁止)
├── .env.example              # 設定の雛形
├── .env                      # 実設定(コミット禁止)
└── .secrets.env              # 生成された鍵類(コミット禁止)
```

## 前提

- Docker / Docker Compose が利用可能であること
- ルーターで `9443/tcp` を、このホスト(`192.168.100.31`)へポート転送していること
- 接続先のグローバルIP もしくはホスト名が分かっていること

## セットアップ手順

### 1. 設定ファイルを用意

```bash
cd /home/dabu/opt/docker-v2ray-vpn
cp .env.example .env
```

`.env` を編集し、最低限 `PUBLIC_HOST`(接続先のグローバルIP かホスト名)を設定します。

| 変数 | 説明 | 既定値 |
| --- | --- | --- |
| `PUBLIC_HOST` | クライアントが接続する先のグローバルIP/ホスト名(必須) | (空) |
| `PUBLIC_PORT` | クライアントが接続するポート | `9443` |
| `REALITY_DEST` | TLS を借用する実在サイト `host:port` | `www.microsoft.com:443` |
| `REALITY_SERVERNAME` | 借用先の SNI(`REALITY_DEST` のホストと一致) | `www.microsoft.com` |
| `REMARK` | クライアントに表示される名前 | `reality-vpn` |

### 2. 鍵と設定を生成

```bash
./scripts/gen-keys.sh
```

実行すると以下が行われます。

- x25519 鍵ペア(privateKey / publicKey)を生成
- UUID と shortId を生成
- `config/config.json` をテンプレートから生成
- `.secrets.env` に鍵類を保存(パーミッション 600)
- `client/connection.txt` に接続情報と共有リンクを出力(`qrencode` があれば `client/qr.png` も生成)

### 3. 起動

```bash
docker compose up -d
docker compose logs -f xray
```

### 4. クライアントへ取り込み

`client/connection.txt` に出力された共有リンク(`vless://...`)をコピーします。

#### iOS Shadowrocket
1. 共有リンクをコピーする
2. Shadowrocket を開くとクリップボードから取り込み確認が表示される
   - 出ない場合は右上の「+」→ タイプを `Import`/`Subscribe` にしてリンクを貼り付け
3. 追加されたサーバーを選び、接続をオンにする
4. QR(`client/qr.png`)からの読み取りでも取り込めます

#### PC (v2rayN / v2rayNG など)
- 共有リンクをそのままインポートしてください

## 借用先(REALITY_DEST)について

Reality は指定した実在サイトの TLS ハンドシェイクに偽装します。借用先は次の条件を満たすサイトを選びます。

- TLS 1.3 + HTTP/2 に対応している
- アクセスが多く、ブロックされにくい大規模サイト

例: `www.microsoft.com:443` / `dl.google.com:443` / `www.apple.com:443`

変更したら `gen-keys.sh` を再実行し、クライアント側の SNI も合わせてください。

## 動作確認

借用先の TLS が応答するか(ローカルから):

```bash
openssl s_client -connect 192.168.100.31:9443 -servername www.microsoft.com </dev/null 2>/dev/null | head
```

正規の証明書チェーン(借用先のもの)が返れば、Reality の偽装は機能しています。

## トラブルシュート

| 症状 | 確認ポイント |
| --- | --- |
| 接続できない | ルーターで `9443/tcp` が当ホストへ転送されているか。`PUBLIC_HOST` が正しいか |
| すぐ切断される | クライアントの SNI / publicKey / shortId が `client/connection.txt` と一致しているか |
| `gen-keys.sh` で鍵抽出に失敗 | `docker run --rm ghcr.io/xtls/xray-core x25519` の出力形式を確認 |
| ログを見たい | `docker compose logs -f xray` |
| 設定変更を反映 | `config/config.json` 変更後に `docker compose restart xray` |

## セキュリティ注意

`.env` / `.secrets.env` / `config/config.json` / `client/` には鍵や UUID が含まれます。これらは `.gitignore` 済みで、リポジトリにコミットしないでください。
