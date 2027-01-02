#!/bin/bash
# Signs the exported App Store version of Contact with Apple's sandbox on, to try it on this Mac.
# It sends nothing anywhere. What comes out cannot be uploaded yet: that takes an App Store
# certificate, a provisioning profile and an installer package.
#
#   tools/store-mac.sh build/Contact-store.zip build/store
#
# Optional environment variables:
#   SIGN_IDENTITY  certificate name or hash (default: the Developer ID Application certificate)
#   TRY_ID         another bundle identifier, such as game.contact.try, so that what you do while
#                  trying it out does not end up in the progress of the real store version
set -euo pipefail

fail() { echo "error: $*" >&2; exit 1; }

[ $# -eq 2 ] || fail "usage: $0 <exported zip> <folder for the app>"
input=$1
output=$2
here=$(cd "$(dirname "$0")" && pwd)

[ -f "$input" ] || fail "$input not found"
[ ! -e "$output/Contact.app" ] || fail "$output/Contact.app already exists"

identity=${SIGN_IDENTITY:-}
if [ -z "$identity" ]; then
    found=$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}' | sort -u)
    [ -n "$found" ] || fail "no Developer ID Application certificate in this keychain; set SIGN_IDENTITY"
    [ "$(echo "$found" | wc -l)" -eq 1 ] || fail "several Developer ID certificates found; set SIGN_IDENTITY"
    identity=$found
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ditto -x -k "$input" "$work"
app="$work/Contact.app"
[ -d "$app" ] || fail "no Contact.app in $input"
pack="$app/Contents/Resources/Contact.pck"
# The soldiers' recordings are not in the repository, so a build can come out without them.
grep -aq "models/motions\.res" "$pack" || fail "this build has no models/motions.res; see \"How soldiers move\" in the README"
# Without this word in it, the game would try to update itself from GitHub, which the sandbox stops.
LC_ALL=C grep -aqE '_custom_features.{1,16}store' "$pack" || fail "this is not the App Store version; export the preset \"App Store\""

if [ -n "${TRY_ID:-}" ]; then
    plutil -replace CFBundleIdentifier -string "$TRY_ID" "$app/Contents/Info.plist"
fi
codesign --force --options runtime --timestamp=none --entitlements "$here/store.entitlements" --sign "$identity" "$app"
codesign --verify --strict --verbose=2 "$app"

mkdir -p "$output"
ditto "$app" "$output/Contact.app"
echo "Done: $output/Contact.app"
