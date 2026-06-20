#!/usr/bin/env bash
#
# .secrets.env を読み込み、VLESS+Reality の接続リンクと
# Shadowrocket 取り込み手順を client/ 以下に出力する。
# gen-keys.sh から自動で呼ばれるが、単体でも再実行できる。
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

SECRETS="${ROOT_DIR}/.secrets.env"
CLIENT_DIR="${ROOT_DIR}/client"
LINK_FILE="${CLIENT_DIR}/connection.txt"
QR_FILE="${CLIENT_DIR}/qr.png"

err() { echo "ERROR: $*" >&2; exit 1; }

[ -f "${SECRETS}" ] || err ".secrets.env がありません。先に ./scripts/gen-keys.sh を実行してください。"
# shellcheck disable=SC1090
set -a; . "${SECRETS}"; set +a

: "${UUID:?}" "${PUBLIC_KEY:?}" "${SHORT_ID:?}" "${PUBLIC_HOST:?}"
PUBLIC_PORT="${PUBLIC_PORT:-9443}"
REALITY_SERVERNAME="${REALITY_SERVERNAME:-www.microsoft.com}"
REMARK="${REMARK:-reality-vpn}"

mkdir -p "${CLIENT_DIR}"

# URL エンコード済みの remark(スペースなどに備える)
REMARK_ENC="$(printf '%s' "${REMARK}" | sed 's/ /%20/g')"

VLESS_LINK="vless://${UUID}@${PUBLIC_HOST}:${PUBLIC_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SERVERNAME}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#${REMARK_ENC}"

cat > "${LINK_FILE}" <<EOF
========================================
 VLESS + Reality 接続情報
========================================
名前 (Remark)     : ${REMARK}
アドレス (Address): ${PUBLIC_HOST}
ポート (Port)     : ${PUBLIC_PORT}
UUID              : ${UUID}
Flow              : xtls-rprx-vision
TLS / Security    : reality
SNI / ServerName  : ${REALITY_SERVERNAME}
Fingerprint       : chrome
PublicKey (pbk)   : ${PUBLIC_KEY}
ShortId (sid)     : ${SHORT_ID}
Network           : tcp

----------------------------------------
 共有リンク (Shadowrocket / v2rayN 等に貼り付け)
----------------------------------------
${VLESS_LINK}

----------------------------------------
 Shadowrocket への取り込み手順
----------------------------------------
1. 上の共有リンクをコピーする
2. Shadowrocket を開くと自動でクリップボードから取り込み確認が出る
   (出ない場合は右上の「+」→ タイプ「Subscribe/Import」で貼り付け)
3. 追加されたサーバーを選んで接続をオンにする

QR コードからの取り込みも可能です(client/qr.png)。
EOF

echo "==> 接続情報を書き出しました: ${LINK_FILE}"

# QR コード生成(任意。qrencode があれば PNG を出力)
if command -v qrencode >/dev/null 2>&1; then
  qrencode -o "${QR_FILE}" "${VLESS_LINK}"
  echo "==> QR コードを書き出しました: ${QR_FILE}"
else
  echo "    (qrencode 未導入のため QR は未生成。'sudo pacman -S qrencode' 等で導入後に再実行すると ${QR_FILE} を生成します)"
fi

echo
echo "----- 共有リンク -----"
echo "${VLESS_LINK}"
