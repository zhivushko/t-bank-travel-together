import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile/features/auth/api_client.dart';
import 'package:mobile/features/auth/auth.dart';
import 'package:mobile/features/trips/trip_screen.dart';
import 'package:mobile/features/trips/trips_repository.dart';
import 'package:mobile/travel_app.dart';
import 'package:mobile/theme/travel_theme.dart';

class _TripApi extends ApiClient {
  _TripApi() : super('https://example.test/api/v1');

  var completed = false;
  final events = <Json>[];
  final expense = <String, dynamic>{
    'id': 'expense',
    'title': 'Билет',
    'amount': 12500,
    'paid_by': {'id': 'payer'},
    'plan_event_id': null,
  };

  Json get trip => {
    'id': 'trip',
    'title': 'Сочи',
    'invite_code': 'SOCHI26',
    'status': completed ? 'COMPLETED' : 'ACTIVE',
    'total_spent': 12500,
    'my_balance': 0,
    'can_complete': !completed,
    'members': [
      {
        'user': {'id': 'organizer', 'name': 'Анна'},
        'role': 'ORGANIZER',
        'status': 'ACTIVE',
      },
    ],
  };

  @override
  Future<Json> request(String method, String path, {Json? body}) async {
    switch ((method, path)) {
      case ('POST', '/auth/login'):
        expect(body, {'phone': '+79991234567', 'name': 'Анна'});
        return {
          'access_token': 'test-token',
          'user': {'id': 'organizer', 'name': 'Анна'},
        };
      case ('GET', '/users/me'):
        expect(token, 'test-token');
        return {'id': 'organizer', 'name': 'Анна'};
      case ('GET', '/trips/trip'):
        return trip;
      case ('POST', '/trips/trip/complete'):
        completed = true;
        return trip;
      case ('GET', '/trips/trip/plan-events/'):
        return {'items': List<Json>.of(events)};
      case ('POST', '/trips/trip/plan-events/'):
        final event = {'id': 'event', ...body!};
        events.add(event);
        return event;
      case ('PATCH', '/trips/trip/plan-events/event'):
        events.single.addAll(body!);
        return events.single;
      case ('DELETE', '/trips/trip/plan-events/event'):
        events.clear();
        expense['plan_event_id'] = null;
        return {};
      case ('GET', '/trips/trip/expenses/'):
        return {
          'items': [Json.of(expense)],
        };
      case ('PATCH', '/trips/trip/expenses/expense'):
        expense.addAll(body!);
        return expense;
      default:
        throw StateError('Unexpected request: $method $path');
    }
  }
}

void main() {
  testWidgets('Показывает вход и проверяет телефон и имя', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await tester.pumpWidget(const TravelApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Войти'));
    await tester.pumpAndSettle();
    expect(find.text('Введите номер в формате +7XXXXXXXXXX'), findsOneWidget);
    expect(find.text('Введите имя'), findsOneWidget);
  });

  test(
    'Сохраняет JWT, восстанавливает сессию и удаляет токен при выходе',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final api = _TripApi();
      addTearDown(api.close);

      final auth = AuthRepository(api);
      expect((await auth.login('+79991234567', 'Анна')).id, 'organizer');
      api.token = null;
      expect((await AuthRepository(api).restore())?.name, 'Анна');
      await auth.logout();
      expect(api.token, isNull);
      expect(await auth.restore(), isNull);
    },
  );

  test('Принимает код и доверенную ссылку-приглашение', () {
    expect(inviteCodeFrom(' sochi26 '), 'SOCHI26');
    expect(inviteCodeFrom('t-travel.app/join/SOCHI26'), 'SOCHI26');
    expect(inviteCodeFrom('https://other.example/join/SOCHI26'), isNull);
  });

  testWidgets(
    'Участник видит связанные расходы и может привязать только свои',
    (tester) async {
      final api = _TripApi();
      addTearDown(api.close);
      api.events.addAll([
        {'id': 'event', 'title': 'Поезд'},
        {'id': 'hotel', 'title': 'Отель'},
      ]);
      api.expense['plan_event_id'] = 'event';

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTravelTheme(),
          home: TripScreen(
            repository: TripsRepository(api),
            tripId: 'trip',
            user: const Traveller('member', 'Иван'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('План поездки'));
      await tester.pumpAndSettle();
      expect(find.text('Билет'), findsOneWidget);
      expect(find.text('Привязать расход'), findsNothing);

      api.expense['paid_by'] = {'id': 'member'};
      final plan = find.byType(RefreshIndicator);
      final refresh = tester.widget<RefreshIndicator>(plan).onRefresh();
      await tester.pumpAndSettle();
      await refresh;
      expect(find.text('Привязать расход'), findsOneWidget);
    },
  );

  testWidgets('Удаляет событие после подтверждения', (tester) async {
    final api = _TripApi();
    addTearDown(api.close);
    api.events.add({'id': 'event', 'title': 'Поезд'});
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTravelTheme(),
        home: TripScreen(
          repository: TripsRepository(api),
          tripId: 'trip',
          user: const Traveller('organizer', 'Анна'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('План поездки'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();
    expect(api.events, isEmpty);
    expect(find.text('В плане пока нет событий'), findsOneWidget);
  });

  testWidgets(
    'Создаёт событие, привязывает расход и закрывает редактирование',
    (tester) async {
      final api = _TripApi();
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTravelTheme(),
          home: TripScreen(
            repository: TripsRepository(api),
            tripId: 'trip',
            user: const Traveller('organizer', 'Анна'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('План поездки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Добавить событие'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Поезд');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(
        api.events.single['client_temp_id'],
        matches(
          RegExp(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        ),
      );
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Редактировать'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Поезд в Сочи');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(api.events.single['title'], 'Поезд в Сочи');

      await tester.tap(find.text('Привязать расход'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Билет · 125 ₽'));
      await tester.pumpAndSettle();
      expect(api.expense['plan_event_id'], 'event');
      expect(find.text('Билет'), findsOneWidget);

      await tester.tap(find.text('Обзор'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Завершить поездку'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Завершить'));
      await tester.pumpAndSettle();
      expect(find.text('Итоги поездки'), findsOneWidget);
      expect(find.text('Всего потрачено'), findsOneWidget);

      await tester.tap(find.text('План поездки'));
      await tester.pumpAndSettle();
      expect(find.text('Поезд в Сочи'), findsOneWidget);
      expect(find.text('Билет'), findsOneWidget);
      expect(find.text('Добавить событие'), findsNothing);
      expect(find.byType(PopupMenuButton<String>), findsNothing);
    },
  );
}
