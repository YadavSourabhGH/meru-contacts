import 'package:equatable/equatable.dart';

enum SyncStatus { synced, pending, syncing, failed }

class Contact extends Equatable {
  Contact({
    required this.id,
    required this.name,
    required this.email,
    required this.phone,
    this.remoteId,
    this.avatar = '',
    Map<String, String> details = const {},
    this.isLocal = false,
    this.deleted = false,
    this.revision = 0,
    this.protected = false,
    this.status = SyncStatus.synced,
  }) : details = Map.unmodifiable(details);

  final String id;
  final int? remoteId;
  final String name;
  final String email;
  final String phone;
  final String avatar;
  final Map<String, String> details;
  final bool isLocal;
  final bool deleted;
  final int revision;
  // Core editable fields are retained even after the mock API acknowledges them.
  final bool protected;
  final SyncStatus status;

  String get displayName => name.trim().isEmpty ? 'Unnamed contact' : name;

  Contact copyWith({
    String? name,
    String? email,
    String? phone,
    String? avatar,
    Map<String, String>? details,
    bool? deleted,
    int? revision,
    bool? protected,
    SyncStatus? status,
  }) => Contact(
    id: id,
    remoteId: remoteId,
    name: name ?? this.name,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    avatar: avatar ?? this.avatar,
    details: details ?? this.details,
    isLocal: isLocal,
    deleted: deleted ?? this.deleted,
    revision: revision ?? this.revision,
    protected: protected ?? this.protected,
    status: status ?? this.status,
  );

  @override
  List<Object?> get props => [
    id,
    remoteId,
    name,
    email,
    phone,
    avatar,
    details,
    isLocal,
    deleted,
    revision,
    protected,
    status,
  ];
}

class ContactDraft {
  const ContactDraft({
    required this.name,
    required this.email,
    required this.phone,
  });
  final String name;
  final String email;
  final String phone;

  static String? validateName(String? value) =>
      value == null || value.trim().isEmpty ? 'Enter a name' : null;

  static String? validateEmail(String? value) =>
      value == null ||
          !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value.trim())
      ? 'Enter a valid email address'
      : null;

  static String? validatePhone(String? value) {
    final text = value?.trim() ?? '';
    final digits = text.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^\+?[0-9 ()\-\.]+$').hasMatch(text) ||
        digits.length < 7 ||
        digits.length > 15) {
      return 'Enter a phone number with 7–15 digits';
    }
    return null;
  }

  bool get isValid =>
      validateName(name) == null &&
      validateEmail(email) == null &&
      validatePhone(phone) == null;
}

class FeedState extends Equatable {
  const FeedState({
    this.nextOffset = 0,
    this.total = 0,
    this.initialized = false,
  });
  final int nextOffset;
  final int total;
  final bool initialized;
  bool get hasMore => !initialized || nextOffset < total;
  @override
  List<Object?> get props => [nextOffset, total, initialized];
}

class SyncSummary {
  const SyncSummary({this.pending = 0, this.failed = 0});
  final int pending;
  final int failed;
}
