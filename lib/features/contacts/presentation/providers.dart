import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network_monitor.dart';
import '../../../core/failure.dart';
import '../../sync/domain/sync_engine.dart';
import '../data/database.dart';
import '../data/local_contacts_repository.dart';
import '../data/remote_source.dart';
import '../domain/contact.dart';
import '../domain/contacts_repository.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase.production();
  ref.onDispose(() => unawaited(db.close()));
  return db;
});

final networkProvider = Provider<NetworkMonitor>(
  (ref) => DeviceNetworkMonitor(Connectivity()),
);

final localRepositoryProvider = Provider<LocalContactsRepository>((ref) {
  final client = DummyJsonSource.createClient();
  ref.onDispose(() => client.close());
  return LocalContactsRepository(
    db: ref.watch(databaseProvider),
    remote: DummyJsonSource(client),
    network: ref.watch(networkProvider),
  );
});

final repositoryProvider = Provider<ContactsRepository>(
  (ref) => ref.watch(localRepositoryProvider),
);

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    gateway: ref.watch(localRepositoryProvider),
    network: ref.watch(networkProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final syncCoordinatorProvider = FutureProvider<void>((ref) async {
  final engine = ref.watch(syncEngineProvider);
  final subscription = ref.watch(repositoryProvider).watchSyncSummary().listen((
    summary,
  ) {
    if (summary.pending > 0) engine.kick();
  });
  final lifecycle = AppLifecycleListener(onResume: engine.kick);
  ref.onDispose(() {
    lifecycle.dispose();
    unawaited(subscription.cancel());
  });
  await engine.start();
});

final onlineProvider = StreamProvider<bool>((ref) async* {
  final network = ref.watch(networkProvider);
  yield await network.isOnline;
  yield* network.changes;
});

final syncErrorProvider = StreamProvider<String>(
  (ref) => ref.watch(syncEngineProvider).errors,
);
final summaryProvider = StreamProvider<SyncSummary>(
  (ref) => ref.watch(repositoryProvider).watchSyncSummary(),
);

class SearchQuery extends Notifier<String> {
  Timer? _timer;
  @override
  String build() {
    ref.onDispose(() => _timer?.cancel());
    return '';
  }

  void change(String text) {
    _timer?.cancel();
    // Queries are keyed providers, so an old stream cannot publish into a new
    // query. The old results remain visible only during the debounce interval.
    if (text.trim().isEmpty) {
      state = '';
    } else {
      _timer = Timer(
        const Duration(milliseconds: 350),
        () => state = text.trim(),
      );
    }
  }
}

final searchProvider = NotifierProvider<SearchQuery, String>(SearchQuery.new);
final contactsProvider = StreamProvider<List<Contact>>(
  (ref) =>
      ref.watch(repositoryProvider).watchContacts(ref.watch(searchProvider)),
);
final contactProvider = StreamProvider.autoDispose.family<Contact?, String>(
  (ref, id) => ref.watch(repositoryProvider).watchContact(id),
);
final saveContactProvider = Provider.autoDispose<SaveContact>(
  (ref) => SaveContact(ref.watch(repositoryProvider)),
);

class FeedUiState {
  const FeedUiState({
    this.loading = false,
    this.error,
    this.feed = const FeedState(),
  });
  final bool loading;
  final String? error;
  final FeedState feed;
}

class FeedController extends Notifier<FeedUiState> {
  bool _busy = false;
  @override
  FeedUiState build() => const FeedUiState();

  Future<void> load({bool refresh = false}) async {
    if (_busy) return;
    _busy = true;
    state = FeedUiState(loading: true, feed: state.feed);
    final repository = ref.read(repositoryProvider);
    try {
      if (refresh) {
        await repository.refresh();
      } else {
        await repository.loadNextPage();
      }
      final feed = await repository.getFeedState();
      if (ref.mounted) state = FeedUiState(feed: feed);
    } catch (error) {
      if (ref.mounted) {
        state = FeedUiState(error: errorMessage(error), feed: state.feed);
      }
    } finally {
      _busy = false;
    }
  }
}

final feedControllerProvider = NotifierProvider<FeedController, FeedUiState>(
  FeedController.new,
);
