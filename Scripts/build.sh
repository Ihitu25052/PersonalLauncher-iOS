#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-A}" in
  A) variant=A; version=0.3.0; number=5;;
  B) variant=B; version=0.3.1; number=6;;
  *) echo 'Variant must be A or B'; exit 2;;
esac
command -v xcodebuild >/dev/null || { echo 'macOS with Xcode required'; exit 2; }
cp "Config/registry-$variant.json" Launcher/registry.json
trap 'cp Config/registry-A.json Launcher/registry.json' EXIT
mkdir -p build
xcodebuild -project PersonalLauncher.xcodeproj -scheme PersonalLauncher -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/DerivedData-$variant" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$number" build
app="build/DerivedData-$variant/Build/Products/Release-iphoneos/PersonalLauncher.app"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist" | grep -Fx com.personal.launcher.proof
stage=$(mktemp -d)
mkdir "$stage/Payload"
ditto "$app" "$stage/Payload/PersonalLauncher.app"
bash Scripts/embed_probes.sh "$stage/Payload/PersonalLauncher.app" "$variant"
output="$PWD/build/PersonalLauncher-RuntimeProbe-$variant-unsigned.ipa"
rm -f "$output"
(cd "$stage" && zip -qry "$output" Payload)
rm -rf "$stage"
(cd build && shasum -a 256 "$(basename "$output")" > "$(basename "$output").sha256")
