import 'package:flutter/material.dart';

import '../../../core/failure.dart';

import '../domain/contact.dart';

class ContactAvatar extends StatelessWidget {
  const ContactAvatar(this.contact, {super.key, this.radius = 25});
  final Contact contact;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final parts = contact.displayName.split(RegExp(r'\s+'));
    final initials = parts
        .take(2)
        .map((s) => s.characters.first)
        .join()
        .toUpperCase();
    final fallback = Center(
      child: Text(
        initials,
        style: TextStyle(
          color: colors.primary,
          fontWeight: FontWeight.w700,
          fontSize: radius * .55,
        ),
      ),
    );
    return SizedBox(
      width: radius * 2,
      height: radius * 2,
      child: ClipOval(
        child: ColoredBox(
          color: colors.primaryContainer,
          child: contact.avatar.isEmpty
              ? fallback
              : Image.network(
                  contact.avatar,
                  fit: BoxFit.cover,
                  excludeFromSemantics: true,
                  errorBuilder: (_, error, stack) => fallback,
                ),
        ),
      ),
    );
  }
}

class SyncBadge extends StatelessWidget {
  const SyncBadge(this.status, {super.key});
  final SyncStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, label, color) = switch (status) {
      SyncStatus.synced => (
        Icons.check_circle_outline,
        'Synced',
        scheme.secondary,
      ),
      SyncStatus.pending => (
        Icons.schedule_outlined,
        'Pending',
        scheme.tertiary,
      ),
      SyncStatus.syncing => (Icons.sync, 'Syncing', scheme.primary),
      SyncStatus.failed => (Icons.error_outline, 'Failed', scheme.error),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class MessageState extends StatelessWidget {
  const MessageState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 20),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (action != null) ...[const SizedBox(height: 20), action!],
        ],
      ),
    ),
  );
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(errorMessage(error))));
}
