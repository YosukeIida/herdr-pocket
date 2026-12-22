#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

git diff --quiet HEAD -- || { echo "commit first: the build number is the commit count of HEAD" >&2; exit 1; }
version="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml)"
build="$(git rev-list --count HEAD)"
tag="v$version+$build"
[ -z "$(git tag -l "$tag")" ] || { echo "$tag was already uploaded; commit or bump MARKETING_VERSION in project.yml" >&2; exit 1; }

out="build/testflight/$version-$build"
xcodegen generate
xcodebuild archive -project Herdr.xcodeproj -scheme Herdr -configuration Release \
  -destination generic/platform=iOS -archivePath "$out/Herdr.xcarchive" \
  -skipPackagePluginValidation -allowProvisioningUpdates CURRENT_PROJECT_VERSION="$build"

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
  -exportPath "$out" -allowProvisioningUpdates

git tag "$tag"
echo "uploaded $version ($build) and tagged $tag; TestFlight shows it once App Store Connect finishes processing"
