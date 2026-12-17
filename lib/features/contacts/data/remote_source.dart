import 'package:dio/dio.dart';

import '../../../core/failure.dart';
import '../../sync/domain/sync_gateway.dart';
import 'contact_dto.dart';

abstract interface class RemoteSource {
  Future<ContactsPage> fetchPage({required int skip, required int limit});
  Future<ContactDto> fetchDetail(int id);
  Future<void> mutate(PendingMutation mutation);
}

class DummyJsonSource implements RemoteSource {
  DummyJsonSource(this.dio);
  final Dio dio;

  static Dio createClient() => Dio(
    BaseOptions(
      baseUrl: 'https://dummyjson.com',
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );

  Future<T> _guard<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      final retryable =
          code == null || code == 408 || code == 429 || code >= 500;
      final retryHeader = error.response?.headers.value('retry-after');
      final seconds = int.tryParse(retryHeader ?? '');
      throw AppFailure(
        code == 404
            ? 'This remote contact is no longer available.'
            : retryable
            ? 'Unable to reach the service. Your saved changes are safe.'
            : 'The service rejected this change. Review the contact and retry.',
        retryable: retryable,
        retryAfter: seconds == null ? null : Duration(seconds: seconds),
      );
    } on FormatException {
      throw const AppFailure('The service returned an invalid response.');
    } on TypeError {
      throw const AppFailure('The service returned an unexpected response.');
    }
  }

  @override
  Future<ContactsPage> fetchPage({required int skip, required int limit}) =>
      _guard(() async {
        final response = await dio.get<Map<String, dynamic>>(
          '/users',
          queryParameters: {'limit': limit, 'skip': skip},
        );
        final data = response.data!;
        final users = (data['users'] as List)
            .map((user) => ContactDto(Map<String, dynamic>.from(user as Map)))
            .toList(growable: false);
        return ContactsPage(
          users,
          total: (data['total'] as num).toInt(),
          skip: (data['skip'] as num).toInt(),
        );
      });

  @override
  Future<ContactDto> fetchDetail(int id) => _guard(
    () async =>
        ContactDto((await dio.get<Map<String, dynamic>>('/users/$id')).data!),
  );

  @override
  Future<void> mutate(PendingMutation mutation) => _guard(() async {
    final contact = mutation.contact;
    // Fake-created resources never exist server-side. Re-POST edited snapshots;
    // a later local delete needs no HTTP call. Never trust simulated response IDs.
    if (contact.isLocal) {
      if (mutation.kind != MutationKind.delete) {
        await dio.post<dynamic>(
          '/users/add',
          data: ContactDto.mutationPayload(contact),
        );
      }
    } else if (mutation.kind == MutationKind.delete) {
      await dio.delete<dynamic>('/users/${contact.remoteId}');
    } else {
      await dio.put<dynamic>(
        '/users/${contact.remoteId}',
        data: ContactDto.mutationPayload(contact),
      );
    }
  });
}
