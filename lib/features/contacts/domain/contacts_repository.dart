import '../../../core/failure.dart';
import 'contact.dart';

abstract interface class ContactsRepository {
  Stream<List<Contact>> watchContacts([String query = '']);
  Stream<Contact?> watchContact(String id);
  Stream<SyncSummary> watchSyncSummary();
  Future<FeedState> getFeedState();
  Future<void> loadNextPage();
  Future<void> refresh();
  Future<void> enrichDetails(String id);
  Future<String> save(ContactDraft draft, {String? id});
  Future<void> deleteContact(String id);
  Future<void> retryFailed();
}

// The domain owns validation and submission deduplication. The repository owns
// the atomic local write, rather than exposing database operations to widgets.
class SaveContact {
  SaveContact(this.repository);
  final ContactsRepository repository;
  Future<String>? _inFlight;

  Future<String> call(ContactDraft draft, {String? id}) {
    if (!draft.isValid) {
      return Future.error(const AppFailure('Check the highlighted fields.'));
    }
    return _inFlight ??= _save(draft, id);
  }

  Future<String> _save(ContactDraft draft, String? id) async {
    try {
      return await repository.save(draft, id: id);
    } finally {
      _inFlight = null;
    }
  }
}

class DeleteContact {
  const DeleteContact(this.repository);
  final ContactsRepository repository;
  Future<void> call(String id) => repository.deleteContact(id);
}
