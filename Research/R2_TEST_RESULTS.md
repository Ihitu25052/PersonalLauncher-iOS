# R2 — evidence 2026-11-30
| Gate | Result | Evidence |
|---|---|---|
| Pinned SHA256 + layout | PASS | Three original archives; R2_layout.json |
| Chained fixup starts | PASS | Three original archives; R2_fixups.json; starts only |
| Unit regressions | PASS | 20 Python tests, Linux x86_64 |
| Data store host regression | PASS | Swift host, Linux x86_64 |
| Sample runtime host regression | PASS | Swift host, Linux x86_64; A/B/C and rejected paths |
| Shell syntax | PASS | bash -n Research/EntryProbe/run_apple.sh |
| Linux iOS cross-link | FAIL | ld64.lld reports no support for linking iOS |
| Apple ARM64 fixture compile / transform / normal signature / host entry call | NOT TESTED | Apple workflow prepared, not run |
| UIKit cold-start / actual IPA runtime | BLOCKED | No validated native loader or lifecycle |
| Real guest privacy / rights / sandbox | NOT TESTED | No execution or isolation claim |
| GitHub push / device update | NOT TESTED | No deployment performed |
| Existing R1 files unchanged | PASS | Byte comparison against R1 archive |
