#!/usr/bin/env bash
#
# Reality 用の鍵・UUID・shortId を生成し、テンプレートから
# config/config.json とクライアント用の接続情報を組み立てる。
#
# 使い方:
#   1. .env.example を .env にコピーして PUBLIC_HOST 等を編集
#   2. ./scripts/gen-keys.sh
#   3. docker compose up -d
#
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

XRAY_IMAGE="ghcr.io/xtls/xray-core:latest"
TEMPLATE="${ROOT_DIR}/config/config.template.json"
CONFIG_OUT="${ROOT_DIR}/config/config.json"
SECRETS_OUT="${ROOT_DIR}/.secrets.env"
ENV_FILE="${ROOT_DIR}/.env"

err() { echo "ERROR: $*" >&2; exit 1; }

command -v docker >/dev/null 2>&1 || err "docker が見つかりません"
[ -f "${TEMPLATE}" ] || err "テンプレートがありません: ${TEMPLATE}"

# .env を読み込み(無ければ既定値)
if [ -f "${ENV_FILE}" ]; then
  # shellcheck disable=SC1090
  set -a; . "${ENV_FILE}"; set +a
fi

PUBLIC_HOST="${PUBLIC_HOST:-}"
PUBLIC_PORT="${PUBLIC_PORT:-9443}"
REALITY_DEST="${REALITY_DEST:-www.microsoft.com:443}"
REALITY_SERVERNAME="${REALITY_SERVERNAME:-www.microsoft.com}"
REMARK="${REMARK:-reality-vpn}"

if [ -z "${PUBLIC_HOST}" ]; then
  err "PUBLIC_HOST が未設定です。.env に接続先のグローバルIPかホスト名を設定してください。"
fi

echo "==> x25519 鍵ペアを生成中..."
X25519_OUT="$(docker run --rm "${XRAY_IMAGE}" x25519)"
# 出力形式は Xray のバージョンで差異があるため両対応で抽出する
PRIVATE_KEY="$(printf '%s\n' "${X25519_OUT}" | grep -iE 'private' | head -n1 | awk -F': *' '{print $2}')"
PUBLIC_KEY="$(printf '%s\n' "${X25519_OUT}" | grep -iE 'public' | head -n1 | awk -F': *' '{print $2}')"
[ -n "${PRIVATE_KEY}" ] && [ -n "${PUBLIC_KEY}" ] || err "x25519 鍵の抽出に失敗しました:\n${X25519_OUT}"

echo "==> UUID を生成中..."
if command -v uuidgen >/dev/null 2>&1; then
  UUID="$(uuidgen | tr 'A-Z' 'a-z')"
else
  UUID="$(docker run --rm "${XRAY_IMAGE}" uuid)"
fi
[ -n "${UUID}" ] || err "UUID の生成に失敗しました"

echo "==> shortId を生成中..."
if command -v openssl >/dev/null 2>&1; then
  SHORT_ID="$(openssl rand -hex 8)"
else
  SHORT_ID="$(head -c 8 /dev/urandom | od -An -tx1 | tr -d ' \n')"
fi
[ -n "${SHORT_ID}" ] || err "shortId の生成に失敗しました"

echo "==> config/config.json を生成中..."
sed \
  -e "s|__UUID__|${UUID}|g" \
  -e "s|__REALITY_DEST__|${REALITY_DEST}|g" \
  -e "s|__REALITY_SERVERNAME__|${REALITY_SERVERNAME}|g" \
  -e "s|__PRIVATE_KEY__|${PRIVATE_KEY}|g" \
  -e "s|__SHORT_ID__|${SHORT_ID}|g" \
  "${TEMPLATE}" > "${CONFIG_OUT}"

echo "==> .secrets.env を保存中..."
cat > "${SECRETS_OUT}" <<EOF
# このファイルは gen-keys.sh が生成しました。秘匿情報のためコミット禁止。
UUID=${UUID}
PRIVATE_KEY=${PRIVATE_KEY}
PUBLIC_KEY=${PUBLIC_KEY}
SHORT_ID=${SHORT_ID}
PUBLIC_HOST=${PUBLIC_HOST}
PUBLIC_PORT=${PUBLIC_PORT}
REALITY_DEST=${REALITY_DEST}
REALITY_SERVERNAME=${REALITY_SERVERNAME}
REMARK=${REMARK}
EOF
chmod 600 "${SECRETS_OUT}"

# クライアント接続情報を生成
"${SCRIPT_DIR}/gen-client.sh"

echo
echo "完了しました。次のコマンドで起動できます:"
echo "  docker compose up -d"
