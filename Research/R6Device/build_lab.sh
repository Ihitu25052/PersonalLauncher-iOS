#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]]
stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
app="$stage/Payload/PersonalLauncherLab.app"; mkdir -p "$app" build
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=18.0 -fobjc-arc -O1 -framework UIKit -framework Foundation Research/R6Device/host.m -o "$app/PersonalLauncherLab"
if codesign -dv "$app/PersonalLauncherLab" >/dev/null 2>&1; then codesign --remove-signature "$app/PersonalLauncherLab"; fi
python3 - "$app" <<'PY'
import pathlib,plistlib,sys
p=pathlib.Path(sys.argv[1]); (p/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':'PersonalLauncherLab','CFBundleIdentifier':'com.personal.launcher.r6lab','CFBundleDisplayName':'PL Launcher','CFBundleName':'PersonalLauncherLab','CFBundlePackageType':'APPL','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'4','CFBundleShortVersionString':'0.4.91','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'18.0','UIDeviceFamily':[1],'LSRequiresIPhoneOS':True,'UIRequiredDeviceCapabilities':['arm64'],'UILaunchScreen':{},'CFBundleURLTypes':[{'CFBundleURLName':'com.personal.launcher.r6lab.shortcuts','CFBundleURLSchemes':['pllauncher-r9'],'CFBundleTypeRole':'Editor'}],'UIApplicationShortcutItems':[{'UIApplicationShortcutItemType':'pllauncher.translate','UIApplicationShortcutItemTitle':'Select Translate','UIApplicationShortcutItemIconType':'UIApplicationShortcutIconTypeSearch'},{'UIApplicationShortcutItemType':'pllauncher.tethercam','UIApplicationShortcutItemTitle':'Select TetherCam','UIApplicationShortcutItemIconType':'UIApplicationShortcutIconTypeCapturePhoto'}],'NSCameraUsageDescription':'Experimental TetherCam test; deny unless separately reviewed.','NSLocalNetworkUsageDescription':'Experimental TetherCam test; deny unless separately reviewed.'}))
PY
xcrun otool -hv "$app/PersonalLauncherLab"
output="$PWD/build/PersonalLauncher-R6Lab-host-unsigned.ipa"; rm -f "$output"
(cd "$stage" && zip -qry "$output" Payload)
(cd build && shasum -a 256 "$(basename "$output")" > "$(basename "$output").sha256")
