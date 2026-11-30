#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo 'macOS ARM64 + Xcode required'; exit 2; }
stage=$(mktemp -d)
cp Launcher/registry.json "$stage/registry-original.json"
trap 'cp "$stage/registry-original.json" Launcher/registry.json; rm -rf "$stage"' EXIT
cp Config/registry-B.json Launcher/registry.json
mkdir -p build "$stage/Payload" "$stage/fixture"
xcodebuild -project PersonalLauncher.xcodeproj -scheme PersonalLauncher -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$PWD/build/DerivedData-R5" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= MARKETING_VERSION=0.4.0 CURRENT_PROJECT_VERSION=10 build
app="$stage/Payload/PersonalLauncher.app"
ditto build/DerivedData-R5/Build/Products/Release-iphoneos/PersonalLauncher.app "$app"
/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist" | grep -Fx com.personal.launcher.proof
/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Info.plist" | grep -Fx 10
bash Scripts/embed_probes.sh "$app" B
f="$stage/fixture"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -O1 -Wl,-fixup_chains -Wl,-export_dynamic -Wl,-headerpad,0x1000 Research/EntryProbe/fixture.c -o "$f/PLEntryProbe-executable"
if codesign -dv "$f/PLEntryProbe-executable" >/dev/null 2>&1; then codesign --remove-signature "$f/PLEntryProbe-executable"; fi
python3 Research/EntryProbe/convert_fixture.py --build-dir "$f"
python3 - "$f" "$app/Frameworks" <<'PY'
import json, pathlib, plistlib, shutil,sys
f, dest = map(pathlib.Path,sys.argv[1:]); m=json.loads((f/'entry-probe.json').read_text()); off=m['entry_offset']; assert isinstance(off,int) and 0<off<2**32 and off%4==0
(f/'entry_offset.h').write_text(f'#define PL_ENTRY_OFFSET {off}ULL\n')
for name in ['PLEntryProbe','PLEntryHarness']:
    path=dest/(name+'.framework')
    if name=='PLEntryProbe': shutil.copytree(f/(name+'.framework'),path)
    else: path.mkdir()
    (path/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':name,'CFBundleIdentifier':'com.personal.launcher.proof.'+name.lower(),'CFBundleName':name,'CFBundlePackageType':'FMWK','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'16.0'}))
PY
h="$app/Frameworks/PLEntryHarness.framework/PLEntryHarness"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -dynamiclib -Os -fvisibility=hidden -I "$f" -install_name '@rpath/PLEntryHarness.framework/PLEntryHarness' Research/DeviceEntry/harness.c -o "$h"
xcrun otool -hv "$h" "$app/Frameworks/PLEntryProbe.framework/PLEntryProbe"
xcrun nm -gU "$h" | grep -q '_pl_r3_probe$'
# R4: compile a second self-authored executable with UIKit classes, convert locally,
# and embed only its known framework and marker resource. No third-party IPA input.
u="$stage/ui-fixture"
mkdir -p "$u"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -fobjc-arc -O1 -Wl,-fixup_chains -Wl,-export_dynamic -Wl,-headerpad,0x1000 -framework UIKit -framework Foundation Research/UIKitFixture/fixture.m -o "$u/PLUIKitProbe-executable"
if codesign -dv "$u/PLUIKitProbe-executable" >/dev/null 2>&1; then codesign --remove-signature "$u/PLUIKitProbe-executable"; fi
python3 - "$u" "$app/Frameworks" <<'PY4'
import json, pathlib, plistlib, shutil, sys
sys.path.insert(0,str(pathlib.Path('Research/EntryProbe').resolve()))
import convert_fixture as c
c.NAME=b'@rpath/PLUIKitProbe.framework/PLUIKitProbe\0'
u, dest=map(pathlib.Path,sys.argv[1:]); name='PLUIKitProbe'
raw=(u/(name+'-executable')).read_bytes(); binary, metadata=c.convert_fixture(raw)
path=dest/(name+'.framework'); path.mkdir()
(path/name).write_bytes(binary); (path/name).chmod(0o755)
(path/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':name,'CFBundleIdentifier':'com.personal.launcher.proof.pluikitprobe','PLFixtureIdentity':'pl-r4-uikit-fixture-v1','CFBundleName':name,'CFBundlePackageType':'FMWK','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'16.0'}))
shutil.copyfile('Research/UIKitFixture/R4Marker.txt',path/'R4Marker.txt')
print('R4 converted UIKit fixture:',json.dumps(metadata))
PY4
ui="$app/Frameworks/PLUIKitProbe.framework/PLUIKitProbe"
xcrun otool -hv "$ui"
xcrun nm -gU "$ui" > "$u/symbols.txt"
grep -q '_pl_r4_marker$' "$u/symbols.txt"
grep -q '_pl_r4_create$' "$u/symbols.txt"
# R5: separate self-authored UIKit lifecycle executable, loaded on cold start.
cold="$stage/cold-fixture"
mkdir -p "$cold"
xcrun --sdk iphoneos clang -arch arm64 -miphoneos-version-min=16.0 -fobjc-arc -O1 -Wl,-fixup_chains -Wl,-export_dynamic -Wl,-headerpad,0x1000 -framework UIKit -framework Foundation Research/ColdLaunch/fixture.m -o "$cold/PLColdProbe-executable"
if codesign -dv "$cold/PLColdProbe-executable" >/dev/null 2>&1; then codesign --remove-signature "$cold/PLColdProbe-executable"; fi
python3 - "$cold" "$app/Frameworks" <<'PY5'
import json,pathlib,plistlib,shutil,sys
sys.path.insert(0,str(pathlib.Path('Research/EntryProbe').resolve()))
import convert_fixture as c
c.NAME=b'@rpath/PLColdProbe.framework/PLColdProbe\0'
f,dest=map(pathlib.Path,sys.argv[1:]); name='PLColdProbe'
binary,metadata=c.convert_fixture((f/(name+'-executable')).read_bytes())
p=dest/(name+'.framework'); p.mkdir(); (p/name).write_bytes(binary); (p/name).chmod(0o755)
(p/'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable':name,'CFBundleIdentifier':'com.personal.launcher.proof.plcoldprobe','PLFixtureIdentity':'pl-r5-cold-v1','CFBundleName':name,'CFBundlePackageType':'FMWK','CFBundleInfoDictionaryVersion':'6.0','CFBundleVersion':'1','CFBundleShortVersionString':'1.0','CFBundleSupportedPlatforms':['iPhoneOS'],'MinimumOSVersion':'16.0'}))
shutil.copyfile('Research/ColdLaunch/R5Marker.txt',p/'R5Marker.txt')
print('R5 conversion:',json.dumps(metadata))
PY5
coldbin="$app/Frameworks/PLColdProbe.framework/PLColdProbe"
xcrun otool -hv "$coldbin"
xcrun nm -gU "$coldbin" > "$cold/symbols.txt"
for sym in pl_r5_marker pl_r5_prepare pl_r5_start; do grep -q "_${sym}$" "$cold/symbols.txt"; done
output="$PWD/build/PersonalLauncher-R5-unsigned.ipa"
rm -f "$output"
(cd "$stage" && zip -qry "$output" Payload)
(cd build && shasum -a 256 "$(basename "$output")" > "$(basename "$output").sha256")
echo 'R5 BUILD COMPLETE: device execution and Sideloadly signing NOT TESTED'
