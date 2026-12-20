#!/bin/sh
# Signs an arm64 runtime's Wine loader (wine.app) so it can run Windows programs. arm64 macOS reserves
# the low 4 GB of every process, where Windows programs expect to live; Apple's
# com.apple.developer.cross-architecture-support entitlement (macOS 26.4+) lets Wine take it back, and
# macOS only grants it to an app bundle that embeds a provisioning profile allowing it.
#
# Needs GS_ARM64_PROFILE in config.env: a provisioning profile for an App ID with the
# Cross-architecture Compatibility capability, and its certificate's identity in the login keychain.
# The bundle ID, team and identity all come from the profile. Runs on the Mac that runs the runtime.
#
# Usage: arm64/sign.sh [LIBRARIES]   (default: GS_RUNTIME)
set -eu
GS_HOME=$(cd "$(dirname "$(realpath "$0")")/.." && pwd)
# shellcheck source=scripts/wine-env.sh
. "$GS_HOME/scripts/wine-env.sh"
OUT=${1:-$GS_RUNTIME}
: "${GS_ARM64_PROFILE:?set GS_ARM64_PROFILE in $GS_CONFIG (see arm64/README.md)}"
[ -f "$GS_ARM64_PROFILE" ] || {
  echo "no provisioning profile at $GS_ARM64_PROFILE" >&2
  exit 1
}

app=$(find "$OUT/Wine/lib/wine/aarch64-unix" -maxdepth 1 -name '*.app' | head -n 1)
[ -n "$app" ] || {
  echo "no loader app in $OUT/Wine/lib/wine/aarch64-unix: is this an arm64 runtime?" >&2
  exit 1
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
security cms -D -i "$GS_ARM64_PROFILE" >"$tmp/profile.plist"
get() { plutil -extract "$1" raw "$tmp/profile.plist"; }
app_id=$(get 'Entitlements.com\.apple\.application-identifier')
team=$(get 'Entitlements.com\.apple\.developer\.team-identifier')
[ "$(get 'Entitlements.com\.apple\.developer\.cross-architecture-support' 2>/dev/null)" = true ] || {
  echo "the profile doesn't allow com.apple.developer.cross-architecture-support" >&2
  exit 1
}
expires=$(get ExpirationDate)
[ "$(date +%s)" -lt "$(date -j -u -f %Y-%m-%dT%H:%M:%SZ "$expires" +%s)" ] || {
  echo "the profile expired on $expires" >&2
  exit 1
}
# The identity is the profile's first certificate, by SHA-1, which codesign accepts in place of a name.
get DeveloperCertificates.0 | base64 -d >"$tmp/cert.der"
identity=$(shasum -a 1 "$tmp/cert.der" | awk '{ print toupper($1) }')
security find-identity -v -p codesigning | grep -q "$identity" || {
  echo "the profile's certificate isn't in the keychain with its private key" >&2
  exit 1
}

cat >"$tmp/entitlements.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>com.apple.application-identifier</key>
	<string>$app_id</string>
	<key>com.apple.developer.team-identifier</key>
	<string>$team</string>
	<key>com.apple.developer.cross-architecture-support</key>
	<true/>
</dict>
</plist>
EOF

# The bundle ID has to be the profile's; Wine's own is CrossOver's. And CrossOver's plist names the executable
# wineloader while Wine's build calls it wine: with the name wrong, codesign signs the bundle as having no
# executable, and the loader runs without the entitlement.
exe=$(ls "$app/Contents/MacOS")
[ "$(echo "$exe" | wc -l)" -eq 1 ] || {
  echo "expected one executable in $app/Contents/MacOS" >&2
  exit 1
}
plutil -replace CFBundleIdentifier -string "${app_id#*.}" "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string "$exe" "$app/Contents/Info.plist"
cp "$GS_ARM64_PROFILE" "$app/Contents/embedded.provisionprofile"
codesign -f -s "$identity" --entitlements "$tmp/entitlements.plist" "$app"
codesign --verify --strict "$app"
# The executable itself must carry the entitlement; check, rather than trust the bundle.
codesign -d --entitlements - "$app/Contents/MacOS/$exe" 2>&1 | grep -q cross-architecture-support || {
  echo "the loader came out without the entitlement" >&2
  exit 1
}
echo "signed $(basename "$app") as ${app_id#*.}, profile expires $expires"
