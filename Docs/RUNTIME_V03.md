# V0.3 — Sideloadly Runtime Probe

## Scope and gate
This is a signing/runtime experiment, NOT an arbitrary IPA runner. No supplied IPA is embedded or executed. The three original SHA-256 values were checked again, and all three main executables are ARM64 MH_EXECUTE (type 2), not MH_DYLIB (type 6). No disassembly, decryption, patching or credential export. Original inputs remain unchanged. YouTube Plus remains blocked pending audit and rights/compatibility review. No external runtime dependency; this probe uses standard dynamic linking only. A successful framework test is necessary for the proposed prepackaging design, not proof that arbitrary guest apps can run.

## Build and installation
1. Extract the ZIP and use a PRIVATE GitHub repository. Do not upload original IPAs or certificates. Workflow Actions > Build unsigned Runtime Probe > Run workflow > A. The build creates two small ARM64 test frameworks in the standard Frameworks folder of one app, then packages an unsigned IPA. Download the artifact. No Apple ID in CI.
2. Sideloadly: choose the IPA and the same Apple ID for all tests. Keep the final effective bundle ID unchanged across builds; expected input com.personal.launcher.proof. Do not delete the previous installation, change app identifiers, or use extra dylib injection options. If no spare slot exists, free a slot only after safely exporting data from an existing app; do not delete any app solely for this experiment without backup.
3. Launch A, tap “Chạy toàn bộ runtime probe”; expected PASS for A/B. Write distinct counters and notes in Test A/B. Export JSON outside the app. Save screenshot and final signing/install log (redact personal data).
4. Build B via the same workflow. Install over A with identical Sideloadly settings and account. Launch B, run the probes; expected PASS A/B/C. Confirm both old notes and counters unchanged. Set C data, verify A/B. Repeat same-version refresh, check again. If possible record actual refresh after a 7-day signing cycle separately.
5. STOP if signing/install fails, any probe FAILs, app crashes, or data is missing. Do not uninstall A as a workaround; save logs and crash details. Do not use production guest data in this experiment.

## What the experiment checks
- A/B load prebuilt framework code via dlopen/dlsym; call a deterministic native function with a random challenge. It is not a UI-only mock.
- Build B adds framework C without changing the app bundle identifier or fixture identifiers.
- Host-side Linux/macOS test verifies the loader and native call logic, not iOS signing.
- Device persistence tests cover only fixture JSON, not actual guest app data or Keychain.
- Once these gates pass, research the distinct problem of running a real standalone executable with UIKit lifecycle, bundle/resource identity, dependency resolution, and separate data; start with Translate, then TetherCam, then YouTube Plus. Never treat separate data directories as actual OS sandbox isolation.

Sources consulted: https://developer.apple.com/documentation/bundleresources/placing-content-in-a-bundle ; https://developer.apple.com/documentation/Xcode/using-the-latest-code-signature-format ; https://sideloadly.io/faq ; https://github.com/LiveContainer/livecontainer.github.io/blob/main/docs/development/architecture.md
