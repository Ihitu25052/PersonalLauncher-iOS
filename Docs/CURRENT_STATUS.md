# Status — initial POC
- DONE: original SwiftUI scaffold, fixture A/B manifests, atomic JSON persistence, JSON export, URL scheme; workflow and scripts; docs.
- VERIFIED OFFLINE: Swift Foundation test PASS (independent records, backup, malformed IDs, corrupt data detection); Python unittest 2 PASS (synthetic metadata and traversal); Swift frontend syntax parse PASS; plist and pbxproj lint PASS; Bash syntax PASS.
- NOT VERIFIED: Xcode/iOS SDK compilation, Actions execution, Sideloadly signing and actual in-place update, shortcut execution, actual 7-day refresh.
- NOT IMPLEMENTED: executable IPA guest runtime, nested-code signing, guest isolation, full audit, backup restore, widgets. No external program code incorporated. No IPA inputs received. No repo created or pushed.
- NEXT: intake actual authorized IPAs and select native-module versus prepackaged guest runtime strategy. Independently test A/B on device before using actual data.

# 0.2 — 3 IPA intake
- Received and inspected 3 original IPA archives, SHA256, CRC, Mach-O, embedded XML entitlements (see Intake/ and Docs/INTAKE.md).
- Reserved stable guest IDs, embedded blocked-only intake catalog in POC. Fixture identity and launcher Bundle ID unchanged.
- No guest binary embedded. No guest runtime or iOS build yet. No repository pushed. Source-based route preferred for the two simpler apps; YouTube requires separate review and an actual compatible execution strategy.
- Verified offline: 4 Python tests PASS, Swift storage test PASS, Swift frontend parse PASS, plist/pbxproj lint PASS, Bash syntax PASS; all three archives passed ZIP CRC. Xcode unavailable here; no device run.

## V0.3 superseding status
Runtime probe implemented: source C frameworks, fixed runtime loader, A/B package workflow. Real guest runtime not implemented. See Docs/RUNTIME_V03.md for current instructions. The older source-first direction is superseded.
