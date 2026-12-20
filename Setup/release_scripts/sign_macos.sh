#!/bin/bash
# Signs the Mac app with the Developer ID certificate and has Apple notarize it, so it opens with no
# "Apple could not verify" warning. Used by .github/workflows/release.yml; see Documentation/releasing.md for where each
# setting comes from.
#
#   Setup/release_scripts/sign_macos.sh app <App.app>     sign everything inside it, then the app (hardened runtime)
#   Setup/release_scripts/sign_macos.sh dmg <file.dmg>    sign the disk image, notarize it, staple the ticket to it
#
# Reads from the environment:
#   MACOS_CERT_P12_BASE64, MACOS_CERT_PASSWORD   the "Developer ID Application" certificate and its key (.p12)
#   NOTARY_KEY_P8_BASE64, NOTARY_KEY_ID, NOTARY_ISSUER_ID   an App Store Connect API key, for notarizing
#   SIGN_IDENTITY   instead of the certificate: a signing identity already in the keychain ("-" = ad hoc, to try the
#                   hardened runtime locally; nothing is notarized then)
# With none of them set it signs nothing and says so: a build that is only for trying stays unsigned.
set -euo pipefail

usage() { echo "usage: $0 app <App.app> | dmg <file.dmg>" >&2; exit 2; }
[ "$#" -eq 2 ] || usage
what="$1" target="$2"
here="$(cd "$(dirname "$0")/../.." && pwd)"  # repo root (this file is in Setup/release_scripts/)
entitlements="$here/Frontend/app/macos/Runner/Release.entitlements"
keychain="$HOME/Library/Keychains/accompanist-signing.keychain-db"

if [ -z "${SIGN_IDENTITY:-}" ] && [ -z "${MACOS_CERT_P12_BASE64:-}" ]; then
  echo "::warning::No Developer ID certificate (MACOS_CERT_P12_BASE64): $target is left unsigned, and macOS will warn whoever opens it."
  exit 0
fi

# The identity to sign with: the certificate, imported into a keychain of its own (once per run).
identity() {
  if [ -n "${SIGN_IDENTITY:-}" ]; then echo "$SIGN_IDENTITY"; return; fi
  : "${MACOS_CERT_PASSWORD:?MACOS_CERT_PASSWORD is needed with MACOS_CERT_P12_BASE64}"
  if [ ! -f "$keychain" ]; then
    local password p12
    password="$(uuidgen)"
    p12="$(mktemp -t cert).p12"
    printf '%s' "$MACOS_CERT_P12_BASE64" | base64 --decode > "$p12"
    security create-keychain -p "$password" "$keychain"
    security set-keychain-settings -lut 3600 "$keychain"
    security unlock-keychain -p "$password" "$keychain"
    security import "$p12" -k "$keychain" -P "$MACOS_CERT_PASSWORD" -T /usr/bin/codesign >/dev/null
    rm -f "$p12"
    # Lets codesign use the key without a password prompt (there is no one to answer it on a build machine).
    security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
    security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
  fi
  local found
  found="$(security find-identity -v -p codesigning "$keychain" | grep 'Developer ID Application' | head -1 | awk '{print $2}')"
  [ -n "$found" ] || { echo "::error::The certificate has no 'Developer ID Application' identity in it" >&2; exit 1; }
  echo "$found"
}

sign() { codesign --force --timestamp --options runtime --sign "$id" "$@"; }

case "$what" in
  app)
    [ -d "$target" ] || { echo "error: $target is not an app" >&2; exit 1; }
    id="$(identity)"
    [ "$id" = "-" ] && sign() { codesign --force --options runtime --sign - "$@"; }
    # Inside-out: every library and framework first (deepest first), then the app with its entitlements.
    # (codesign --deep would sign everything with the app's entitlements, which is wrong for the libraries.)
    while IFS= read -r -d '' item; do
      sign "$item"
    done < <(find "$target/Contents/Frameworks" "$target/Contents/MacOS" -depth \
      \( -name '*.dylib' -o -name '*.framework' -o -name '*.so' \) -print0 2>/dev/null)
    sign --entitlements "$entitlements" "$target"
    codesign --verify --strict --deep "$target"
    echo "signed $target ($id)"
    ;;
  dmg)
    [ -f "$target" ] || { echo "error: $target is not a file" >&2; exit 1; }
    id="$(identity)"
    if [ "$id" = "-" ]; then
      echo "ad hoc identity: $target is not signed or notarized"
      exit 0
    fi
    codesign --force --timestamp --sign "$id" "$target"
    : "${NOTARY_KEY_P8_BASE64:?NOTARY_KEY_P8_BASE64 is needed to notarize}"
    : "${NOTARY_KEY_ID:?NOTARY_KEY_ID is needed to notarize}"
    : "${NOTARY_ISSUER_ID:?NOTARY_ISSUER_ID is needed to notarize}"
    key="$(mktemp -t notary).p8"
    trap 'rm -f "$key"' EXIT
    printf '%s' "$NOTARY_KEY_P8_BASE64" | base64 --decode > "$key"
    echo "sending $target to Apple to be notarized (usually a few minutes)..."
    result="$(xcrun notarytool submit "$target" --key "$key" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" \
      --wait --timeout 45m --output-format json)"
    echo "$result"
    status="$(printf '%s' "$result" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("status",""))')"
    if [ "$status" != "Accepted" ]; then
      submission="$(printf '%s' "$result" | /usr/bin/python3 -c 'import json,sys; print(json.load(sys.stdin).get("id",""))')"
      [ -n "$submission" ] && xcrun notarytool log "$submission" --key "$key" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER_ID" || true
      echo "::error::Apple did not notarize $target (status: ${status:-unknown}); its log is above"
      exit 1
    fi
    # The ticket goes into the disk image, so it opens without a warning even offline.
    xcrun stapler staple "$target"
    xcrun stapler validate "$target"
    # The checksum the package script wrote is of the image before it was signed.
    (cd "$(dirname "$target")" && shasum -a 256 "$(basename "$target")" > "$(basename "$target").sha256")
    echo "notarized $target"
    ;;
  *) usage ;;
esac
