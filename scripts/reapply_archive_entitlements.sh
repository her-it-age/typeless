#!/usr/bin/env bash
set -euo pipefail

# Re-applies resolved App Group entitlements onto an unsigned .xcarchive
# so that `xcodebuild -exportArchive` with Cloud Signing (`-allowProvisioningUpdates`)
# requests matching App Store provisioning profiles for all 3 targets.

ARCHIVE_PATH="${1:?Usage: reapply_archive_entitlements.sh <archive_path> <app_group_id>}"
APP_GROUP_ID="${2:?Usage: reapply_archive_entitlements.sh <archive_path> <app_group_id>}"

APP_BUNDLE="${ARCHIVE_PATH}/Products/Applications/PersonalTypeless.app"
PLUGINS_DIR="${APP_BUNDLE}/PlugIns"
TMP_ENTITLEMENTS_DIR="$(mktemp -d)"

trap 'rm -rf "${TMP_ENTITLEMENTS_DIR}"' EXIT

render_entitlements() {
  local src="$1"
  local dst="$2"
  sed "s|\$(APP_GROUP_ID)|${APP_GROUP_ID}|g" "$src" > "$dst"
  plutil -lint "$dst"
}

render_entitlements "Sources/TypelessApp/TypelessApp.entitlements" "${TMP_ENTITLEMENTS_DIR}/app.entitlements"
render_entitlements "Sources/TypelessKeyboard/TypelessKeyboard.entitlements" "${TMP_ENTITLEMENTS_DIR}/keyboard.entitlements"
render_entitlements "Sources/TypelessLiveActivity/TypelessLiveActivity.entitlements" "${TMP_ENTITLEMENTS_DIR}/liveactivity.entitlements"

echo "Applying entitlements to TypelessKeyboard.appex..."
codesign --force --sign "-" \
  --entitlements "${TMP_ENTITLEMENTS_DIR}/keyboard.entitlements" \
  "${PLUGINS_DIR}/TypelessKeyboard.appex"

echo "Applying entitlements to TypelessLiveActivity.appex..."
codesign --force --sign "-" \
  --entitlements "${TMP_ENTITLEMENTS_DIR}/liveactivity.entitlements" \
  "${PLUGINS_DIR}/TypelessLiveActivity.appex"

echo "Applying entitlements to PersonalTypeless.app..."
codesign --force --sign "-" \
  --entitlements "${TMP_ENTITLEMENTS_DIR}/app.entitlements" \
  "${APP_BUNDLE}"

echo "Verifying embedded App Group entitlements:"
codesign -d --entitlements :- "${APP_BUNDLE}"
codesign -d --entitlements :- "${PLUGINS_DIR}/TypelessKeyboard.appex"
codesign -d --entitlements :- "${PLUGINS_DIR}/TypelessLiveActivity.appex"
