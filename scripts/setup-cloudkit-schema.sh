#!/usr/bin/env bash
# Creates the full CloudKit schema in the Development environment, including the
# system cloudkit.share type, then opens the CloudKit Console to deploy it to Production.
#
# Run it on your Mac with your iPhone connected and unlocked:
#
#   TEAM_ID=ABCDE12345 scripts/setup-cloudkit-schema.sh
#
# It picks the connected iPhone itself; to choose one, also set DEVICE_UDID (from
# `xcrun devicectl list devices`).
#
# It builds a Debug copy of Cana, installs it on the iPhone, launches it in schema
# setup mode (a throwaway store, so your real chart isn't touched), and prints
# the result. Afterwards, reinstall Cana from TestFlight.
set -euo pipefail

cd "$(dirname "$0")/.."

: "${TEAM_ID:?Set TEAM_ID to your Apple Developer Team ID, e.g. TEAM_ID=ABCDE12345 $0}"
BUNDLE_ID=$(grep -E '^\s+APP_BUNDLE_ID:' project.yml | head -1 | awk '{print $2}')
CONTAINER_ID=$(grep -E '^\s+ICLOUD_CONTAINER_ID:' project.yml | head -1 | awk '{print $2}')
BUILD_DIR="build/schema-setup"

command -v xcodegen >/dev/null || { echo "Installing XcodeGen…"; brew install xcodegen; }

echo "▸ Looking for a connected iPhone…"
if [ -n "${DEVICE_UDID:-}" ]; then
  DEVICE_NAME="${DEVICE_NAME:-iPhone}"
else
  DEVICES_JSON=$(mktemp)
  xcrun devicectl list devices --json-output "$DEVICES_JSON" >/dev/null
  # A physical, paired iPhone. Newer Xcode also lists simulators here, and reports
  # connection state in different fields, so filter on what's stable.
  DEVICE_LINE=$(python3 - "$DEVICES_JSON" <<'PY' || true
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
def ok(d):
    hw, conn = d.get("hardwareProperties", {}), d.get("connectionProperties", {})
    return (hw.get("platform") == "iOS"
            and hw.get("reality", "physical") == "physical"
            and conn.get("pairingState", "paired") == "paired"
            and conn.get("tunnelState") != "unavailable")
phones = [d for d in devices if ok(d)]
# Prefer one that's already connected.
phones.sort(key=lambda d: d.get("connectionProperties", {}).get("tunnelState") != "connected")
if phones:
    d = phones[0]
    print(d["hardwareProperties"].get("udid", ""), d.get("deviceProperties", {}).get("name", "iPhone"))
PY
)
  rm -f "$DEVICES_JSON"
  read -r DEVICE_UDID DEVICE_NAME <<< "$DEVICE_LINE" || true
fi
if [ -z "${DEVICE_UDID:-}" ]; then
  echo "No connected iPhone found. Connect it with a cable, unlock it and try again,"
  echo "or name it yourself: DEVICE_UDID=<UDID from 'xcrun devicectl list devices'> TEAM_ID=... $0"
  exit 1
fi
echo "  Using $DEVICE_NAME ($DEVICE_UDID)"

echo "▸ Generating the Xcode project…"
xcodegen generate --quiet

echo "▸ Building a Debug copy (CloudKit Development environment)…"
xcodebuild build \
  -project Cana.xcodeproj \
  -scheme Cana \
  -configuration Debug \
  -destination "id=$DEVICE_UDID" \
  -derivedDataPath "$BUILD_DIR" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  -quiet

APP_PATH=$(find "$BUILD_DIR/Build/Products/Debug-iphoneos" -maxdepth 1 -name "*.app" | head -1)
[ -n "$APP_PATH" ] || { echo "Build finished but no .app was found."; exit 1; }

echo "▸ Installing on ${DEVICE_NAME}…"
xcrun devicectl device install app --device "$DEVICE_UDID" "$APP_PATH" >/dev/null

echo "▸ Running schema setup (keep the iPhone unlocked; this takes up to a minute)…"
LOG=$(mktemp)
xcrun devicectl device process launch \
  --device "$DEVICE_UDID" \
  --console \
  --terminate-existing \
  -- "$BUNDLE_ID" -initializeCloudKitSchema 2>&1 | tee "$LOG" | grep --line-buffered "CANA" || true

if grep -q "CANA_SCHEMA_OK" "$LOG"; then
  echo
  echo "✅ Development schema is complete, including cloudkit.share."
  echo
  echo "Next:"
  echo "  1. In the CloudKit Console (opening now): Development → Deploy Schema Changes… → Deploy."
  echo "     The list should include \"Create cloudkit.share type\"."
  echo "  2. Reinstall Cana from TestFlight on $DEVICE_NAME (this replaced it with a Debug copy)."
  open "https://icloud.developer.apple.com/dashboard/database/teams/$TEAM_ID/containers/$CONTAINER_ID/environments/DEVELOPMENT/types"
else
  echo
  echo "❌ Schema setup didn't finish. Full output:"
  cat "$LOG"
  exit 1
fi
