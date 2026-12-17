import '../../contacts/domain/contact.dart';
import '../../../core/failure.dart';

enum MutationKind { create, update, delete }

class PendingMutation {
  const PendingMutation({
    required this.id,
    required this.contact,
    required this.kind,
    required this.attempts,
  });
  final String id;
  final Contact contact;
  final MutationKind kind;
  final int attempts;
}

abstract interface class SyncGateway {
  Future<void> recoverInterrupted();
  Future<PendingMutation?> claimNext(DateTime now);
  Future<void> send(PendingMutation mutation);
  Future<void> acknowledge(PendingMutation mutation);
  Future<void> fail(
    PendingMutation mutation,
    AppFailure failure, {
    required DateTime nextAttemptAt,
    required bool exhausted,
  });
  Future<DateTime?> nextRetryAt();
}
