# Local verification (Linux host)
- Three original IPA SHA-256 values match v0.2 records; all main executables report MH_EXECUTE (2), ARM64; no active encryption flag in inspected header. No guest code executed.
- Native C framework-shaped host libraries compiled; Swift loader executed A, B and C via dlopen/dlsym with correct challenge responses. Unknown ID and missing file rejected.
- Existing Swift persistence test passed: independent records, addition, update, snapshot export and corruption detection.
- Python unittest: 4 passed.
- Swift parser, shell syntax and Info.plist parser: passed.
- Not tested: Xcode iPhoneOS build, Sideloadly signing, iPhone launch, real IPA runtime, device persistence or seven-day refresh. Host tests use Linux ELF libraries, not iOS Mach-O.
