#!/usr/bin/env bash
# Atomic GitHub Releases OTA updater for Luckfox Pico Ultra (eth0/wlan0)
# Config file: /etc/luckfox-ota.env (chmod 600)
#   GITHUB_REPO="OWNER/REPO"
#   ASSET_NAME="app-armv7l.tar.gz"
#   APP_DIR="/opt/luckfox-app"
#   APP_SERVICE="luckfox-ui.service"
#   GITHUB_TOKEN=""   # Optional, for private repos only

set -euo pipefail

CONF="${OTA_CONFIG:-/etc/luckfox-ota.env}"
if [[ ! -f "$CONF" ]]; then
  echo "[OTA] Config file missing: $CONF" >&2
  exit 1
fi
# shellcheck disable=SC1090
source "$CONF"

GITHUB_REPO="${GITHUB_REPO:?GITHUB_REPO not set}"
ASSET_NAME="${ASSET_NAME:?ASSET_NAME not set}"
APP_DIR="${APP_DIR:-/opt/luckfox-app}"
APP_SERVICE="${APP_SERVICE:-luckfox-ui.service}"
RELEASES_DIR="${APP_DIR}/releases"
STATE_FILE="${APP_DIR}/current_version"
TMP_DIR="$(mktemp -d /tmp/luckfox-ota.XXXXXX)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$RELEASES_DIR"

AUTH_ARGS=()
if [[ -n "${GITHUB_TOKEN:-}" ]]; then
  AUTH_ARGS=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
fi

API_URL="https://api.github.com/repos/${GITHUB_REPO}/releases/latest"
echo "[OTA] Checking ${API_URL} ..."
REL_JSON="$(curl -fsSL --connect-timeout 10 --max-time 30 \
  -H "Accept: application/vnd.github+json" "${AUTH_ARGS[@]}" "$API_URL")"

TAG="$(echo "$REL_JSON" | python3 -c 'import sys,json; print(json.load(sys.stdin).get("tag_name",""))')"
if [[ -z "$TAG" ]]; then
  echo "[OTA] No tag_name found in release response." >&2
  exit 1
fi

CURRENT_TAG=""
[[ -f "$STATE_FILE" ]] && CURRENT_TAG="$(cat "$STATE_FILE" | tr -d '[:space:]')"
if [[ "$TAG" == "$CURRENT_TAG" ]]; then
  echo "[OTA] Already up to date (${TAG})."
  exit 0
fi

ASSET_URL="$(echo "$REL_JSON" | python3 -c "import sys,json; d=json.load(sys.stdin); print(next((a['browser_download_url'] for a in d.get('assets',[]) if a['name']=='${ASSET_NAME}'),''))")"
SUMS_URL="$(echo "$REL_JSON" | python3 -c "import sys,json; d=json.load(sys.stdin); print(next((a['browser_download_url'] for a in d.get('assets',[]) if a['name']=='SHA256SUMS'),''))")"

if [[ -z "$ASSET_URL" || -z "$SUMS_URL" ]]; then
  echo "[OTA] Release ${TAG} missing ${ASSET_NAME} or SHA256SUMS asset." >&2
  exit 1
fi

echo "[OTA] Downloading ${ASSET_NAME} and SHA256SUMS for ${TAG} ..."
curl -fsSL --connect-timeout 10 --max-time 300 "${AUTH_ARGS[@]}" -o "${TMP_DIR}/${ASSET_NAME}" "$ASSET_URL"
curl -fsSL --connect-timeout 10 --max-time 30 "${AUTH_ARGS[@]}" -o "${TMP_DIR}/SHA256SUMS" "$SUMS_URL"

EXPECTED_SUM="$(awk -v f="$ASSET_NAME" '$2==f || $2==("*"f) {print $1; exit}' "${TMP_DIR}/SHA256SUMS")"
if [[ -z "$EXPECTED_SUM" ]]; then
  echo "[OTA] ${ASSET_NAME} not listed in SHA256SUMS." >&2
  exit 1
fi

ACTUAL_SUM="$(sha256sum "${TMP_DIR}/${ASSET_NAME}" | awk '{print $1}')"
if [[ "$EXPECTED_SUM" != "$ACTUAL_SUM" ]]; then
  echo "[OTA] SHA256 mismatch! Expected ${EXPECTED_SUM}, got ${ACTUAL_SUM}" >&2
  exit 1
fi

TARGET_DIR="${RELEASES_DIR}/${TAG}"
rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"
tar -xzf "${TMP_DIR}/${ASSET_NAME}" -C "$TARGET_DIR"

PREV_TARGET=""
[[ -L "${APP_DIR}/current" ]] && PREV_TARGET="$(readlink -f "${APP_DIR}/current")"

echo "[OTA] Switching symlink -> ${TARGET_DIR}"
ln -sfn "$TARGET_DIR" "${APP_DIR}/current.new"
mv -Tf "${APP_DIR}/current.new" "${APP_DIR}/current"
echo "$TAG" > "${STATE_FILE}"

echo "[OTA] Restarting ${APP_SERVICE} ..."
if ! systemctl restart "$APP_SERVICE"; then
  echo "[OTA] Restart failed! Rolling back..." >&2
  if [[ -n "$PREV_TARGET" && -d "$PREV_TARGET" ]]; then
    ln -sfn "$PREV_TARGET" "${APP_DIR}/current.new"
    mv -Tf "${APP_DIR}/current.new" "${APP_DIR}/current"
    systemctl restart "$APP_SERVICE" || true
  fi
  exit 1
fi

echo "[OTA] Successfully updated to ${TAG}."
