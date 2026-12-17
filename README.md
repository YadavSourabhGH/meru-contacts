# Meru Contacts

[![Android APK](https://github.com/YadavSourabhGH/meru-contacts/actions/workflows/android.yml/badge.svg)](https://github.com/YadavSourabhGH/meru-contacts/actions/workflows/android.yml)

An offline-first Flutter contacts manager. Browse a paginated directory, search saved contacts by name or email, and create, edit, or delete contacts without waiting for a connection. Every screen reads persisted SQLite state.

## Run

Developed with **Flutter 3.47.4 stable**, **Dart 3.13.3**, Java 17. The Flutter version is also recorded in `.flutter-version` and pinned in CI. Android is the configured platform; use a compatible Android SDK and emulator/device for local execution.

```sh
flutter --version
flutter pub get --enforce-lockfile
flutter run
```

Generated Drift code is committed. After changing table declarations:

```sh
dart run build_runner build
```

## Get the APK from GitHub Actions

Open [Android APK runs](https://github.com/YadavSourabhGH/meru-contacts/actions/workflows/android.yml), select a successful run, and download **meru-contacts-debug** from its Artifacts section. Extract the ZIP to obtain `app-debug.apk`. Artifacts are retained for 30 days; GitHub may require sign-in to download them.

The workflow runs on pushes to `main`, pull requests, and manual **Run workflow** requests. It installs the pinned SDK, resolves the lockfile, checks generated code and formatting, runs analysis/tests, and builds the APK. A failed check prevents APK creation. Coverage is uploaded separately. No signing secrets are needed for this debug build.

To build locally:

```sh
flutter build apk --debug
```

Output: `build/app/outputs/flutter-apk/app-debug.apk`. This is a debug-signed installable build, not a store release.

## Architecture

```mermaid
flowchart TD
  UI[Presentation: screens and Riverpod controllers] --> DOMAIN[Domain: entities, use cases, repository contracts]
  DOMAIN --> REPO[Data: LocalContactsRepository]
  REPO --> DB[(Drift / SQLite: contacts, outbox, feed)]
  REPO --> REMOTE[DummyJSON adapter / Dio]
  ENGINE[SyncEngine: reconnect, foreground, backoff] --> GATEWAY[SyncGateway contract]
  GATEWAY --> REPO
  DB -->|Reactive persisted contact state| UI
```

- **Presentation:** Riverpod providers inject dependencies and combine database streams with independent page-load/connectivity states. Widgets do not call the database or HTTP client. `go_router` owns screen routes; local UUIDs identify contacts in routes.
- **Domain:** immutable Equatable entities, repository/sync contracts, validation, a duplicate-submission guard, and a testable sync coordinator. The sync engine receives a network interface, clock, and randomness function.
- **Data:** a repository coordinates DTO mapping, atomic writes, page imports, and outbox state. Dio implements the remote adapter with timeouts and typed failures.

**Why Riverpod:** provider overrides make the database, repository, and connectivity replaceable in tests; stream composition keeps contact state separate from transient network loading. **Why Drift:** reactive SQLite queries update the UI after committed writes, and transactions keep a contact mutation and its outbox operation consistent. These are small interfaces with one implementation rather than a general synchronization framework.

The file structure follows `lib/features/contacts/{presentation,domain,data}/`, `lib/features/sync/domain/`, and `lib/core/`.

## Local data and synchronization

Contacts, pagination metadata, and outbox operations are stored in a real SQLite database in the application support directory. Contact IDs are stable local UUIDs. Imported users additionally have a unique real remote ID. Outbox operations store immutable payload snapshots, revision, dispatch history, attempt count, due time, and status.

A successful Save means the **local transaction** committed. It does not wait for HTTP. The UI then shows Pending; a claimed operation shows Syncing. One coordinator serializes requests. It is triggered at startup, reconnection, foreground resume, and when new local work appears. It schedules retries while the application is active; it does not claim guaranteed execution while the OS has terminated the app.

The coordinator retries transient transport failures, HTTP 408/429, and server errors with exponential delays of 1, 2, 4, 8… seconds plus up to 20% jitter (capped base of 60 seconds). A numeric `Retry-After` overrides that delay. Five failed attempts surface a Failed state; other non-retryable responses fail immediately. The status area includes deleted contacts' failed operations and offers Retry. Correcting a failed contact also replaces its unsent payload. Connectivity type is a hint; request failures are always handled.

The SQLite DateTime representation rounds retry due times to whole seconds. The attempt limit and persisted due time prevent request loops. Manual Retry resets the attempt budget. Abandoned in-flight items become pending on restart. A request can be replayed after an ambiguous transport failure; a real backend would require idempotency support for exactly-once effects.

### Ordering and conflicts

| Local sequence | Behavior |
| --- | --- |
| Create → edit before dispatch | One create operation with the latest fields. |
| Create → delete before any dispatch | Both the local record and unsent create are removed atomically. |
| Edit → edit before dispatch | Unsent updates are combined into the latest snapshot. |
| Edit → delete on an imported record | The unsent update becomes a delete and the contact becomes a durable tombstone. |
| Edit/delete while a request is in flight | Keep the old immutable payload and a follow-up operation. The old acknowledgement clears only its operation, leaving the newer change pending. |
| A prior update fails after a newer delete | Drop the superseded update and process the desired delete. Initial creates remain dependencies until acknowledged/retried. |
| Refresh after a local edit/delete | Locally edited core fields and tombstones retain precedence, including after mock acknowledgement. Other contact metadata may refresh. |

For example, edit a seeded user offline and then delete them. The user disappears immediately, one delete remains queued, and a later page-one refresh cannot recreate them. This is the chosen local conflict policy: the latest local intent wins on this device. It is not a multi-device conflict resolver.

### DummyJSON behavior

The [DummyJSON users API](https://dummyjson.com/docs/users) returns simulated mutation responses and does not persist changes. Imported records use its real IDs for detail, update, and delete requests. Initial local creations POST to `/users/add`.

Returned fake create IDs are never assigned as unique remote IDs: multiple creates may return the same value. A later edit of an acknowledged local creation POSTs its current snapshot for a new simulation acknowledgement. A later delete of that local-only resource is completed locally by the adapter because there is no persisted remote resource to delete. It never targets an unrelated seeded user or treats an arbitrary 404 as success.

**Synced** means no queued local work remains and the mock delivery policy completed. Clearing application storage removes local changes; another device cannot retrieve them from DummyJSON. This limitation is shown in the app's About sync dialog.

## Pagination, search, and forms

- Fetch 20 remote contacts at a time using `limit`/`skip`. Loading more never uses the visible local row count as its offset. Requests are coalesced, repeated remote IDs are upserted, and page state commits with the page. A failed page keeps cached rows and exposes retry.
- Pull-to-refresh reimports page one and restarts remote traversal, retaining cached pages and protected local changes. Request generations discard stale page responses.
- Search is a 350 ms debounced, Unicode-aware, case-insensitive name/email substring filter over **all saved contacts**, including prior pages and local creations. The screen explicitly says “Search saved contacts.” No remote search or full-directory preload is performed. Query-keyed streams cannot replace a newer query with older results.
- Name is required and may contain Unicode. New/edited contacts require a syntactically valid email and a phone with 7–15 digits; common phone separators are accepted. Imported incomplete records remain readable. A full name is mapped to first token/rest for API payloads while its local display value is preserved.
- Detail shows available profile/contact/address/company fields and omits unrelated sample passwords, bank data, and government identifiers. Avatar failures use initials; photos are not guaranteed to be cached offline.
- Screens support the system light/dark theme. Theme preference persistence, remote search enrichment, golden tests, and device integration tests are omitted.

## Tests and coverage

Run all unit and widget tests with one command:

```sh
flutter test --coverage
```

Then run the same static checks as CI:

```sh
flutter analyze
dart format --output=none --set-exit-if-changed lib test
python3 tool/coverage.py
```

Tests use mocktail for the remote source, an injected network/clock, in-memory SQLite for transactions, and a temporary on-disk SQLite file for close/reopen recovery. HTTP-adapter tests perform no live requests. Widget tests cover inline validation, duplicate Save, storage failure, offline empty state, debounce, Unicode layouts, and 200% text/small or landscape screens.

Measured line coverage is summarized by `tool/coverage.py` from `coverage/lcov.info`, including handwritten files under `/data/` and `/domain/` and excluding generated `*.g.dart` files. CI publishes the current measurements in its job summary. The final local verification result is recorded in [VERIFICATION.md](VERIFICATION.md).

## Demo checklist

1. Launch online, browse the first page, and scroll or tap Load more.
2. Search a saved name and email; open a detail screen.
3. Disconnect, create a contact, edit it, and observe Pending.
4. Restart offline and confirm the contact remains. Delete another imported contact after confirmation.
5. Reconnect and observe pending work becoming Synced. Refresh and confirm edited/deleted information stays correct locally.
6. For failure demonstrations, use the automated tests to inject timeouts and exhausted retries rather than relying on a public endpoint to fail.

## Scope and remaining verification

Implemented: required CRUD, paginated imports, local search, durable outbox, local ordering/conflict policy, automatic foreground sync/backoff/recovery, error states, tests, documentation, and GitHub Actions APK build.

Assumptions: Android is the deliverable; offline access covers saved records; the provided mock API cannot prove server persistence or multi-device convergence. A physical-device walkthrough, OS-level background execution, and release signing are not covered by the automated widget/unit suite. Runtime/API availability still depends on the public service and the device network.

See [PRD.md](PRD.md) for acceptance criteria and [SKILLS.md](SKILLS.md) for the installed development guidance. AI assistance was used; review the code and be ready to explain its boundaries and tradeoffs during the assignment follow-up.
