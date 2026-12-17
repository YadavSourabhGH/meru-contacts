import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meru_contacts/core/failure.dart';
import 'package:meru_contacts/features/contacts/data/contact_dto.dart';
import 'package:meru_contacts/features/contacts/data/database.dart';
import 'package:meru_contacts/features/contacts/data/local_contacts_repository.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/contacts/domain/contacts_repository.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';

void main() {
  setUpAll(registerMutationFallback);
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.close());

  test(
    'contacts and outbox survive closing and reopening the SQLite file',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'meru-persistence-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/contacts.sqlite');
      final firstDb = AppDatabase(NativeDatabase(file));
      final first = LocalContactsRepository(
        db: firstDb,
        remote: h.remote,
        network: h.network,
      );
      final id = await first.save(draft);
      await first.claimNext(DateTime.now().add(const Duration(seconds: 1)));
      await firstDb.close();
      final secondDb = AppDatabase(NativeDatabase(file));
      addTearDown(secondDb.close);
      final second = LocalContactsRepository(
        db: secondDb,
        remote: h.remote,
        network: h.network,
      );
      await second.recoverInterrupted();
      expect((await second.watchContact(id).first)!.name, draft.name);
      final operations = await secondDb.select(secondDb.outbox).get();
      expect(operations.single.state, 'pending');
      expect(operations.single.dispatched, isTrue);
    },
  );

  test(
    'an attempted create retains dispatch history when edited and deleted',
    () async {
      final id = await h.repository.save(draft);
      final create = await h.repository.claimNext(h.time);
      await h.repository.fail(
        create!,
        const AppFailure('Timeout', retryable: true),
        nextAttemptAt: h.time,
        exhausted: false,
      );
      await h.repository.save(editedDraft, id: id);
      expect((await h.operations).single.dispatched, isTrue);
      await h.repository.deleteContact(id);
      expect((await h.operations).single.kind, 'delete');
      expect((await h.db.select(h.db.contacts).get()).single.deleted, isTrue);
    },
  );

  test('first offline launch has an empty usable database and bounded load failure', () async {
    expect(await h.repository.watchContacts().first, isEmpty);
    await expectLater(h.repository.loadNextPage(), throwsA(isA<AppFailure>()));
    final id = await h.repository.save(draft);
    expect(
      (await h.repository.watchContact(id).first)!.status,
      SyncStatus.pending,
    );
    verifyNever(
      () => h.remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    );
  });

  test(
    'offline create then edit coalesces into the latest create snapshot',
    () async {
      final id = await h.repository.save(draft);
      await h.repository.save(editedDraft, id: id);
      final ops = await h.operations;
      expect(ops, hasLength(1));
      expect(ops.single.kind, 'create');
      final claimed = await h.repository.claimNext(h.time);
      expect(claimed!.contact.name, editedDraft.name);
      expect(claimed.contact.id, id);
    },
  );

  test('offline create then delete never sends anything', () async {
    final id = await h.repository.save(draft);
    await h.repository.deleteContact(id);
    expect(await h.repository.watchContacts().first, isEmpty);
    expect(await h.operations, isEmpty);
    expect(await h.db.select(h.db.contacts).get(), isEmpty);
  });

  test('edit then delete seeded contact leaves a durable tombstone', () async {
    final id = await h.seed();
    await h.repository.save(editedDraft, id: id);
    await h.repository.deleteContact(id);
    expect((await h.operations).single.kind, 'delete');
    expect(await h.repository.watchContact(id).first, isNull);
    h.network.online = true;
    await h.repository.refresh();
    expect(await h.repository.watchContacts().first, isEmpty);
    expect((await h.db.select(h.db.contacts).get()).single.deleted, isTrue);
  });

  test('acknowledged local core edits survive unchanged API refresh', () async {
    final id = await h.seed();
    await h.repository.save(editedDraft, id: id);
    final mutation = await h.repository.claimNext(h.time);
    await h.repository.acknowledge(mutation!);
    h.network.online = true;
    await h.repository.refresh();
    final contact = await h.repository.watchContact(id).first;
    expect(contact!.name, editedDraft.name);
    expect(contact.status, SyncStatus.synced);
    expect(contact.details['City'], 'Delhi');
  });

  test(
    'offline name/email search includes Unicode and all saved contacts',
    () async {
      await h.repository.save(draft);
      await h.repository.save(
        const ContactDraft(
          name: 'ÉMILIE 山田',
          email: 'second@example.com',
          phone: '1234567890',
        ),
      );
      expect(
        (await h.repository.watchContacts('Émilie').first).single.name,
        'ÉMILIE 山田',
      );
      expect(
        (await h.repository.watchContacts('SECOND@').first).single.email,
        'second@example.com',
      );
      expect(await h.repository.watchContacts('%_').first, isEmpty);
    },
  );

  test(
    'pagination retries the same remote offset and never uses local row count',
    () async {
      h.network.online = true;
      when(() => h.remote.fetchPage(skip: 0, limit: 20)).thenAnswer(
        (_) async => ContactsPage([user(1), user(2)], total: 4, skip: 0),
      );
      await h.repository.loadNextPage();
      final id = (await h.repository.watchContacts().first).first.id;
      await h.repository.deleteContact(id);
      when(() => h.remote.fetchPage(skip: 2, limit: 20))
          .thenThrow(const AppFailure('Disconnected', retryable: true));
      await expectLater(
        h.repository.loadNextPage(),
        throwsA(isA<AppFailure>()),
      );
      expect((await h.repository.getFeedState()).nextOffset, 2);
      when(() => h.remote.fetchPage(skip: 2, limit: 20)).thenAnswer(
        (_) async => ContactsPage([user(3), user(4)], total: 4, skip: 2),
      );
      await h.repository.loadNextPage();
      expect((await h.repository.getFeedState()).hasMore, isFalse);
      expect(await h.repository.watchContacts().first, hasLength(3));
      verify(() => h.remote.fetchPage(skip: 2, limit: 20)).called(2);
    },
  );

  test('simultaneous load-more calls share one request', () async {
    h.network.online = true;
    final pending = Completer<ContactsPage>();
    when(() => h.remote.fetchPage(skip: 0, limit: 20))
        .thenAnswer((_) => pending.future);
    final a = h.repository.loadNextPage();
    final b = h.repository.loadNextPage();
    pending.complete(ContactsPage([user(1)], total: 1, skip: 0));
    await Future.wait([a, b]);
    verify(() => h.remote.fetchPage(skip: 0, limit: 20)).called(1);
  });

  test('late page cannot overwrite a successful refresh generation', () async {
    h.network.online = true;
    await h.repository.refresh();
    await (h.db.update(h.db.feeds))
        .write(const FeedsCompanion(nextOffset: Value(1), total: Value(4)));
    final delayed = Completer<ContactsPage>();
    final started = Completer<void>();
    when(() => h.remote.fetchPage(skip: 1, limit: 20)).thenAnswer((_) {
      started.complete();
      return delayed.future;
    });
    final oldPage = h.repository.loadNextPage();
    await started.future;
    await h.repository.refresh();
    delayed.complete(ContactsPage([user(2)], total: 4, skip: 1));
    await oldPage;
    expect((await h.repository.getFeedState()).nextOffset, 1);
    expect(await h.repository.watchContacts().first, hasLength(1));
  });

  test('contact and outbox roll back together on enqueue failure', () async {
    var count = 0;
    final broken = LocalContactsRepository(
      db: h.db,
      remote: h.remote,
      network: h.network,
      now: () => h.time,
      newId: () {
        if (count++ > 0) throw StateError('Simulated storage failure');
        return 'rollback-id';
      },
    );
    await expectLater(broken.save(draft), throwsStateError);
    expect(await h.db.select(h.db.contacts).get(), isEmpty);
    expect(await h.operations, isEmpty);
  });

  test(
    'pending records remain visible when using a fresh repository instance',
    () async {
      final id = await h.repository.save(draft);
      final reopened = LocalContactsRepository(
        db: h.db,
        remote: h.remote,
        network: h.network,
      );
      expect((await reopened.watchContact(id).first)!.name, draft.name);
      expect(await reopened.nextRetryAt(), isNotNull);
    },
  );

  test('detail enrichment tolerates offline and local-only records', () async {
    final id = await h.repository.save(draft);
    await h.repository.enrichDetails(id);
    h.network.online = true;
    await h.repository.enrichDetails(id);
    verifyNever(() => h.remote.fetchDetail(any()));
    final seeded = await h.seed();
    h.network.online = true;
    await h.repository.enrichDetails(seeded);
    expect(
      (await h.repository.watchContact(seeded).first)!.details['Company'],
      'Meru',
    );
  });

  test(
    'invalid saves and missing edit IDs never create an operation',
    () async {
      await expectLater(
        h.repository.save(const ContactDraft(name: '', email: 'x', phone: 'a')),
        throwsA(isA<AppFailure>()),
      );
      await expectLater(
        h.repository.save(draft, id: 'missing'),
        throwsA(isA<AppFailure>()),
      );
      await h.repository.deleteContact('missing');
      expect(await h.operations, isEmpty);
    },
  );

  test('SaveContact deduplicates concurrent submissions', () async {
    final save = SaveContact(h.repository);
    final ids = await Future.wait([save(draft), save(draft)]);
    expect(ids[0], ids[1]);
    expect(await h.repository.watchContacts().first, hasLength(1));
    expect(await h.operations, hasLength(1));
  });

  test(
    'contact validation accepts Unicode, single names and international phones',
    () {
      expect(ContactDraft.validateName('山田'), isNull);
      expect(ContactDraft.validateName('  '), isNotNull);
      expect(ContactDraft.validateEmail(' first@example.com '), isNull);
      expect(ContactDraft.validateEmail('first@'), isNotNull);
      expect(ContactDraft.validatePhone('+91 (98765) 43210'), isNull);
      expect(ContactDraft.validatePhone('12abc4567'), isNotNull);
      expect(ContactDraft.validatePhone('123'), isNotNull);
      expect(ContactDraft.validatePhone('1234567890123456'), isNotNull);
    },
  );

  test('DTO handles missing optional values and round-trips JSON', () {
    final dto = ContactDto({
      'id': 42,
      'firstName': null,
      'email': 8,
      'address': null,
    });
    final contact = ContactDto(dto.toJson()).toContact('id');
    expect(contact.displayName, 'Unnamed contact');
    expect(contact.email, isEmpty);
    expect(contact.details, isEmpty);
    expect(contact, contact.copyWith());
  });

  test(
    'acknowledged fake creations keep independent local identities',
    () async {
      final a = await h.repository.save(draft);
      final b = await h.repository.save(editedDraft);
      h.network.online = true;
      await h.engine.flush();
      expect(a, isNot(b));
      final contacts = await h.repository.watchContacts().first;
      expect(contacts, hasLength(2));
      expect(
        contacts.every(
          (c) => c.remoteId == null && c.status == SyncStatus.synced,
        ),
        isTrue,
      );
    },
  );

  test(
    'failed delete remains hidden and is included in summary/retry',
    () async {
      final id = await h.seed();
      await h.repository.deleteContact(id);
      final mutation = await h.repository.claimNext(h.time);
      await h.repository.fail(
        mutation!,
        const AppFailure('Rejected'),
        nextAttemptAt: h.time,
        exhausted: true,
      );
      expect(await h.repository.watchContacts().first, isEmpty);
      expect((await h.repository.watchSyncSummary().first).failed, 1);
      await h.repository.retryFailed();
      expect((await h.repository.watchSyncSummary().first).pending, 1);
      expect((await h.operations).single.attempts, 0);
    },
  );
}
