#!/bin/zsh
# Builds a universal Despacer.app, signs it with Developer ID (hardened runtime,
# secure timestamp), notarizes and staples it, then zips it to build/Despacer.zip
# for the GitHub release. The README and mattsenter.com link to
# https://github.com/MattSenter/despacer/releases/latest/download/Despacer.zip,
# so the asset keeps that name on every release.
#
# One-time setup (stores notary credentials in your keychain):
#   xcrun notarytool store-credentials despacer-notary \
#     --key <AuthKey_XXXX.p8> --key-id <KEY_ID> --issuer <ISSUER_ID>
#
# Usage:
#   scripts/release.sh            # uses the "despacer-notary" keychain profile
#   NOTARY_PROFILE=other scripts/release.sh
#   scripts/release.sh --publish  # also creates the GitHub release v<version>
set -euo pipefail
cd "${0:A:h}/.."

TEAM_ID="SD44498F6T"
PROFILE="${NOTARY_PROFILE:-despacer-notary}"
APP=build/Despacer.app
ZIP=build/Despacer.zip
VERSION=$(sed -n 's/^VERSION="\(.*\)"$/\1/p' build.sh)

ARCHS="arm64 x86_64" ./build.sh

SIGN_ID="${APP_SIGN_ID:-$(security find-identity -v -p codesigning | grep -Eo '"Developer ID Application[^"]*\('$TEAM_ID'\)"' | head -1 | tr -d '"')}"
if [[ -z "$SIGN_ID" ]]; then
  echo "No Developer ID Application identity for team $TEAM_ID found." >&2
  exit 1
fi

echo "Signing with $SIGN_ID"
codesign --force --options runtime --timestamp --sign "$SIGN_ID" "$APP"
codesign --verify --strict --verbose=2 "$APP"
lipo -archs "$APP/Contents/MacOS/Despacer"

echo "Notarizing (profile: $PROFILE)"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"

# Re-zip so the shipped archive carries the stapled ticket.
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"
spctl --assess --type execute --verbose "$APP"
echo "Release ready: $ZIP (version $VERSION)"

if [[ "${1:-}" == "--publish" ]]; then
  gh release create "v$VERSION" "$ZIP" --title "Despacer $VERSION" \
    --notes "Signed and notarized by Apple. Unzip and drag Despacer to your Applications folder. Requires macOS 14 Sonoma or later; runs natively on Apple silicon and Intel Macs."
fi
