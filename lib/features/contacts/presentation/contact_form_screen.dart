import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/failure.dart';

import '../domain/contact.dart';
import '../domain/contacts_repository.dart';
import 'contact_widgets.dart';
import 'providers.dart';

class ContactFormScreen extends ConsumerWidget {
  const ContactFormScreen({super.key, this.id});
  final String? id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contactId = id;
    if (contactId == null) return const _ContactForm();
    return ref
        .watch(contactProvider(contactId))
        .when(
          loading: () =>
              const Scaffold(body: Center(child: CircularProgressIndicator())),
          error: (error, stack) => Scaffold(
            appBar: AppBar(title: const Text('Edit contact')),
            body: MessageState(
              icon: Icons.error_outline,
              title: 'Could not load contact',
              message: errorMessage(error),
              action: TextButton(
                onPressed: () => ref.invalidate(contactProvider(contactId)),
                child: const Text('Retry'),
              ),
            ),
          ),
          data: (contact) => contact == null
              ? Scaffold(
                  appBar: AppBar(),
                  body: MessageState(
                    icon: Icons.person_off_outlined,
                    title: 'Contact not found',
                    message: 'Return to your contacts and try again.',
                    action: TextButton(
                      onPressed: () => context.go('/contacts'),
                      child: const Text('Back to contacts'),
                    ),
                  ),
                )
              : _ContactForm(key: ValueKey(contact.id), initial: contact),
        );
  }
}

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm({super.key, this.initial});
  final Contact? initial;
  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final SaveContact _saveContact;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name);
    _email = TextEditingController(text: widget.initial?.email);
    _phone = TextEditingController(text: widget.initial?.phone);
    _saveContact = SaveContact(ref.read(repositoryProvider));
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final id = await _saveContact(
        ContactDraft(name: _name.text, email: _email.text, phone: _phone.text),
        id: widget.initial?.id,
      );
      if (mounted) {
        setState(() => _saving = false);
        context.go('/contacts/$id');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        showError(context, error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(widget.initial == null ? 'New contact' : 'Edit contact'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Form(
                key: _form,
                autovalidateMode: AutovalidateMode.onUserInteraction,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.initial == null
                          ? 'A new connection\nstarts here.'
                          : 'Keep the details\nup to date.',
                      style: Theme.of(context).textTheme.headlineMedium
                          ?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.6,
                          ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Saved on your device first. Synced when you’re connected.',
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      key: const Key('name-field'),
                      controller: _name,
                      enabled: !_saving,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      validator: ContactDraft.validateName,
                      autofillHints: const [AutofillHints.name],
                      decoration: const InputDecoration(
                        labelText: 'Full name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      key: const Key('email-field'),
                      controller: _email,
                      enabled: !_saving,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      validator: ContactDraft.validateEmail,
                      autofillHints: const [AutofillHints.email],
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.mail_outline),
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextFormField(
                      key: const Key('phone-field'),
                      controller: _phone,
                      enabled: !_saving,
                      keyboardType: TextInputType.phone,
                      validator: ContactDraft.validatePhone,
                      autofillHints: const [AutofillHints.telephoneNumber],
                      onFieldSubmitted: (_) => _save(),
                      decoration: const InputDecoration(
                        labelText: 'Phone',
                        prefixIcon: Icon(Icons.phone_outlined),
                      ),
                    ),
                    const SizedBox(height: 32),
                    FilledButton.icon(
                      key: const Key('save-contact'),
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check),
                      label: Text(_saving ? 'Saving…' : 'Save contact'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
