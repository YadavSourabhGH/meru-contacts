import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:meru_contacts/core/failure.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/sync/domain/sync_gateway.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';

void main() {
  setUpAll(registerMutationFallback);
  late Harness h;
  setUp(() => h = Harness());
  tearDown(() => h.close());

  test(
    'start automatically flushes queued changes when connectivity returns',
    () async {
      await h.repository.save(draft);
      await h.engine.start();
      await h.engine.flush();
      final synced = h.repository.watchSyncSummary().firstWhere(
        (summary) => summary.pending == 0,
      );
      h.network.setOnline(true);
      await synced;
      await h.engine.flush();
      verify(() => h.remote.mutate(any())).called(1);
    },
  );

  test('offline flush leaves durable work queued', () async {
    await h.repository.save(draft);
    await h.engine.flush();
    expect((await h.operations).single.state, 'pending');
    verifyNever(() => h.remote.mutate(any()));
  });

  test('successful sync dequeues only acknowledged work', () async {
    final id = await h.repository.save(draft);
    h.network.online = true;
    await h.engine.flush();
    expect(await h.operations, isEmpty);
    expect(
      (await h.repository.watchContact(id).first)!.status,
      SyncStatus.synced,
    );
  });

  test(
    'transient failures use exponential backoff and stop after five attempts',
    () async {
      await h.repository.save(draft);
      h.network.online = true;
      when(() => h.remote.mutate(any()))
          .thenThrow(const AppFailure('Timeout', retryable: true));
      for (var attempt = 1; attempt <= 5; attempt++) {
        await h.engine.flush();
        final row = (await h.operations).single;
        expect(row.attempts, attempt);
        expect(row.state, attempt == 5 ? 'failed' : 'pending');
        if (attempt < 5) {
          final expected = Duration(seconds: 1 << (attempt - 1));
          expect(row.nextAttemptAt.difference(h.time), expected);
          await h.engine.flush();
          expect((await h.operations).single.attempts, attempt);
          h.time = row.nextAttemptAt;
        }
      }
      expect((await h.repository.watchSyncSummary().first).failed, 1);
      when(() => h.remote.mutate(any())).thenAnswer((_) async {});
      await h.repository.retryFailed();
      await h.engine.flush();
      expect(await h.operations, isEmpty);
    },
  );

  test(
    'non-retryable failure surfaces immediately while other contacts continue',
    () async {
      final a = await h.repository.save(draft);
      await h.repository.save(editedDraft);
      h.network.online = true;
      when(() => h.remote.mutate(any())).thenAnswer((invocation) async {
        final mutation =
            invocation.positionalArguments.first as PendingMutation;
        if (mutation.contact.id == a) throw const AppFailure('Invalid payload');
      });
      await h.engine.flush();
      expect(await h.operations, hasLength(1));
      expect((await h.operations).single.state, 'failed');
      expect((await h.repository.watchSyncSummary().first).failed, 1);
    },
  );

  test('Retry-After delays retry without a tight request loop', () async {
    await h.repository.save(draft);
    h.network.online = true;
    when(() => h.remote.mutate(any())).thenThrow(
      const AppFailure(
        'Rate limited',
        retryable: true,
        retryAfter: Duration(seconds: 30),
      ),
    );
    await h.engine.flush();
    expect(
      (await h.operations).single.nextAttemptAt.difference(h.time),
      const Duration(seconds: 30),
    );
    await h.engine.flush();
    verify(() => h.remote.mutate(any())).called(1);
  });

  test('old acknowledgement cannot clear an edit made in flight', () async {
    final id = await h.repository.save(draft);
    final old = await h.repository.claimNext(h.time);
    await h.repository.save(editedDraft, id: id);
    await h.repository.acknowledge(old!);
    expect(
      (await h.repository.watchContact(id).first)!.status,
      SyncStatus.pending,
    );
    expect((await h.operations).single.kind, 'update');
    final next = await h.repository.claimNext(h.time);
    expect(next!.contact.name, editedDraft.name);
    await h.repository.acknowledge(next);
    expect((await h.repository.watchContact(id).first)!.name, editedDraft.name);
  });

  test(
    'delete while create is in flight remains hidden after old acknowledgement',
    () async {
      final id = await h.repository.save(draft);
      final create = await h.repository.claimNext(h.time);
      await h.repository.deleteContact(id);
      await h.repository.acknowledge(create!);
      expect(await h.repository.watchContacts().first, isEmpty);
      expect((await h.operations).single.kind, 'delete');
      h.network.online = true;
      await h.engine.flush();
      expect(await h.operations, isEmpty);
      expect(await h.repository.watchContacts().first, isEmpty);
    },
  );

  test('interrupted in-flight work is recovered after restart', () async {
    await h.repository.save(draft);
    await h.repository.claimNext(h.time);
    expect((await h.operations).single.state, 'inFlight');
    await h.repository.recoverInterrupted();
    expect((await h.operations).single.state, 'pending');
    h.network.online = true;
    await h.engine.flush();
    expect(await h.operations, isEmpty);
  });

  test('repeated reconnect signals share a single running request', () async {
    await h.repository.save(draft);
    final reached = Completer<void>();
    final response = Completer<void>();
    when(() => h.remote.mutate(any())).thenAnswer((_) {
      if (!reached.isCompleted) reached.complete();
      return response.future;
    });
    h.network.online = true;
    final a = h.engine.flush();
    await reached.future;
    final b = h.engine.flush();
    response.complete();
    await Future.wait([a, b]);
    verify(() => h.remote.mutate(any())).called(1);
  });

  test(
    'network drop during a request retains work and reconnect resumes it',
    () async {
      await h.repository.save(draft);
      h.network.online = true;
      when(() => h.remote.mutate(any())).thenAnswer((_) async {
        h.network.online = false;
        throw const AppFailure('Disconnected', retryable: true);
      });
      await h.engine.flush();
      expect((await h.operations).single.state, 'pending');
      h.time = (await h.operations).single.nextAttemptAt;
      h.network.online = true;
      when(() => h.remote.mutate(any())).thenAnswer((_) async {});
      await h.engine.flush();
      expect(await h.operations, isEmpty);
    },
  );

  test('failed older update yields to a newer desired delete', () async {
    final id = await h.seed();
    await h.repository.save(editedDraft, id: id);
    final edit = await h.repository.claimNext(h.time);
    await h.repository.deleteContact(id);
    await h.repository.fail(
      edit!,
      const AppFailure('Timeout', retryable: true),
      nextAttemptAt: h.time.add(const Duration(seconds: 10)),
      exhausted: false,
    );
    final next = await h.repository.claimNext(h.time);
    expect(next!.kind, MutationKind.delete);
    expect(await h.repository.watchContacts().first, isEmpty);
  });
}
