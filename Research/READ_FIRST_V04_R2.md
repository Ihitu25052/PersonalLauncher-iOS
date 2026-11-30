# PersonalLauncher v0.4 R2 — executable entry and fixup layout
Date: 2026-11-30. Research snapshot, NOT an installable Launcher update.

## Changes (additions only)
- `Scripts/executable_layout.py`: read-only Mach-O layout and verified zero padding.
- `Scripts/chained_fixups_layout.py`: read-only starts-table mapping, no pointer rewriting.
- `Research/R2_layout.json` and `Research/R2_fixups.json`: all three pinned original inputs scanned, no IPA included.
- `Research/EntryProbe/`: self-authored native executable, experimental conversion, macOS entry loader and Apple test runner. No third-party guest execution. Converter is for our fixture only; it refuses active encryption, pre-existing signatures and unsupported structural layouts. Apple runner removes only its own freshly built fixture's ad-hoc signature, then normally signs the output. No DRM removal, signature bypass, JIT or private runtime hooks.
- `Tests/test_executable_layout.py`, `Tests/test_fixup_starts.py`: 10 additional local tests.
- `.github/workflows/entry-probe-r2.yml`: manual macOS ARM64 research job; no IPA artifact, no secrets, no changes to deployed Launcher workflow.

## Findings on real IPA binaries
| Guest | Observed zero header padding | Chained imports | Starts pointer format | Pagezero starts |
|---|---:|---:|---:|---|
| Translate | 11120 | 512 | 6 | none |
| TetherCam | 10520 | 911 | 6 | none |
| YouTube Plus | 664 | 7903 | 6 | none |

All three start tables retain five segment positions, with __DATA_CONST and __DATA records. Thus preserving segment order and relative offsets is a plausible controlled-fixture strategy, not proof dyld accepts the resulting image. Individual fixup chains/import ordinals, embedded library resolution and UIKit startup remain unvalidated. YouTube mod rights/security review remains open. Static header room is not permission to load or redistribute. Do not feed real IPA code to the fixture converter or publish third-party binaries.

## Local verification
From project root, `python3 -m unittest discover -s Tests -p 'test_*.py'`: 20 tests PASS (10 prior + 10 new). Swift Store and RuntimeProbe A/B/C host regression PASS (Linux x86_64). `bash -n Research/EntryProbe/run_apple.sh` PASS. Both layout scans run against originals at their pinned SHA256. Linux ld64.lld does not support iOS linking in this installation; cross-link attempt failed. No native ARM64 entry execution, Xcode build, Apple signature verification, Sideloadly or iPhone test completed. No change to prior source or state.

## Next gating action (no phone install)
Copy only new R2 files to the existing repository (do not run legacy DEPLOY.ps1). Push reviewed additions to the private repository; run Actions > **R2 executable entry probe (no IPA deploy)**. Mac host execution checks converted fixture entry for both classic and chained fixups; iOS part only attempts link, conversion and ad-hoc signature verification. Review logs, fix failures before attempting iOS runtime. This workflow does not produce a deployable IPA. GitHub-hosted runner minutes may count against account quota. Do not use any existing Apple credentials on CI. No GitHub push has been performed from this session.

## Remaining gates
1. Apple host fixture link, signed dylib load and LC_MAIN-equivalent call; both classic and chained variants.
2. Controlled iOS cold-start lifecycle (UIKit), sign and test on iPhone. Host fixture does not test UIKit or iOS runtime.
3. Guest bundle/resource identity, dependency resolution, persistent data mapping and shared-process risk review. Existing fixture A/B/C data layout stays unchanged.
4. Independent guest authorization/security and real launch validation for all three; one combined device build when justified. If incompatible, report per-guest blocker rather than mark integrated. Real guests currently BLOCKED.

User reported saving C note after initial export. New C export, device B probes, seven-day refresh, real shortcuts and guest data not independently verified. Existing v0.3.1 B is device baseline. Do not delete it.
