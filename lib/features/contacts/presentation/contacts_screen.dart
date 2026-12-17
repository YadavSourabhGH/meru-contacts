import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/failure.dart';

import '../domain/contact.dart';
import 'contact_widgets.dart';
import 'providers.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});
  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_loadMore);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(ref.read(feedControllerProvider.notifier).load());
    });
  }

  void _loadMore() {
    if (!_scroll.hasClients ||
        _scroll.position.extentAfter > 350 ||
        _search.text.trim().isNotEmpty) {
      return;
    }
    final feed = ref.read(feedControllerProvider);
    if (!feed.loading && feed.error == null && feed.feed.hasMore) {
      unawaited(ref.read(feedControllerProvider.notifier).load());
    }
  }

  void _clear() {
    _search.clear();
    ref.read(searchProvider.notifier).change('');
    setState(() {});
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final feed = ref.watch(feedControllerProvider);
    final query = ref.watch(searchProvider);
    final online = ref.watch(onlineProvider).asData?.value ?? false;
    final summary =
        ref.watch(summaryProvider).asData?.value ?? const SyncSummary();
    final startup = ref.watch(syncCoordinatorProvider);
    final syncError = ref.watch(syncErrorProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('meru.'),
        actions: [
          IconButton(
            tooltip: 'About sync',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Your contacts, always with you'),
                content: const SingleChildScrollView(
                  child: Text(
                    'Changes are saved on this device first. '
                    'Pending changes sync automatically when you reconnect.\n\nThis demo uses DummyJSON. '
                    'Synced means the mock service acknowledged a change; it does not store your changes remotely.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Got it'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/contacts/new'),
        icon: const Icon(Icons.add),
        label: const Text('New contact'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.read(feedControllerProvider.notifier).load(refresh: true),
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'People worth\nkeeping close.',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.2,
                              height: 1.1,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'A little space for your connections.',
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _search,
                        onChanged: (text) {
                          ref.read(searchProvider.notifier).change(text);
                          setState(() {});
                        },
                        decoration: InputDecoration(
                          hintText: 'Search saved contacts',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  icon: const Icon(Icons.close),
                                  onPressed: _clear,
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _ConnectionBar(online: online, summary: summary),
                      if (startup.hasError || syncError.hasError)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'Sync could not start. Restart the app to retry.',
                          ),
                        ),
                      if (syncError.asData?.value case final String error)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(error),
                        ),
                      const SizedBox(height: 20),
                      Text(
                        query.isEmpty
                            ? 'YOUR CONTACTS'
                            : 'SEARCHING SAVED CONTACTS',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.7,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              ref
                  .watch(contactsProvider)
                  .when(
                    loading: () => const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                    error: (error, stack) => SliverToBoxAdapter(
                      child: MessageState(
                        icon: Icons.storage_outlined,
                        title: 'Could not open your contacts',
                        message: errorMessage(error),
                        action: TextButton(
                          onPressed: () => ref.invalidate(contactsProvider),
                          child: const Text('Retry'),
                        ),
                      ),
                    ),
                    data: (items) => _content(items, feed, query, online),
                  ),
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content(
    List<Contact> items,
    FeedUiState feed,
    String query,
    bool online,
  ) {
    if (items.isEmpty && feed.loading && query.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    if (items.isEmpty) {
      final searching = query.isNotEmpty;
      return SliverToBoxAdapter(
        child: MessageState(
          icon: searching
              ? Icons.search_off
              : online
              ? Icons.people_outline
              : Icons.wifi_off,
          title: searching
              ? 'No saved contacts match'
              : !online
              ? 'Your offline address book'
              : feed.error != null
              ? 'Could not load contacts'
              : 'Make your first connection',
          message: searching
              ? 'Try a different name or email. Search covers contacts saved on this device.'
              : !online
              ? 'There are no saved contacts yet. Add one now, or connect to load the directory.'
              : feed.error ?? 'Add someone new to get started.',
          action: TextButton.icon(
            icon: Icon(searching ? Icons.close : Icons.refresh),
            onPressed: searching
                ? _clear
                : () => ref
                      .read(feedControllerProvider.notifier)
                      .load(refresh: true),
            label: Text(searching ? 'Clear search' : 'Retry loading'),
          ),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverList.builder(
        itemCount: items.length + 1,
        itemBuilder: (context, index) {
          if (index == items.length) {
            if (query.isNotEmpty) return const SizedBox(height: 12);
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: feed.loading
                    ? const CircularProgressIndicator()
                    : feed.error != null
                    ? Column(
                        children: [
                          Text(feed.error!, textAlign: TextAlign.center),
                          TextButton(
                            onPressed: () => ref
                                .read(feedControllerProvider.notifier)
                                .load(),
                            child: const Text('Retry loading'),
                          ),
                        ],
                      )
                    : feed.feed.hasMore
                    ? TextButton(
                        onPressed: () =>
                            ref.read(feedControllerProvider.notifier).load(),
                        child: const Text('Load more contacts'),
                      )
                    : const Text(
                        'You’re all caught up',
                        style: TextStyle(fontSize: 12),
                      ),
              ),
            );
          }
          final contact = items[index];
          return Card(
            key: ValueKey(contact.id),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => context.push('/contacts/${contact.id}'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ContactAvatar(contact),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            contact.displayName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            contact.email.isEmpty ? 'No email' : contact.email,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            contact.phone.isEmpty ? 'No phone' : contact.phone,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 9),
                          SyncBadge(contact.status),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 18),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ConnectionBar extends ConsumerWidget {
  const _ConnectionBar({required this.online, required this.summary});
  final bool online;
  final SyncSummary summary;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final status = summary.failed > 0
        ? '${summary.failed} failed · ${summary.pending} pending'
        : summary.pending > 0
        ? '${summary.pending} changes waiting to sync'
        : online
        ? 'Saved on this device · up to date'
        : 'Changes stay on this device';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${online ? '' : 'Offline · '}$status',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          if (summary.failed > 0)
            TextButton(
              onPressed: () async {
                try {
                  await ref.read(repositoryProvider).retryFailed();
                  ref.read(syncEngineProvider).kick();
                } catch (error) {
                  if (context.mounted) showError(context, error);
                }
              },
              child: const Text('Retry'),
            ),
        ],
      ),
    );
  }
}
