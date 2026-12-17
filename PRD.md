# Contacts Manager — Product Requirements Document

**Status:** Implementation-ready draft · **Prepared:** 17 December 2026  
**Platform:** Flutter mobile; Android is the submission target.  
**Source:** Supplied Flutter Developer take-home assignment. Assignment requirements take precedence over implementation recommendations in this document.  
**Time box:** 10–14 focused hours, submitted within four days of receipt. The receipt date is unknown; no calendar deadline is assumed.

## 1. Problem and intended outcome

A person managing contacts needs to browse, search, and change contact information even when their connection is unavailable or unreliable. Losing changes, blocking local work on a network request, or restoring a deleted contact during refresh makes the app unreliable. Build a small, explainable application that preserves local intent and transparently queues work for synchronization.

The evaluator prioritizes architecture, offline behavior, correctness, and tests. Visual polish and optional features follow those requirements.

## 2. Goals and release measures

1. All contact screens read persisted database state. Network responses become visible only after a database transaction succeeds.
2. Cached browsing, name/email search, details, and create/edit/delete work without a connection and survive an app restart.
3. A reconnect automatically starts eligible queued work while the app is active; interrupted work resumes safely on the next launch or foreground transition.
4. All assignment edge cases pass the acceptance matrix in section 10.
5. Repository and sync tests, at least one key-screen widget test, and static analysis pass using documented commands.

These are submission gates, measured with automated tests and a device walkthrough. As an additional engineering target, aim for at least 80% line coverage of handwritten data/domain code; report the actual result and exclusions. This percentage is a proposed target, not an assignment mandate or an achieved result. Longer-term indicators such as retention and support volume are outside this screening exercise; no analytics SDK is required.

## 3. Scope and priorities

### P0 — Required

- Paginated contacts, pull-to-refresh, loading/empty/error states, and retry.
- Debounced name/email search, including local search offline.
- Detail, validated create/edit, confirmed optimistic delete.
- Durable local database, transactional mutation queue, row sync status, automatic sync, exponential backoff, visible failure recovery.
- Presentation/domain/data separation, repository interface, dependency injection, immutable models, typed failures, declarative routing.
- Mandatory tests, clear README, meaningful Git history, and a debug APK or 60–90 second demo recording/GIF.

### P1 — Only after P0 passes

| Enhancement | Acceptance criterion |
| --- | --- |
| Persistent light/dark preference | Choice survives restart; both themes remain readable. |
| Lightweight CI | A clean checkout runs `flutter analyze` and `flutter test --coverage`. |
| Additional widget/golden tests | Cover a meaningful behavior or stable visual state without brittle platform assumptions. |
| Name/city sorting | Order is deterministic and does not corrupt remote pagination. |
| Small UI refinements | Illustrations or transitions do not delay input or obscure sync state. |

### P2 — Future considerations and non-goals

| Excluded capability | Reason / future acceptance boundary |
| --- | --- |
| Authentication, real CRM backend, multi-device synchronization | The assignment uses a public simulated API. A future persistent backend would need identity, authorization, idempotency, and versioned conflict handling. |
| Import/export, device address-book access, groups, favorites | Outside the specified contact workflows. Add only through a separate scope decision. |
| Guaranteed synchronization while terminated | Foreground/restart recovery meets the proposed scope. OS background scheduling would require separate platform work. |
| Full server-side search parity and complete offline dataset | Offline access covers records already stored plus local creations. A future complete index must preserve bounded initial loading. |
| Custom cursor service or extensive design system | DummyJSON uses limit/skip; neither is needed for the core evaluation. |

## 4. User stories

**Contact manager:**

- As a contact manager, I want contacts to appear a page at a time so I can browse without downloading the entire directory.
- As a contact manager, I want to find stored contacts by name or email so I can locate someone with or without a connection.
- As a contact manager, I want to open contact details and change validated information so my local directory stays useful.
- As a contact manager, I want to confirm deletion so I do not remove a contact accidentally.

**Contact manager with an unreliable connection:**

- As an offline user, I want saves to complete locally so I can continue working without waiting for the network.
- As an offline user, I want pending and failed changes identified so I know what still needs attention.
- As a returning user, I want queued changes restored after a restart so local work is not lost.
- As a first-time offline user, I want a clear empty state and a working Add action so the application remains usable.

## 5. Screens and functional acceptance criteria

### FR-01 — Contacts list and pagination

- Fetch `GET /users?limit=20&skip=0` initially. Page size 20 is a proposed default. Fetch subsequent pages only as the user approaches the end.
- Each row includes an avatar or initials fallback, full name, email, phone, and a text/icon sync indicator. Missing names display “Unnamed contact”; absent email/phone display a short unavailable label.
- Read rows from a database stream; do not bind API responses directly to widgets.
- Allow one request per list page at a time. Advance the persisted offset only after the response and metadata commit successfully. Derive the next offset from remote items consumed, never the visible row count after local deletions or filtering.
- Upsert repeated remote records by stable remote identity. Determine completion using returned pagination metadata or an empty page; do not request `limit=0` or preload every page.
- Given cached data, a page failure preserves visible rows and shows a retry footer. Retry requests the failed offset exactly once per action.
- Given no cached data, distinguish initial loading, a genuine empty result, offline empty cache, and a load error with Retry. Network loading ends on a bounded timeout.
- Pull-to-refresh fetches page one and resets the next-page traversal after successful persistence. Previously cached records remain available; refresh cannot delete local records, overwrite protected local fields, or clear tombstones.
- Use a request generation token so an older load-more response cannot change pagination state after refresh starts. A stale response is discarded before committing its page metadata.

### FR-02 — Search

- Normalize surrounding whitespace and debounce input by 350 ms. Empty input returns to the normal list and its pagination state.
- The mandatory search scope is the local directory: case-insensitive substring matching across full name and email, online and offline. Display “Searching saved contacts” to make the scope clear. Search all stored contacts, including pages fetched earlier and local creations, rather than only visible rows.
- Do not fetch the entire directory to search. A local database query runs after the debounce; search does not advance the main list's remote offset.
- A monotonically increasing query token prevents older asynchronous results from replacing the active query. Cancel obsolete subscriptions/tasks where possible; invalidate the token immediately on input changes, before the debounce expires.
- A current-query database stream may update as a valid background page fetch commits. An old page/search completion must never switch the active query or replace current results with an older query's results.
- Given rapid typing, only the final settled input triggers its query. Given no local matches, show “No saved contacts match” and a clear-search action. Offline mode explains that additional contacts require a connection.
- **Optional enrichment:** The provided `/users/search?q=…` endpoint may be added only after P0 is complete. Keep results paginated, persist them before display, and reject stale responses before committing query membership. Do not promise remote email-substring matching without verifying that contract. Local search already fulfills the specified name/email filtering requirement; this scope is an explicit implementation assumption.

### FR-03 — Contact details

- Routes use stable local contact IDs. Show cached detail immediately and render all available contact-relevant information: avatar, name, email, phone, and available username, age, address, company, and website metadata. Group optional fields and tolerate missing/nested data.
- For a remote-backed record, a detail fetch may enrich the database; local edits and deletes retain precedence. Opening a newly created local record never requires a server ID.
- Do not display unrelated credential/payment/government-identifier fields from the sample user payload as contact information.
- Given a missing/deleted contact ID, show a recoverable not-found state with a return-to-list action.

### FR-04 — Create and edit

- The form edits full name, email, and phone. Preserve other fetched detail fields when saving. For API payloads, map a single-token name to `firstName` with an empty `lastName`; for multiple tokens use the first token and remaining text without losing the local display name.
- Full name is required after trimming and supports Unicode. Email and phone are required for new/edited submissions; imported incomplete contacts remain viewable until edited. A simple email check requires a nonempty local part, `@`, a domain with a dot, and no whitespace.
- Phone accepts an optional leading `+` and common separators, with 7–15 digits after normalization; letters, misplaced plus signs, and too few/many digits fail. This is pragmatic validation, not proof that a number exists.
- Show inline errors and preserve entered values. Do not impose ASCII-only name validation or email uniqueness absent a requirement.
- A valid Save writes the contact and queue item in one transaction, then navigates after the local commit. Network completion is not a prerequisite.
- Disable Save synchronously while committing and guard the use case against duplicate submissions. If the database write fails, preserve the form and show a retryable message; no orphan queue item may remain.

### FR-05 — Delete

- Show a confirmation dialog naming the contact; Cancel makes no change.
- On confirmation, transactionally mark the record deleted and enqueue/coalesce its operation. The database stream removes it immediately without waiting for HTTP.
- Keep a durable tombstone for remote-backed records so subsequent list, detail, or search imports cannot resurrect them.
- A failed deletion remains hidden. A list-level status area exposes the failed deletion count and Retry action because a deleted row cannot display its own badge.

### FR-06 — Connectivity and status

- Show a compact offline banner and pending/failed counts, with per-visible-row labels “Synced”, “Pending”, “Syncing”, or “Failed”. Labels accompany color.
- “Synced” means no pending local operation and, where applicable, successful mock acknowledgement; it does not mean server persistence.
- A connectivity event is a scheduling hint. Requests still handle timeouts, transport errors, and HTTP failures; Wi-Fi availability does not guarantee internet access. This matches the [connectivity_plus guidance](https://pub.dev/packages/connectivity_plus).
- A storage error is distinct from a network error. Do not report “Saved” until the local transaction commits.

## 6. Proposed engineering baseline

These choices narrow implementation decisions; equivalent assignment-approved choices remain acceptable if justified.

| Concern | Choice and rationale |
| --- | --- |
| SDK | Flutter stable and Dart null-safety. Record the actual `flutter --version` at project creation and pin that toolchain for CI; no unverified version is specified here. |
| State and DI | `flutter_riverpod`, with provider-scoped repository/client/database dependencies and immutable controller state. This combines asynchronous UI composition with dependency overrides for tests. See [Riverpod](https://pub.dev/packages/flutter_riverpod). |
| Database | Drift/SQLite for reactive queries and transactional contact/queue writes. See [Drift](https://drift.simonbinder.eu/). |
| Networking | Dio with a proposed 10-second connect/send/receive timeout, cancellation, and a typed failure mapper. See [Dio](https://pub.dev/packages/dio). |
| Connectivity | `connectivity_plus` behind an injectable interface; recheck on foreground and recover from actual request outcomes. |
| Models | Immutable Dart entities; DTOs with `json_serializable`; explicit DTO/domain/DB mapping. Keep generated code out of widgets and pure-domain code. |
| Routing | `go_router`: `/contacts`, `/contacts/new`, `/contacts/:localId`, `/contacts/:localId/edit`. Register the static `new` route unambiguously. See [go_router](https://pub.dev/packages/go_router). |
| Tests | `flutter_test`, `mocktail` or equivalent mocks, in-memory SQLite, fake connectivity, and an injected clock/delay scheduler. |

Resolve compatible package versions during setup and commit the application lockfile. Do not add both networking or state libraries merely because installed skills mention alternatives.

```mermaid
flowchart TD
  UI[Presentation: screens and Riverpod controllers] --> UC[Domain: entities, use cases, repository interface]
  UC --> REPO[Data: repository implementation]
  REPO --> DB[(Drift: contacts, outbox, page metadata)]
  REPO --> API[Remote adapter: Dio and DummyJSON]
  SYNC[Sync coordinator: connectivity, resume, retry timer] --> REPO
  DB -->|Observed persisted contact state| UI
  API -->|Validated responses through repository| DB
```

Suggested layout: `lib/core/` for errors/connectivity/clock, `lib/features/contacts/{presentation,domain,data}/`, and `lib/features/sync/` for the coordinator. Domain exposes repository contracts and focused use cases; widgets contain no HTTP or database calls. The assignment requires a domain layer even where generic architecture guidance treats it as optional.

## 7. Persistence and identity

| Record | Minimum fields / invariant |
| --- | --- |
| Contact | `localId` UUID primary key, nullable unique `remoteId` for seeded users, origin (`remote`/`local`), display fields, optional detail metadata, `localRevision`, `isDeleted`, `syncStatus`, `locallyModifiedFields`, timestamps. |
| Outbox operation | `operationId`, `localId`, operation type, immutable payload snapshot, payload revision, state (`pending`/`inFlight`/`failed`), attempts, `nextAttemptAt`, safe last-error summary, creation order. |
| Pagination metadata | Feed key, next remote offset, last-known total, last successful fetch. Persist with the imported page in the same transaction. |

- Remote imports map a remote ID to one stable local UUID. Newly created contacts keep their UUID permanently.
- Simulated create response IDs are diagnostic metadata only; never use them as unique remote identities. Repeated fake IDs must not merge unrelated local contacts.
- Keep locally modified fields protected after successful acknowledgement. An unmodified imported field may refresh; an acknowledged local edit must not revert when DummyJSON returns its original value.
- Pending work, failed work, retained local overrides, and tombstones survive restart. Only explicit future reset functionality could clear them; no reset feature is required here.

## 8. Sync behavior and conflict policy

### 8.1 Queue lifecycle

1. A user mutation and its outbox update commit atomically. UI reads the resulting database state.
2. A single coordinator drains eligible operations on launch, an online transition, foreground resume, or manual Retry. It also schedules the next due retry while active. Deduplicate repeated connectivity events.
3. Atomically claim one eligible item as `inFlight`, capture its revision, and send its snapshot outside the database transaction. Process one operation at a time for simplicity; later operations for a failed contact cannot overtake it, but independent contacts can continue.
4. On acknowledgement, remove only the acknowledged operation. Mark the row synced only if its current revision has no later queued work. An older acknowledgement cannot clear a newer edit/delete or overwrite newer contact fields.
5. On a transient failure, retain the operation and persist `nextAttemptAt`. Use `min(2^(attempt-1), 60)` seconds plus 0–20% jitter; inject time/randomness for deterministic tests. Respect a valid `Retry-After` for rate limiting.
6. After five failed network attempts, mark the operation failed and show recovery. A connectivity interruption pauses scheduling without dropping work. Invalid payload/other non-retryable 4xx failures surface immediately; timeout, connection, 408, 429, and 5xx errors are retryable. A remote-record 404 surfaces as a conflict rather than silently recreating it.
7. Manual Retry resets that item's attempt budget. Correcting a failed edit replaces its unsent payload and makes it eligible again. On restart, return abandoned `inFlight` operations to pending.

Transport ambiguity can cause a request to be replayed after a crash. Claim local transactional durability, not exactly-once remote delivery; a real backend would require idempotency support.

### 8.2 Ordering decisions

| Sequence | Required outcome |
| --- | --- |
| Offline create → edit, neither sent | One UUID, one pending create containing the latest fields. |
| Offline create → delete, create never dispatched | Remove the unsent create and local record together; no network request is necessary. |
| Offline edit → edit | Coalesce unsent updates to the latest snapshot without losing modified-field protection. |
| Offline edit → delete on a seeded user | Replace an unsent edit with delete; preserve the tombstone. This is the primary README conflict example. |
| Edit/delete while an earlier operation is in flight | Preserve the immutable in-flight snapshot and add a follow-up operation. Its acknowledgement cannot clear the newer revision. |
| Refresh while a mutation is pending, failed, or acknowledged | Refresh only unprotected fields; local edits and tombstones win on this device. |
| Connection drops mid-sync | Retain the operation and revision; retry when eligible. Never clear a queue item merely because a request started. |

### 8.3 DummyJSON contract and explicit adapter limitation

Use `GET /users`, `GET /users/:id`, `POST /users/add`, `PUT /users/:id`, and `DELETE /users/:id` for seeded records and initial creations as applicable. DummyJSON simulates mutations without retaining them, as documented in its [users API reference](https://dummyjson.com/docs/users).

For a locally created contact whose initial POST has already been acknowledged, there is no persistent remote resource to update or delete. Proposed adapter policy: send a subsequent edited snapshot through `POST /users/add` for a fresh simulation acknowledgement, retain the local UUID, and record a subsequent delete as a local-only completed operation/tombstone. Never PATCH a synthetic ID, target an unrelated seeded user, or mislabel an arbitrary 404 as success. Keep this behavior inside the DummyJSON adapter and explain it in the README/demo. A timeout on any POST still follows normal retry rules.

This is a single-device demonstration of durable local changes and retryable delivery. Multi-device reconciliation and server-side conflict resolution cannot be demonstrated with this backend.

## 9. UX, resilience, and accessibility

- Use conventional Material components and a short list → detail → form flow. Keep Add available in offline/empty states.
- Long Unicode names wrap or truncate safely in rows; details expose the full value. Use flexible layouts, safe areas, and scrollable forms.
- Verify a 320 logical-pixel-wide layout, landscape rotation, keyboard-open forms, and 200% text scaling without overflow or hidden Save actions. These are proposed verification settings.
- Provide accessible names for icon actions, meaningful focus order, readable contrast, and touch targets of at least 48 logical pixels. Do not rely on status color alone.
- Avatar fetch failure falls back immediately to initials/icon; stored contact data remains available offline. Persistent image caching is optional.
- Present short actionable error messages. Keep raw exceptions and full contact payloads out of UI/logs. No account setup, permissions prompt, or onboarding is required for core flows.

## 10. Test and verification requirements

### Mandatory automated coverage

- Repository: local streams remain the read path; offline CRUD; page upsert/deduplication; transactional rollback; refresh protection of acknowledged/pending edits and tombstones; remote failure preserves cache.
- Sync: enqueue/coalescing; edit → delete ordering; create → edit/delete; in-flight revision races; successful dequeue; exponential backoff and exhausted retries; restart recovery; repeated reconnect events; independent-contact progress after failure; duplicate simulated create IDs.
- Search/controller: 350 ms debounce, name/email matching, empty query, newest-query wins, and late page completion while search is active.
- Widget: at least one key screen. Prefer form validation and double-tap protection plus a compact list-state test if time allows.
- Use mocked remote/connectivity sources for repository/sync unit tests and a real in-memory database for important transaction behavior. Avoid live network dependencies and real-time sleeps in tests.

Required single test command: `flutter test --coverage`. This runs unit and widget tests under `test/`; device-only integration tests, if added, have a separate documented command. Also run `flutter analyze` and formatting checks. Report measured data/domain coverage with generated files and unrelated presentation code excluded; do not present a target as measured coverage.

### Acceptance matrix

| ID | Given / action | Passing result | Evidence |
| --- | --- | --- | --- |
| AC-01 | First launch, no internet, empty DB | Offline empty state ends loading; Add works; local contact survives restart. | Repository + widget/manual |
| AC-02 | Cached first page, scroll, connection drops | Cached rows stay; footer stops loading; retry uses unchanged offset; no duplicate rows. | Repository + manual |
| AC-03 | Queue draining, connection drops | Unacknowledged work persists; bounded retry follows policy; no false synced state. | Sync tests |
| AC-04 | Rapid queries, older async work completes late | Only current query results appear; main pagination remains intact. | Fake-time controller test |
| AC-05 | Create offline, then edit or delete | Latest create payload is sent once, or unsent create is canceled; stable identity. | Sync tests |
| AC-06 | Save double-tapped | One local change and one effective queued mutation. | Widget + use-case test |
| AC-07 | Very long/Unicode name, missing fields/avatar | No crash/overflow; useful fallbacks; full detail remains accessible. | Widget/manual |
| AC-08 | Small display, rotation, 200% text | All primary actions reachable; form/list have no overflow. | Widget/manual |
| AC-09 | Edit → delete offline, then refresh/reconnect/restart | Contact stays hidden; delete status/retry remains accessible; no resurrection. | Repository + sync tests |
| AC-10 | Five transient failures or non-retryable response | Failure is visible; local data survives; Retry safely restarts eligible work. | Sync + widget/manual |
| AC-11 | Refresh after acknowledged edits/creates/deletes | Local intent survives unchanged server data and duplicate simulated IDs. | Repository tests |
| AC-12 | Two pages fetched, email search offline | Matching cached records from either page and local creations are returned. | Repository/controller tests |

## 11. Delivery plan

| Phase | Effort | Exit condition |
| --- | --- | --- |
| 1. Scaffold and contracts | 1.0 h | SDK recorded; routing, DI, entities, repository interface established. |
| 2. Database and repository | 2.0 h | Reactive local reads, page imports, atomic CRUD/outbox, identity tests. |
| 3. Sync coordinator | 2.5 h | Ordering, simulated API behavior, backoff/recovery tests pass. |
| 4. Screens and interactions | 3.0 h | List/search/detail/forms/delete and all required states work. |
| 5. Verification and fixes | 2.5 h | Mandatory tests, analysis, and acceptance walkthrough pass. |
| 6. README and artifact | 1.0 h | Documented setup, measured coverage, demo/APK, submission checklist. |
| Buffer | 0–2.0 h | Fix discovered gaps; P1 only if all P0 gates pass. |

Total: 12–14 hours. Suggested calendar allocation: day 1 phases 1–2, day 2 phase 3, day 3 phase 4, day 4 verification/delivery. Write the relevant tests during each phase; the verification phase consolidates evidence. Create meaningful commits at logical milestones rather than one final commit.

## 12. Submission definition of done

- [ ] Public GitHub/GitLab repository contains full source, application lockfile, and readable commit history.
- [ ] README includes exact Flutter version; setup/run commands; architecture/diagram; state/DB reasoning; queue/backoff rules; ordering example; DummyJSON limitations; assumptions; completed/skipped work; known issues.
- [ ] `flutter test --coverage` and `flutter analyze` pass from a clean checkout; README reports actual data/domain coverage and how it was measured.
- [ ] Every assignment edge case is demonstrated or tested; acceptance evidence is recorded honestly.
- [ ] Debug APK builds and runs (`flutter build apk --debug`), or a 60–90 second recording/GIF demonstrates list, search, create/edit/delete, and offline → online sync. Both artifacts are welcome but only one is required.
- [ ] Submission response contains the public repository URL and build/recording link or attachment.
- [ ] Developer can explain the architecture, queue ordering, mock-server limitations, and tests during the follow-up call.

## 13. Assumptions and unresolved decisions

| Item | Owner | Status / effect |
| --- | --- | --- |
| Exact receipt date / submission deadline | Candidate | Unknown; confirm from the original assignment receipt before scheduling submission. Does not block implementation. |
| SDK and compatible package versions | Engineering | Record during setup; choose stable versions that resolve together. Must be settled before code/CI validation. |
| Search scope | Engineering | Proposed decision: debounce local name/email search in both connectivity states; remote enrichment is optional. Document this explicitly. |
| Newly created records after simulated acknowledgement | Engineering | Proposed adapter behavior defined in section 8.3; explain and test it. |
| Full contact information | Engineering | Includes available contact/profile/address/company metadata; excludes unrelated sensitive sample fields. |
| Target platforms | Candidate | Android artifact is the baseline; iOS portability is desirable but an iOS build is not a required deliverable. |

No additional product input is needed to start P0 under these assumptions. This document defines intended behavior; it does not claim an application, tests, coverage report, or build has already been produced.
