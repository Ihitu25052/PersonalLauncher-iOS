# v0.4 R1 — test evidence

| Check | Result | Environment / evidence |
|---|---|---|
| Three archive SHA-256 and pinned identity | PASS | Python local, exact original v0.3 registry matches |
| Three ZIP CRC checks | PASS | Python local; no corrupted entry |
| Main executable header / LC_MAIN in executable segment | PASS | Three thin ARM64 Mach-O headers |
| Complete security / rights / runtime dependency audit | NOT TESTED | Only static inventory; fat slice and dylib resolution need further review |
| Python regression tests | PASS | 10 tests, local Linux |
| Swift fixture persistence regression | PASS | Swift host, local Linux |
| Host sample framework runtime regression | PASS | A/B/C and fail-closed cases, local Linux |
| Original v0.3 source files unchanged | PASS | Byte-level SHA-256 comparison, local Linux |
| Xcode build / iOS signing / real IPA lifecycle | BLOCKED | No Xcode/iPhone in this runtime; no real guest engine implemented |
| GitHub push / device update | NOT TESTED | No deployment performed |

Prior device: v0.3 A/B data preserved across Sideloadly update. User reports saving C note after initial export; updated C export and B probe screenshot not received. No guest data validation yet. No change to Bundle ID, URL scheme, storage paths, registry IDs, app build workflow, or existing launcher code.
