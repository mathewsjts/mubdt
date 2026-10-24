#!/usr/bin/env bash
# Builds MUBDT.app in ./build.
#
# macOS ties Screen Recording / Accessibility permissions to the app's designated requirement.
# With ad-hoc signing that requirement is the binary's hash, so every rebuild orphans the
# permissions: the toggle stays on in System Settings but no longer applies to the new app.
# To keep them across rebuilds, the app is signed with a self-signed certificate that lives in
# its own keychain (created on the first run). Set SIGN_IDENTITY to use another identity
# ("-" for ad-hoc). Whenever the designated requirement changes, the stale permissions are
# reset so they can be granted again.
set -euo pipefail
cd "$(dirname "$0")/.."

BUNDLE_ID=com.mathewsjts.mubdt
CERT_NAME="MUBDT Dev"
KEYCHAIN="$HOME/Library/Keychains/mubdt-signing.keychain-db"
KEYCHAIN_PASSWORD=mubdt # only guards this local dev signing key
REQUIREMENT_FILE=build/.designated-requirement

create_signing_keychain() {
  local tmp
  tmp=$(mktemp -d)
  /usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -subj "/CN=$CERT_NAME" \
    -addext "keyUsage=critical,digitalSignature" \
    -addext "extendedKeyUsage=critical,codeSigning" \
    -keyout "$tmp/key.pem" -out "$tmp/cert.pem" 2>/dev/null
  /usr/bin/openssl pkcs12 -export -inkey "$tmp/key.pem" -in "$tmp/cert.pem" \
    -out "$tmp/id.p12" -passout pass:"$KEYCHAIN_PASSWORD"
  security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  security set-keychain-settings "$KEYCHAIN" # no auto-lock
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  security import "$tmp/id.p12" -k "$KEYCHAIN" -P "$KEYCHAIN_PASSWORD" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
  rm -rf "$tmp"
  echo "Created signing certificate \"$CERT_NAME\" in $KEYCHAIN"
}

# codesign only finds identities in the user's keychain search list, so the signing keychain
# joins it just for the signature.
SEARCH_LIST=()
restore_search_list() {
  security list-keychains -d user -s "${SEARCH_LIST[@]}"
}

sign_with_dev_certificate() {
  [[ -f "$KEYCHAIN" ]] || create_signing_keychain
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
  local cert_hash
  cert_hash=$(security find-certificate -c "$CERT_NAME" -Z "$KEYCHAIN" | awk '/SHA-1/ { print $3 }')

  local keychain
  while IFS= read -r keychain; do
    [[ "$keychain" == "$KEYCHAIN" ]] || SEARCH_LIST+=("$keychain")
  done < <(security list-keychains -d user | sed -e 's/^ *"//' -e 's/"$//')
  trap restore_search_list EXIT
  security list-keychains -d user -s "${SEARCH_LIST[@]}" "$KEYCHAIN"
  codesign --force --deep --sign "$cert_hash" "$APP"
  restore_search_list
  trap - EXIT
}

swift build -c release --product MUBDT
APP=build/MUBDT.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/MUBDT" "$APP/Contents/MacOS/MUBDT"
cp Resources/Info.plist "$APP/Contents/Info.plist"

if [[ -n "${SIGN_IDENTITY:-}" ]]; then
  codesign --force --deep --sign "$SIGN_IDENTITY" "$APP"
else
  sign_with_dev_certificate
fi

requirement=$(codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => //p')
if [[ "$requirement" != "$(cat "$REQUIREMENT_FILE" 2>/dev/null)" ]]; then
  tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null
  tccutil reset Accessibility "$BUNDLE_ID" >/dev/null
  echo "$requirement" >"$REQUIREMENT_FILE"
  echo "Signature changed: Screen Recording and Accessibility were reset; grant them again on launch."
fi
echo "OK: $APP"
