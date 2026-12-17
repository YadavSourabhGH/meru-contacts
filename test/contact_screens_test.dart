import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:meru_contacts/core/failure.dart';
import 'package:meru_contacts/features/contacts/domain/contact.dart';
import 'package:meru_contacts/features/contacts/domain/contacts_repository.dart';
import 'package:meru_contacts/features/contacts/presentation/contact_form_screen.dart';
import 'package:meru_contacts/features/contacts/presentation/contacts_screen.dart';
import 'package:meru_contacts/features/contacts/presentation/providers.dart';
import 'package:meru_contacts/main.dart';
import 'package:mocktail/mocktail.dart';

import 'support/fixtures.dart';

class MockRepository extends Mock implements ContactsRepository {}

void main() {
  setUpAll(() => registerFallbackValue(draft));
  late MockRepository repository;
  setUp(() {
    repository = MockRepository();
    when(() => repository.watchContacts(any()))
        .thenAnswer((_) => Stream.value([]));
    when(() => repository.loadNextPage()).thenAnswer((_) async {});
    when(() => repository.refresh()).thenAnswer((_) async {});
    when(() => repository.getFeedState()).thenAnswer(
      (_) async => const FeedState(nextOffset: 1, total: 1, initialized: true),
    );
  });

  Future<void> form(WidgetTester tester, {double scale = 1}) async {
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(path: '/new', builder: (_, state) => const ContactFormScreen()),
        GoRoute(
          path: '/contacts/:id',
          builder: (_, state) => Text('Saved ${state.pathParameters['id']}'),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repository)],
        child: MaterialApp.router(
          theme: meruTheme(Brightness.light),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> fillForm(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('name-field')), draft.name);
    await tester.enterText(find.byKey(const Key('email-field')), draft.email);
    await tester.enterText(find.byKey(const Key('phone-field')), draft.phone);
    await tester.ensureVisible(find.byKey(const Key('save-contact')));
  }

  testWidgets(
    'form displays inline validation and rejects invalid submissions',
    (tester) async {
      await form(tester);
      await tester.ensureVisible(find.byKey(const Key('save-contact')));
      await tester.tap(find.byKey(const Key('save-contact')));
      await tester.pump();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(
        find.text('Enter a phone number with 7–15 digits'),
        findsOneWidget,
      );
      verifyNever(() => repository.save(any(), id: any(named: 'id')));
    },
  );

  testWidgets(
    'double-tapping Save commits once and navigates after local success',
    (tester) async {
      final pending = Completer<String>();
      when(() => repository.save(any(), id: any(named: 'id')))
          .thenAnswer((_) => pending.future);
      await form(tester);
      await fillForm(tester);
      await tester.tap(find.byKey(const Key('save-contact')));
      await tester.tap(find.byKey(const Key('save-contact')));
      await tester.pump();
      verify(() => repository.save(any(), id: null)).called(1);
      expect(find.text('Saving…'), findsOneWidget);
      pending.complete('new-id');
      await tester.pumpAndSettle();
      expect(find.text('Saved new-id'), findsOneWidget);
    },
  );

  testWidgets('failed local save keeps entered values available for retry', (
    tester,
  ) async {
    when(() => repository.save(any(), id: any(named: 'id')))
        .thenThrow(const AppFailure('Device storage unavailable'));
    await form(tester);
    await fillForm(tester);
    await tester.tap(find.byKey(const Key('save-contact')));
    await tester.pumpAndSettle();
    expect(find.text('Device storage unavailable'), findsOneWidget);
    expect(find.text(draft.name), findsOneWidget);
    expect(find.text('Save contact'), findsOneWidget);
  });

  testWidgets(
    'form remains scrollable on a small screen with 200 percent text',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await form(tester, scale: 2);
      await tester.ensureVisible(find.byKey(const Key('save-contact')));
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('save-contact')).hitTestable(),
        findsOneWidget,
      );
    },
  );

  Future<void> list(WidgetTester tester, {double scale = 1}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repository),
          onlineProvider.overrideWith((ref) => Stream.value(false)),
          summaryProvider.overrideWith(
            (ref) => Stream.value(const SyncSummary()),
          ),
          syncCoordinatorProvider.overrideWith((ref) async {}),
          syncErrorProvider.overrideWith((ref) => const Stream.empty()),
        ],
        child: MaterialApp(
          theme: meruTheme(Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const ContactsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('first offline launch has a useful empty state and Add action', (
    tester,
  ) async {
    await list(tester);
    expect(find.text('Your offline address book'), findsOneWidget);
    expect(find.text('New contact'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('search debounces input and switches to the newest query', (
    tester,
  ) async {
    await list(tester);
    final field = find.byType(TextField);
    await tester.enterText(field, 'a');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(field, 'asha');
    await tester.pump(const Duration(milliseconds: 349));
    verifyNever(() => repository.watchContacts('a'));
    verifyNever(() => repository.watchContacts('asha'));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    verify(() => repository.watchContacts('asha')).called(1);
    expect(find.text('No saved contacts match'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('long Unicode contacts and landscape scaling do not overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(568, 320);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    when(() => repository.watchContacts(any())).thenAnswer(
      (_) => Stream.value([
        Contact(
          id: 'long',
          name: '山田 Émilie ${'A very long name ' * 12}',
          email: 'someone@example.com',
          phone: '',
          status: SyncStatus.pending,
        ),
      ]),
    );
    await list(tester, scale: 2);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
