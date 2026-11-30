# Deployment addendum verification (Linux)

- PASS: comparison with V0.3 ZIP; no app/runtime/identity changes.
- PASS: four Python unit tests, Swift storage tests, native Linux runtime probes A/B/C, missing/unknown probe rejection.
- PASS: workflow YAML parsed and dispatch inputs validated; shell syntax, staged Git whitespace check.
- NOT TESTED: Windows PowerShell execution, GitHub authentication/push/dispatch, actual macOS runner and Xcode build, Sideloadly, iPhone and 7-day persistence.
- Initial install only: existing different local repository or remote without matching local folder stops; never force push.
- Builds only contain test frameworks, not the three guest IPAs.
