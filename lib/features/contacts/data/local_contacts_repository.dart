import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/failure.dart';
import '../../../core/network_monitor.dart';
import '../../sync/domain/sync_gateway.dart';
import '../domain/contact.dart';
import '../domain/contacts_repository.dart';
import 'contact_dto.dart';
import 'database.dart';
import 'remote_source.dart';

class LocalContactsRepository implements ContactsRepository, SyncGateway {
  LocalContactsRepository({
    required this.db,
    required this.remote,
    required this.network,
    DateTime Function()? now,
    String Function()? newId,
  }) : now = now ?? DateTime.now,
       newId = newId ?? const Uuid().v4;

  final AppDatabase db;
  final RemoteSource remote;
  final NetworkMonitor network;
  final DateTime Function() now;
  final String Function() newId;
  int _generation = 0;
  Future<void>? _loadingPage;

  Contact _contact(ContactRow row) => Contact(
    id: row.id,
    remoteId: row.remoteId,
    name: row.name,
    email: row.email,
    phone: row.phone,
    avatar: row.avatar,
    details: Map<String, String>.from(jsonDecode(row.details) as Map),
    isLocal: row.isLocal,
    deleted: row.deleted,
    revision: row.revision,
    protected: row.protected,
    status: SyncStatus.values.byName(row.syncStatus),
  );

  ContactsCompanion _row(Contact contact) => ContactsCompanion.insert(
    id: contact.id,
    remoteId: Value(contact.remoteId),
    name: contact.name,
    email: contact.email,
    phone: contact.phone,
    avatar: Value(contact.avatar),
    details: Value(jsonEncode(contact.details)),
    isLocal: Value(contact.isLocal),
    deleted: Value(contact.deleted),
    revision: Value(contact.revision),
    protected: Value(contact.protected),
    syncStatus: Value(contact.status.name),
  );

  Future<Contact?> _find(String id) async {
    final row = await (db.select(
      db.contacts,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _contact(row);
  }

  @override
  Stream<List<Contact>> watchContacts([String query = '']) {
    final normalized = query.trim().toLowerCase();
    return (db.select(
      db.contacts,
    )..where((t) => t.deleted.equals(false))).watch().map((rows) {
      // Dart case folding supports Unicode beyond SQLite's default ASCII
      // lower(). Filtering still uses only the persisted local directory.
      final contacts = rows
          .map(_contact)
          .where(
            (contact) =>
                normalized.isEmpty ||
                contact.name.toLowerCase().contains(normalized) ||
                contact.email.toLowerCase().contains(normalized),
          )
          .toList();
      contacts.sort(
        (a, b) =>
            a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()),
      );
      return List.unmodifiable(contacts);
    });
  }

  @override
  Stream<Contact?> watchContact(String id) =>
      (db.select(db.contacts)
            ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
          .watchSingleOrNull()
          .map((row) => row == null ? null : _contact(row));

  @override
  Stream<SyncSummary> watchSyncSummary() => db
      .select(db.outbox)
      .watch()
      .map(
        (rows) => SyncSummary(
          pending: rows.where((row) => row.state != 'failed').length,
          failed: rows.where((row) => row.state == 'failed').length,
        ),
      );

  @override
  Future<FeedState> getFeedState() async {
    final row = await (db.select(
      db.feeds,
    )..where((t) => t.id.equals('contacts'))).getSingleOrNull();
    return row == null
        ? const FeedState()
        : FeedState(
            nextOffset: row.nextOffset,
            total: row.total,
            initialized: true,
          );
  }

  @override
  Future<void> loadNextPage() => _loadingPage ??= _loadNext();

  Future<void> _loadNext() async {
    try {
      final generation = _generation;
      final feed = await getFeedState();
      if (feed.hasMore) await _fetchPage(feed.nextOffset, generation);
    } finally {
      _loadingPage = null;
    }
  }

  @override
  Future<void> refresh() => _fetchPage(0, ++_generation);

  Future<void> _fetchPage(int offset, int generation) async {
    if (!await network.isOnline) {
      throw const AppFailure(
        'You are offline. Showing saved contacts.',
        retryable: true,
      );
    }
    final page = await remote.fetchPage(skip: offset, limit: 20);
    if (generation != _generation) return;
    try {
      await db.transaction(() async {
        if (generation != _generation) throw const _StalePage();
        for (final dto in page.users) {
          await _import(dto);
        }
        if (generation != _generation) throw const _StalePage();
        await db
            .into(db.feeds)
            .insertOnConflictUpdate(
              FeedsCompanion.insert(
                id: 'contacts',
                nextOffset: page.users.isEmpty
                    ? page.total
                    : page.skip + page.users.length,
                total: page.total,
              ),
            );
      });
    } on _StalePage {
      // Rolling back also prevents a stale page from altering cached records.
    }
  }

  Future<void> _import(ContactDto dto) async {
    final previous = await (db.select(
      db.contacts,
    )..where((t) => t.remoteId.equals(dto.id))).getSingleOrNull();
    if (previous?.deleted ?? false) return;
    var incoming = dto.toContact(previous?.id ?? newId());
    if (previous != null && previous.protected) {
      // Only the form's editable core fields are overridden. Other remote
      // metadata can continue to refresh without reverting the user's intent.
      incoming = incoming.copyWith(
        name: previous.name,
        email: previous.email,
        phone: previous.phone,
        protected: true,
        revision: previous.revision,
        status: SyncStatus.values.byName(previous.syncStatus),
      );
    }
    await db.into(db.contacts).insertOnConflictUpdate(_row(incoming));
  }

  @override
  Future<void> enrichDetails(String id) async {
    final contact = await _find(id);
    if (contact == null ||
        contact.deleted ||
        contact.isLocal ||
        !await network.isOnline) {
      return;
    }
    final dto = await remote.fetchDetail(contact.remoteId!);
    await db.transaction(() => _import(dto));
  }

  @override
  Future<String> save(ContactDraft draft, {String? id}) async {
    if (!draft.isValid) {
      throw const AppFailure('Enter valid contact information.');
    }
    return db.transaction(() async {
      final previous = id == null ? null : await _find(id);
      if (id != null && (previous == null || previous.deleted)) {
        throw const AppFailure('This contact is no longer available.');
      }
      final contact =
          (previous ??
                  Contact(
                    id: newId(),
                    name: '',
                    email: '',
                    phone: '',
                    isLocal: true,
                  ))
              .copyWith(
                name: draft.name.trim(),
                email: draft.email.trim(),
                phone: draft.phone.trim(),
                protected: true,
                revision: (previous?.revision ?? 0) + 1,
                status: SyncStatus.pending,
              );
      await db.into(db.contacts).insertOnConflictUpdate(_row(contact));
      await _enqueue(
        contact,
        previous == null ? MutationKind.create : MutationKind.update,
      );
      return contact.id;
    });
  }

  Future<List<OutboxRow>> _operations(String contactId) =>
      (db.select(db.outbox)
            ..where((t) => t.contactId.equals(contactId))
            ..orderBy([(t) => OrderingTerm.asc(t.sequence)]))
          .get();

  Future<void> _enqueue(Contact contact, MutationKind kind) async {
    final operations = await _operations(contact.id);
    final unsent = operations.where((op) => op.state != 'inFlight').toList();
    if (unsent.any((op) => op.kind == MutationKind.create.name) &&
        kind != MutationKind.delete) {
      kind = MutationKind.create;
    }
    for (final op in unsent) {
      await (db.delete(
        db.outbox,
      )..where((t) => t.sequence.equals(op.sequence))).go();
    }
    await db
        .into(db.outbox)
        .insert(
          OutboxCompanion.insert(
            operationId: newId(),
            contactId: contact.id,
            kind: kind.name,
            payload: jsonEncode(_snapshot(contact)),
            nextAttemptAt: now(),
            dispatched: Value(unsent.any((operation) => operation.dispatched)),
          ),
        );
  }

  @override
  Future<void> deleteContact(String id) => db.transaction(() async {
    final contact = await _find(id);
    if (contact == null || contact.deleted) return;
    final operations = await _operations(id);
    // Only discard an initial create that was never dispatched. An attempted
    // create may have reached the service even if the response was lost.
    final neverSent =
        contact.isLocal &&
        operations.length == 1 &&
        operations.single.kind == 'create' &&
        !operations.single.dispatched &&
        operations.single.state == 'pending';
    if (neverSent) {
      await (db.delete(db.outbox)..where((t) => t.contactId.equals(id))).go();
      await (db.delete(db.contacts)..where((t) => t.id.equals(id))).go();
      return;
    }
    final deleted = contact.copyWith(
      deleted: true,
      protected: true,
      revision: contact.revision + 1,
      status: SyncStatus.pending,
    );
    await db.into(db.contacts).insertOnConflictUpdate(_row(deleted));
    await _enqueue(deleted, MutationKind.delete);
  });

  @override
  Future<void> retryFailed() => db.transaction(() async {
    final failed = await (db.select(
      db.outbox,
    )..where((t) => t.state.equals('failed'))).get();
    for (final row in failed) {
      await (db.update(
        db.outbox,
      )..where((t) => t.sequence.equals(row.sequence))).write(
        OutboxCompanion(
          state: const Value('pending'),
          attempts: const Value(0),
          nextAttemptAt: Value(now()),
          lastError: const Value(null),
        ),
      );
      await _setStatus(row.contactId, SyncStatus.pending);
    }
  });

  Future<void> _setStatus(String id, SyncStatus status) =>
      (db.update(db.contacts)..where((t) => t.id.equals(id))).write(
        ContactsCompanion(syncStatus: Value(status.name)),
      );

  @override
  Future<void> recoverInterrupted() => db.transaction(() async {
    final abandoned = await (db.select(
      db.outbox,
    )..where((t) => t.state.equals('inFlight'))).get();
    for (final row in abandoned) {
      await (db.update(
        db.outbox,
      )..where((t) => t.sequence.equals(row.sequence))).write(
        OutboxCompanion(
          state: const Value('pending'),
          nextAttemptAt: Value(now()),
        ),
      );
      await _setStatus(row.contactId, SyncStatus.pending);
    }
  });

  @override
  Future<PendingMutation?> claimNext(DateTime time) => db.transaction(() async {
    final operations = await (db.select(
      db.outbox,
    )..orderBy([(t) => OrderingTerm.asc(t.sequence)])).get();
    final seen = <String>{};
    for (final row in operations) {
      if (!seen.add(row.contactId)) continue;
      if (row.state != 'pending' || row.nextAttemptAt.isAfter(time)) continue;
      await (db.update(
        db.outbox,
      )..where((t) => t.sequence.equals(row.sequence))).write(
        OutboxCompanion(
          state: const Value('inFlight'),
          attempts: Value(row.attempts + 1),
          dispatched: const Value(true),
        ),
      );
      await _setStatus(row.contactId, SyncStatus.syncing);
      return PendingMutation(
        id: row.operationId,
        contact: _restore(jsonDecode(row.payload) as Map<String, dynamic>),
        kind: MutationKind.values.byName(row.kind),
        attempts: row.attempts + 1,
      );
    }
    return null;
  });

  @override
  Future<void> send(PendingMutation mutation) => remote.mutate(mutation);

  @override
  Future<void> acknowledge(PendingMutation mutation) =>
      db.transaction(() async {
        await (db.delete(
          db.outbox,
        )..where((t) => t.operationId.equals(mutation.id))).go();
        final remaining = await _operations(mutation.contact.id);
        final status = remaining.isEmpty
            ? SyncStatus.synced
            : remaining.any((op) => op.state == 'failed')
            ? SyncStatus.failed
            : SyncStatus.pending;
        await _setStatus(mutation.contact.id, status);
      });

  @override
  Future<void> fail(
    PendingMutation mutation,
    AppFailure failure, {
    required DateTime nextAttemptAt,
    required bool exhausted,
  }) => db.transaction(() async {
    await (db.update(
      db.outbox,
    )..where((t) => t.operationId.equals(mutation.id))).write(
      OutboxCompanion(
        state: Value(exhausted ? 'failed' : 'pending'),
        nextAttemptAt: Value(nextAttemptAt),
        lastError: Value(failure.message),
      ),
    );
    final contact = await _find(mutation.contact.id);
    // A newer user revision supersedes a failed old update. Coalesce the old
    // failure into the newest desired state, unless it is the initial create.
    final operations = await _operations(mutation.contact.id);
    if (contact != null &&
        contact.revision > mutation.contact.revision &&
        mutation.kind != MutationKind.create &&
        operations.length > 1) {
      await (db.delete(
        db.outbox,
      )..where((t) => t.operationId.equals(mutation.id))).go();
      await _setStatus(contact.id, SyncStatus.pending);
    } else {
      await _setStatus(
        mutation.contact.id,
        exhausted ? SyncStatus.failed : SyncStatus.pending,
      );
    }
  });

  @override
  Future<DateTime?> nextRetryAt() async {
    final operations = await (db.select(
      db.outbox,
    )..orderBy([(t) => OrderingTerm.asc(t.sequence)])).get();
    final seen = <String>{};
    DateTime? next;
    for (final row in operations) {
      if (!seen.add(row.contactId) || row.state != 'pending') continue;
      if (next == null || row.nextAttemptAt.isBefore(next)) {
        next = row.nextAttemptAt;
      }
    }
    return next;
  }

  Map<String, dynamic> _snapshot(Contact c) => {
    'id': c.id,
    'remoteId': c.remoteId,
    'name': c.name,
    'email': c.email,
    'phone': c.phone,
    'avatar': c.avatar,
    'details': c.details,
    'isLocal': c.isLocal,
    'deleted': c.deleted,
    'revision': c.revision,
    'protected': c.protected,
  };

  Contact _restore(Map<String, dynamic> data) => Contact(
    id: data['id'] as String,
    remoteId: data['remoteId'] as int?,
    name: data['name'] as String,
    email: data['email'] as String,
    phone: data['phone'] as String,
    avatar: data['avatar'] as String,
    details: Map<String, String>.from(data['details'] as Map),
    isLocal: data['isLocal'] as bool,
    deleted: data['deleted'] as bool,
    revision: data['revision'] as int,
    protected: data['protected'] as bool,
  );
}

class _StalePage implements Exception {
  const _StalePage();
}
