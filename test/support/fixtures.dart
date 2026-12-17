import 'dart:async';

import 'package:drift/native.dart';
import 'package:meru_contacts/core/network_monitor.dart';
import 'package:meru_contacts/features/contacts/data/contact_dto.dart';
import 'package:meru_contacts/features/contacts/data/database.dart';
import 'package:meru_contacts/features/contacts/data/local_contacts_repository.dart';
import 'package:meru_contacts/features/contacts/data/remote_source.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/sync/domain/sync_engine.dart';
import 'package:meru_contacts/features/sync/domain/sync_gateway.dart';
import 'package:mocktail/mocktail.dart';

class MockRemote extends Mock implements RemoteSource {}

class FakeNetwork implements NetworkMonitor {
  bool online = false;
  final controller = StreamController<bool>.broadcast();
  @override
  Future<bool> get isOnline async => online;
  @override
  Stream<bool> get changes => controller.stream;
  void setOnline(bool value) {
    online = value;
    controller.add(value);
  }

  Future<void> close() => controller.close();
}

ContactDto user(
  int id, {
  String name = 'Emily',
  String email = 'emily@example.com',
}) => ContactDto({
  'id': id,
  'firstName': name,
  'lastName': 'Johnson',
  'email': email,
  'phone': '+1 555 123 4567',
  'address': {'city': 'Delhi'},
  'company': {'name': 'Meru'},
});

const draft = ContactDraft(
  name: 'Asha Shah',
  email: 'asha@example.com',
  phone: '+91 98765 43210',
);
const editedDraft = ContactDraft(
  name: 'Asha Singh',
  email: 'asha.singh@example.com',
  phone: '+91 98765 43210',
);

class Harness {
  Harness() {
    var id = 0;
    when(
      () => remote.fetchPage(
        skip: any(named: 'skip'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async => ContactsPage([user(1)], total: 1, skip: 0));
    when(() => remote.fetchDetail(any())).thenAnswer((_) async => user(1));
    when(() => remote.mutate(any())).thenAnswer((_) async {});
    repository = LocalContactsRepository(
      db: db,
      remote: remote,
      network: network,
      now: () => time,
      newId: () => 'local-${id++}',
    );
    engine = SyncEngine(
      gateway: repository,
      network: network,
      now: () => time,
      jitter: () => 0,
    );
  }
  final db = AppDatabase(NativeDatabase.memory());
  final remote = MockRemote();
  final network = FakeNetwork();
  DateTime time = DateTime.utc(2026, 12, 17);
  late final LocalContactsRepository repository;
  late final SyncEngine engine;

  Future<String> seed() async {
    network.online = true;
    await repository.refresh();
    network.online = false;
    return (await repository.watchContacts().first)
        .firstWhere((c) => c.remoteId == 1)
        .id;
  }

  Future<List<OutboxRow>> get operations => db.select(db.outbox).get();

  Future<void> close() async {
    engine.dispose();
    await network.close();
    await db.close();
  }
}

void registerMutationFallback() => registerFallbackValue(
  PendingMutation(
    id: 'fallback',
    contact: Contact(id: 'fallback', name: '', email: '', phone: ''),
    kind: MutationKind.create,
    attempts: 0,
  ),
);
