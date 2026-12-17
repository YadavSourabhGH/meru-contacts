import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/failure.dart';

import '../domain/contact.dart';
import '../domain/contacts_repository.dart';
import 'contact_widgets.dart';
import 'providers.dart';

class ContactDetailScreen extends ConsumerStatefulWidget {
  const ContactDetailScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ContactDetailScreen> createState() =>
      _ContactDetailScreenState();
}

class _ContactDetailScreenState extends ConsumerState<ContactDetailScreen> {
  bool _deleting = false;
  @override
  void initState() {
    super.initState();
    // Enrichment failure must not replace useful cached data.
    unawaited(
      ref.read(repositoryProvider).enrichDetails(widget.id).catchError((
        Object error,
      ) {
        if (mounted) showError(context, error);
      }),
    );
  }

  Future<void> _delete(Contact contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete contact?'),
        content: Text('Remove ${contact.displayName} from your contacts?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _deleting) return;
    setState(() => _deleting = true);
    try {
      await DeleteContact(ref.read(repositoryProvider))(widget.id);
      if (mounted) context.go('/contacts');
    } catch (error) {
      if (mounted) {
        setState(() => _deleting = false);
        showError(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Contact details')),
    body: ref
        .watch(contactProvider(widget.id))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => MessageState(
            icon: Icons.error_outline,
            title: 'Could not open this contact',
            message: errorMessage(error),
            action: TextButton(
              onPressed: () => ref.invalidate(contactProvider(widget.id)),
              child: const Text('Retry'),
            ),
          ),
          data: (contact) => contact == null
              ? MessageState(
                  icon: Icons.person_off_outlined,
                  title: 'Contact not found',
                  message: 'This contact may have been removed.',
                  action: TextButton(
                    onPressed: () => context.go('/contacts'),
                    child: const Text('Back to contacts'),
                  ),
                )
              : _details(contact),
        ),
  );

  Widget _details(Contact contact) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: ContactAvatar(contact, radius: 48)),
              const SizedBox(height: 20),
              SelectableText(
                contact.displayName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Center(child: SyncBadge(contact.status)),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: _deleting
                    ? null
                    : () => context.push('/contacts/${contact.id}/edit'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit contact'),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _DetailField(label: 'Email', value: contact.email),
                      _DetailField(label: 'Phone', value: contact.phone),
                      for (final detail in contact.details.entries)
                        _DetailField(label: detail.key, value: detail.value),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: _deleting ? null : () => _delete(contact),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Theme.of(context).colorScheme.error,
                ),
                icon: const Icon(Icons.delete_outline),
                label: Text(_deleting ? 'Deleting…' : 'Delete contact'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _DetailField extends StatelessWidget {
  const _DetailField({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.3,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        SelectableText(value.isEmpty ? 'Not provided' : value),
      ],
    ),
  );
}
