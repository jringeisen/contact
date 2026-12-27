#!/bin/bash
# Signs the exported Contact app, has Apple scan it, and writes a zip that opens without a warning.
# Runs on a Mac. The certificate and the notary password stay in that Mac's keychain.
#
#   ./sign-mac.sh Contact-mac.zip Contact-mac-signed.zip
#
# Optional environment variables:
#   SIGN_IDENTITY   certificate name or hash, needed only if the keychain has more than one
#   NOTARY_PROFILE  name of the saved notary login (default: contact-notary)
set -euo pipefail

fail() { echo "error: $*" >&2; exit 1; }

[ $# -eq 2 ] || fail "usage: $0 <exported zip> <signed zip>"
input=$1
output=$2
profile=${NOTARY_PROFILE:-contact-notary}

[ -f "$input" ] || fail "$input not found"
[ ! -e "$output" ] || fail "$output already exists"
xcrun --find notarytool >/dev/null 2>&1 || fail "notarytool not found; install Xcode 13 or later"

identity=${SIGN_IDENTITY:-}
if [ -z "$identity" ]; then
    found=$(security find-identity -v -p codesigning | awk '/"Developer ID Application:/ {print $2}' | sort -u)
    [ -n "$found" ] || fail "no Developer ID Application certificate in this keychain"
    [ "$(echo "$found" | wc -l)" -eq 1 ] || fail "several Developer ID certificates found; set SIGN_IDENTITY"
    identity=$found
fi

xcrun notarytool history --keychain-profile "$profile" >/dev/null ||
    fail "cannot use the notary login \"$profile\"; save it with: xcrun notarytool store-credentials $profile"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ditto -x -k "$input" "$work"
app="$work/Contact.app"
[ -d "$app" ] || fail "no Contact.app in $input"
# The soldiers' recordings are not in the repository, so a build can come out without them.
grep -aqr "models/motions\.res" "$app/Contents/Resources" || fail "this build has no models/motions.res; see \"How soldiers move\" in the README"

echo "Signing"
codesign --force --options runtime --timestamp --sign "$identity" "$app"
codesign --verify --strict --verbose=2 "$app"

echo "Sending to Apple's notary service"
ditto -c -k --keepParent "$app" "$work/upload.zip"
xcrun notarytool submit "$work/upload.zip" --keychain-profile "$profile" --wait --output-format json >"$work/result.json" ||
    { cat "$work/result.json" >&2; fail "submission failed"; }
id=$(plutil -extract id raw -o - "$work/result.json")
status=$(plutil -extract status raw -o - "$work/result.json")
xcrun notarytool log "$id" --keychain-profile "$profile" || true
[ "$status" = "Accepted" ] || fail "Apple returned: $status"

echo "Attaching the approval and checking it"
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose=2 "$app"

ditto -c -k --keepParent "$app" "$output"
echo "Done: $output"
