# Verification record

## Local checks — 17 December 2026

Environment: Flutter 3.47.4 stable, Dart 3.13.3, macOS arm64.

- `flutter test --coverage --no-pub`: **46 tests passed**.
- `flutter analyze --no-pub`: passed with no issues before the final documentation update; the workflow repeats it on the published commit.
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

The [Android APK workflow](https://github.com/YadavSourabhGH/meru-contacts/actions/workflows/android.yml) runs the checks and publishes an installable debug APK as `meru-contacts-debug`. Build completion and artifact identity will be recorded after the first run finishes.

## Limits of this verification

- No physical-device walkthrough or live-service end-to-end test has been claimed. Public API availability can vary independently of the tested local behavior.
- Background synchronization while the application is terminated, release signing, iOS builds, remote search, and persistent theme settings are outside this implementation.
- DummyJSON acknowledges mutations without retaining them; local storage remains authoritative.
