# PersonalLauncher v0.4 R1 — runtime intake, 30/11/2026

This research source snapshot is NOT a deployable update; no new IPA, no GitHub push, no guest execution. All three original archives are now available and their immutable hashes match the v0.3 registry. The original source, app identity and data code remain unchanged. This package deliberately excludes the original IPA binaries, credentials, signing files and personal data. Do not execute DEPLOY.ps1 (legacy initial installer).

## Run the new offline scanner
From the project directory, with Python 3 and the three original IPA files in a separate local folder:

```
python Scripts/guest_preflight.py --input-dir "C:\path\to\IPA" --output Research/v04_full_preflight.json
python -m unittest discover -s Tests -p "test_*.py"
```

This scanner reads all archive entries, validates archive CRC and pinned identity, inventories executable headers, LC_MAIN entry ranges, linked libraries, RPATH, encryption flags, minimum OS, signature ranges, XML entitlement key names and declared permissions. It never extracts or executes IPA code. Fat binaries require slice review. Dependency matches are basename candidates only. @rpath Swift libraries may resolve from the system or an appropriate Swift runtime; flagged unresolved names are not proven missing. Signature validity, runtime behaviour, malware safety, rights, and data isolation are not established. No DRM removal or signature bypass is performed.

## Findings and next engineering gate
- Translate: one thin ARM64 MH_EXECUTE, entry point in executable segment, iOS 18.0, SwiftUI/Translation; no bundled native libraries or extension. No runtime execution.
- TetherCam: one thin ARM64 MH_EXECUTE, entry point in executable segment, iOS 16.0, camera and local network usage descriptions. Needs host permission mapping and legitimate network/privacy review. No runtime execution.
- YouTube Plus: 17 Mach-O/fat candidates (main, extension and 15 library/framework entries); 1 fat candidate needs slice analysis; 7 @rpath Swift library references in CydiaSubstrate require resolution validation (not proven missing). Main executable declares multiple signing entitlements, app groups and keychain; extension is separate. Includes injected mod libraries and Widevine component. Static identity verification is not a security or rights verdict. Do not execute, alter DRM, or distribute until the remaining audit is resolved.

Next implementation: a cold-start, standalone executable lifecycle bootstrap with signed nested code, then bundle/resources and per-guest data mapping; test only controlled known code first, then authorized guest binaries. Must not claim native app sandbox isolation; all guests in one process can access shared data. Keep guest launch disabled until compatible signing and lifecycle verified. This is separate from previous sample dylib dlopen proof. No reason to install an interim IPA for this read-only stage.

References for technical research: Apple bundle placement https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle ; nested signing https://developer.apple.com/documentation/Xcode/using-the-latest-code-signature-format ; LiveContainer architecture https://github.com/LiveContainer/livecontainer.github.io/blob/main/docs/development/architecture.md (reference only; no external runtime source imported).
