import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

part 'database.g.dart';

@DataClassName('ContactRow')
class Contacts extends Table {
  TextColumn get id => text()();
  IntColumn get remoteId => integer().nullable().unique()();
  TextColumn get name => text()();
  TextColumn get email => text()();
  TextColumn get phone => text()();
  TextColumn get avatar => text().withDefault(const Constant(''))();
  TextColumn get details => text().withDefault(const Constant('{}'))();
  BoolColumn get isLocal => boolean().withDefault(const Constant(false))();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  BoolColumn get protected => boolean().withDefault(const Constant(false))();
  IntColumn get revision => integer().withDefault(const Constant(0))();
  TextColumn get syncStatus => text().withDefault(const Constant('synced'))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('OutboxRow')
class Outbox extends Table {
  IntColumn get sequence => integer().autoIncrement()();
  TextColumn get operationId => text().unique()();
  TextColumn get contactId => text().references(Contacts, #id)();
  TextColumn get kind => text()();
  TextColumn get payload => text()();
  TextColumn get state => text().withDefault(const Constant('pending'))();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  BoolColumn get dispatched => boolean().withDefault(const Constant(false))();
  DateTimeColumn get nextAttemptAt => dateTime()();
  TextColumn get lastError => text().nullable()();
}

@DataClassName('FeedRow')
class Feeds extends Table {
  TextColumn get id => text()();
  IntColumn get nextOffset => integer()();
  IntColumn get total => integer()();
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Contacts, Outbox, Feeds])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);
  AppDatabase.production()
    : super(
        driftDatabase(
          name: 'meru_contacts',
          native: const DriftNativeOptions(
            databaseDirectory: getApplicationSupportDirectory,
          ),
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) => migrator.createAll(),
    beforeOpen: (_) async => customStatement('PRAGMA foreign_keys = ON'),
  );
}
