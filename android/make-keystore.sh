#!/usr/bin/env bash
# Creates the release keystore once. Keep yomiko.keystore safe: every future build must be signed with it,
# otherwise Android refuses to install an update over the previous version.
set -euo pipefail
command -v keytool >/dev/null || { echo "keytool not found (install a JDK)"; exit 1; }
read -r -s -p "Choose a keystore password: " PASS; echo
keytool -genkeypair -v -keystore yomiko.keystore -alias yomiko -keyalg RSA -keysize 2048 -validity 36500 \
  -storepass "$PASS" -keypass "$PASS" -dname "CN=Yomiko, O=Krisuu24"
base64 -w0 yomiko.keystore > yomiko.keystore.b64 2>/dev/null || base64 yomiko.keystore | tr -d '\n' > yomiko.keystore.b64
echo
echo "Now add these GitHub repository secrets (Settings -> Secrets and variables -> Actions):"
echo "  ANDROID_KEYSTORE_BASE64   = contents of yomiko.keystore.b64"
echo "  ANDROID_KEYSTORE_PASSWORD = the password you just typed"
echo "  ANDROID_KEY_ALIAS         = yomiko"
echo "  ANDROID_KEY_PASSWORD      = the same password"
echo "Never commit yomiko.keystore (it is in .gitignore)."
