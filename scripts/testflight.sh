#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

git diff --quiet HEAD -- || { echo "commit first: the build number is the commit count of HEAD" >&2; exit 1; }
version="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml)"
build="$(git rev-list --count HEAD)"
tag="v$version+$build"
[ -z "$(git tag -l "$tag")" ] || { echo "$tag was already uploaded; commit or bump MARKETING_VERSION in project.yml" >&2; exit 1; }

asc="${HERDR_POCKET_ASC:-$HOME/.config/herdr-pocket/asc/env}"
[ -r "$asc" ] || { echo "no App Store Connect API key settings at $asc (see docs/development.md, TestFlight)" >&2; exit 1; }
. "$asc"
auth="-allowProvisioningUpdates -authenticationKeyPath $ASC_KEY_PATH -authenticationKeyID $ASC_KEY_ID -authenticationKeyIssuerID $ASC_ISSUER_ID"

out="build.noindex/testflight/$version-$build"
xcodegen generate
xcodebuild archive -project Herdr.xcodeproj -scheme Herdr -configuration Release \
  -destination generic/platform=iOS -archivePath "$out/Herdr.xcarchive" \
  -skipPackagePluginValidation $auth CURRENT_PROJECT_VERSION="$build" \
  'OTHER_CFLAGS=$(inherited) "-fmacro-prefix-map=$(HOME)=."'

python3 scripts/check-build-paths.py "$out/Herdr.xcarchive/Products/Applications/Herdr.app"

team="$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:Team' "$out/Herdr.xcarchive/Info.plist")"
cat > "$out/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>signingStyle</key><string>automatic</string>
  <key>teamID</key><string>$team</string>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
xcodebuild -exportArchive -archivePath "$out/Herdr.xcarchive" -exportOptionsPlist "$out/ExportOptions.plist" \
  -exportPath "$out" $auth

git tag "$tag"
echo "uploaded $version ($build) and tagged $tag; TestFlight shows it once App Store Connect finishes processing"
