#!/usr/bin/env bash
# Installs the prebuilt ModelBar.app in this unzipped release folder.
set -euo pipefail
cd "$(dirname "$0")"

APP="ModelBar.app"
APPLICATIONS_DIR="${MODELBAR_APPLICATIONS_DIR:-/Applications}"

[[ -d "$APP" ]] || { echo "Run this from the unzipped release folder."; exit 1; }
[[ -d "$APPLICATIONS_DIR" ]] || { echo "Applications folder not found: $APPLICATIONS_DIR" >&2; exit 1; }

MACHINE_ARCH="$(uname -m)"
if ! file "$APP/Contents/MacOS/ModelBar" | grep -qw "$MACHINE_ARCH"; then
  echo "This ModelBar build does not match this Mac ($MACHINE_ARCH)." >&2
  echo "Download the $MACHINE_ARCH zip instead." >&2
  exit 1
fi

# Downloaded files are quarantined; this app is ad-hoc signed, not notarized.
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true

echo "==> Installing ModelBar to $APPLICATIONS_DIR"
osascript -e 'quit app "ModelBar"' >/dev/null 2>&1 || true
rm -rf "$APPLICATIONS_DIR/$APP"
ditto "$APP" "$APPLICATIONS_DIR/$APP"
xattr -dr com.apple.quarantine "$APPLICATIONS_DIR/$APP" 2>/dev/null || true
open "$APPLICATIONS_DIR/$APP"

echo
echo "Done. ModelBar appears in the menu bar; click the ModelBar icon to open it."
echo
echo "To uninstall later (app, local data, preferences and Keychain entries), run:"
echo "  \"$PWD/uninstall.sh\""
echo "Keep this folder for that, or download the release zip again."
