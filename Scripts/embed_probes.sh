#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$1"
variant="$2"
case "$variant" in A) modules=(A B);; B) modules=(A B C);; *) exit 2;; esac
mkdir -p "$app/Frameworks"
tag=0
for letter in "${modules[@]}"; do
  tag=$((tag+1))
  name="RuntimeProbe$letter"
  fw="$app/Frameworks/$name.framework"
  mkdir -p "$fw"
  xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -dynamiclib -Os -fvisibility=hidden -DPROBE_TAG="$tag" -install_name "@rpath/$name.framework/$name" Runtime/probe.c -o "$fw/$name"
  python3 - "$fw/Info.plist" "$name" "$letter" <<'PY'
import plistlib,sys
with open(sys.argv[1],'wb') as f:
    plistlib.dump({'CFBundleExecutable':sys.argv[2], 'CFBundleIdentifier':'com.personal.launcher.proof.runtime'+sys.argv[3].lower(), 'CFBundleName':sys.argv[2], 'CFBundlePackageType':'FMWK','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'16.0'},f)
PY
  xcrun otool -hv "$fw/$name"
  xcrun nm -gU "$fw/$name" | grep -q '_pl_probe_run$'
done
