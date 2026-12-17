import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:meru_contacts/core/failure.dart';
import 'package:meru_contacts/features/contacts/data/remote_source.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/sync/domain/sync_gateway.dart';

class MemoryAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  String body = '{}';
  Map<String, List<String>> extraHeaders = {};
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        'content-type': ['application/json'],
        ...extraHeaders,
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late MemoryAdapter adapter;
  late Dio dio;
  late DummyJsonSource source;
  setUp(() {
    adapter = MemoryAdapter();
    dio = DummyJsonSource.createClient()..httpClientAdapter = adapter;
    source = DummyJsonSource(dio);
  });
  tearDown(() => dio.close());

  test('page request is bounded and decodes typed records', () async {
    adapter.body =
        '{"users":[{"id":1,"firstName":"Emily"}],"total":25,"skip":20}';
    final page = await source.fetchPage(skip: 20, limit: 20);
    expect(page.users.single.id, 1);
    expect(page.skip, 20);
    expect(page.total, 25);
    expect(adapter.requests.single.queryParameters, {'skip': 20, 'limit': 20});
    expect(dio.options.connectTimeout, const Duration(seconds: 10));
  });

  test('single-user details are fetched by the real remote ID', () async {
    adapter.body = '{"id":2,"firstName":"Asha"}';
    expect((await source.fetchDetail(2)).id, 2);
    expect(adapter.requests.single.path, '/users/2');
  });

  PendingMutation mutation({
    bool local = false,
    MutationKind kind = MutationKind.update,
  }) => PendingMutation(
    id: 'op',
    contact: Contact(
      id: 'local',
      remoteId: local ? null : 3,
      name: 'Asha Singh',
      email: 'a@example.com',
      phone: '1234567890',
      isLocal: local,
    ),
    kind: kind,
    attempts: 1,
  );

  test('seeded edits and deletes use PUT and DELETE', () async {
    await source.mutate(mutation());
    await source.mutate(mutation(kind: MutationKind.delete));
    expect(adapter.requests.map((r) => r.method), ['PUT', 'DELETE']);
    expect(adapter.requests.first.path, '/users/3');
    expect((adapter.requests.first.data as Map)['lastName'], 'Singh');
  });

  test('local creations and later edits POST snapshots; local delete sends no HTTP', () async {
    await source.mutate(mutation(local: true, kind: MutationKind.create));
    await source.mutate(mutation(local: true));
    await source.mutate(mutation(local: true, kind: MutationKind.delete));
    expect(adapter.requests, hasLength(2));
    expect(
      adapter.requests.every(
        (r) => r.path == '/users/add' && r.method == 'POST',
      ),
      isTrue,
    );
  });

  test('HTTP 404 is an explicit non-retryable conflict', () async {
    adapter.status = 404;
    await expectLater(
      source.fetchDetail(9),
      throwsA(
        isA<AppFailure>()
            .having((e) => e.retryable, 'retryable', false)
            .having(
              (e) => e.message,
              'message',
              contains('no longer available'),
            ),
      ),
    );
  });

  test('HTTP 429 respects Retry-After and 500 is retryable', () async {
    adapter.status = 429;
    adapter.extraHeaders = {
      'retry-after': ['30'],
    };
    await expectLater(
      source.fetchDetail(1),
      throwsA(
        isA<AppFailure>()
            .having(
              (e) => e.retryAfter,
              'retryAfter',
              const Duration(seconds: 30),
            )
            .having((e) => e.retryable, 'retryable', true),
      ),
    );
    adapter.status = 500;
    await expectLater(
      source.fetchDetail(1),
      throwsA(isA<AppFailure>().having((e) => e.retryable, 'retryable', true)),
    );
  });

  test('unexpected JSON shape is a typed failure', () async {
    adapter.body = '{"users":"invalid","total":1,"skip":0}';
    await expectLater(
      source.fetchPage(skip: 0, limit: 20),
      throwsA(isA<AppFailure>()),
    );
  });
}
