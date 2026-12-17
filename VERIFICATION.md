# Verification record

## Local checks — 17 December 2026

Environment: Flutter 3.47.4 stable, Dart 3.13.3, macOS arm64.

- `flutter test --coverage --no-pub`: **46 tests passed**.
- `flutter analyze --no-pub`: passed with no issues; the workflow repeats it on the published commit.
- `dart format --output=none --set-exit-if-changed lib test`: required locally and in CI.
- Drift code was generated with `dart run build_runner build`; generated output is committed and CI checks reproducibility.
- Tests include a real SQLite file close/reopen, recovery of an in-flight operation, mocked automatic reconnection, transaction rollback, stale pagination, conflict ordering, duplicate submission, and widget layouts at 200% text scale.

Measured coverage from `python3 tool/coverage.py`:

| Layer | Covered / executable lines | Coverage |
| --- | --- | --- |
| Data | 367 / 402 | 91.3% |
| Domain | 94 / 107 | 87.9% |
| Combined | 461 / 509 | 90.6% |

This includes handwritten data/domain files and excludes generated `*.g.dart` files, core/platform adapters, and presentation code. Test presence and line coverage do not replace physical-device checks.

## GitHub Actions APK build

The [Android APK workflow, run 50029518542, attempt 2](https://github.com/YadavSourabhGH/meru-contacts/actions/runs/50029518542/attempts/2) **completed successfully** on 17 December 2026 for source commit `9b2901541270a675f5ebc6821a32a05ff6509408`.

- Generated database verification, formatting, analysis, and all 46 tests passed on the Linux runner.
- `flutter build apk --debug --no-pub` completed successfully.
- [Download the debug APK artifact ZIP](https://github.com/YadavSourabhGH/meru-contacts/actions/runs/50029518542/artifacts/17104911774). Extract `app-debug.apk` to install it. The artifact expires on 16 January 2027.
- APK artifact ZIP SHA-256: `4f8fa685aa5a35c0447cdbd57ddacac2c06b085d4ed00ee43a589bc8d7aef2e4` (this identifies the ZIP, not the extracted APK).
- The first attempt passed all checks but failed because Maven Central returned HTTP 429 while Gradle downloaded Kotlin dependencies. Retrying the unchanged source succeeded.
- Downloaded APK signature verification with Android `apksigner`: **passed**, signed with an Android Debug certificate.
- `aapt dump badging` confirmed package `dev.meru.meru_contacts`, label `Meru Contacts`, version `0.1.0`, minimum API 24, target API 36, and ARM32/ARM64/x86_64 native libraries.
- Extracted APK SHA-256: `cb978441b37ece41f4c08d4564d5cdd5a955a3ba65a888ceaa2e19a8af2b1a9c`.

Later documentation-only commits do not change the application source in this verified build.

## Limits of this verification

- No physical-device walkthrough or live-service end-to-end test has been claimed. Public API availability can vary independently of the tested local behavior.
- Background synchronization while the application is terminated, release signing, iOS builds, remote search, and persistent theme settings are outside this implementation.
- DummyJSON acknowledges mutations without retaining them; local storage remains authoritative.
