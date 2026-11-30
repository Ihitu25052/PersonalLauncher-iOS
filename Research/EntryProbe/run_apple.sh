#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || { echo 'Requires macOS ARM64 + Xcode; not a device test'; exit 2; }
root=$(mktemp -d); trap 'rm -rf "$root"' EXIT
for target in macosx iphoneos; do
 for mode in classic chained; do
  dir="$root/$target-$mode"; mkdir "$dir"
  if [[ "$mode" == classic ]]; then flag=-Wl,-no_fixup_chains; else flag=-Wl,-fixup_chains; fi
  xcrun --sdk "$target" clang -arch arm64 -O1 "$flag" -Wl,-export_dynamic -Wl,-headerpad,0x1000 Research/EntryProbe/fixture.c -o "$dir/PLEntryProbe-executable"
  if codesign -dv "$dir/PLEntryProbe-executable" >/dev/null 2>&1; then codesign --remove-signature "$dir/PLEntryProbe-executable"; fi
  python3 Research/EntryProbe/convert_fixture.py --build-dir "$dir"
  fw="$dir/PLEntryProbe.framework"
  python3 - "$fw/Info.plist" <<'PY'
import plistlib,sys
with open(sys.argv[1],'wb') as f: plistlib.dump({'CFBundleIdentifier':'com.personal.launcher.proof.entryprobe','CFBundleExecutable':'PLEntryProbe','CFBundleName':'PLEntryProbe','CFBundlePackageType':'FMWK','CFBundleVersion':'1','CFBundleShortVersionString':'1.0'},f)
PY
  if [[ "$target" == macosx ]]; then
    codesign --force --sign - "$fw/PLEntryProbe"
    codesign --verify --strict "$fw/PLEntryProbe"
    xcrun --sdk macosx clang Research/EntryProbe/host_loader.c -o "$dir/loader"
    offset=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["entry_offset"])' "$dir/entry-probe.json")
    "$dir/loader" "$fw/PLEntryProbe" "$offset"
  else
    codesign --force --sign - "$fw"
    codesign --verify --strict "$fw"
    echo 'iOS framework converted and ad-hoc signature verified on build host only; not installable by itself; not loaded on iPhone.'
  fi
 done
done
