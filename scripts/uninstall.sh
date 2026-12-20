#!/usr/bin/env bash
# Removes ModelBar, its local data, preferences, and saved Keychain credentials.
set -euo pipefail

BUNDLE_ID="com.krisidmisso.modelbar.ModelBar"
APPLICATIONS_DIR="${MODELBAR_APPLICATIONS_DIR:-/Applications}"

osascript -e 'quit app "ModelBar"' >/dev/null 2>&1 || true
rm -rf "$APPLICATIONS_DIR/ModelBar.app"
rm -rf "$HOME/Library/Application Support/ModelBar"
defaults delete "$BUNDLE_ID" >/dev/null 2>&1 || true
rm -rf "$HOME/Library/Caches/$BUNDLE_ID"
rm -rf "$HOME/Library/Saved Application State/$BUNDLE_ID.savedState"
rm -rf "$HOME/Library/Containers/$BUNDLE_ID"

# Delete every generic password the app stored for its service.
while security delete-generic-password -s "$BUNDLE_ID" >/dev/null 2>&1; do :; done

echo "ModelBar removed."
