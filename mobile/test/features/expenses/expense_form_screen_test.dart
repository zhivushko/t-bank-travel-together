import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/expenses/expenses.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestNetworkProvider implements NetworkStatusProvider {
  bool online = true;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> get isConnected async => online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

class _FakeRemote implements ExpensesRemoteDataSource {
  Expense? lastCreated;
  Expense? lastUpdated;
  String? lastUploadedFilePath;

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async => [];

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    lastCreated = expense;
    return expense.copyWith(id: 'srv-exp-1', isSynced: true);
  }

  @override
  Future<Expense> updateExpense(String expenseId, Expense expense) async {
    lastUpdated = expense;
    return expense.copyWith(id: expenseId, isSynced: true);
  }

  @override
  Future<void> deleteExpense(String expenseId) async {}

  @override
  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  }) async {
    lastUploadedFilePath = filePath;
    return const UploadedReceiptResult(
      url: 'https://cdn.example.com/receipts/check.jpg',
      fileId: 'f-1',
    );
  }

  @override
  Future<Dispute> createDispute(String expenseId, Dispute dispute) =>
      throw UnimplementedError();

  @override
  Future<Dispute> closeDispute(
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  }) =>
      throw UnimplementedError();

  @override
  Future<PlanEventRef> createPlanEvent(String tripId, PlanEventRef event) =>
      throw UnimplementedError();
}

void main() {
  const members = [
    ExpenseMember(id: 'u1', name: 'Вы'),
    ExpenseMember(id: 'u2', name: 'Алексей'),
    ExpenseMember(id: 'u3', name: 'Мария'),
  ];

  const events = [
    PlanEventRef(id: 'ev-1', title: 'Экскурсия на Роза Хутор'),
    PlanEventRef(id: 'ev-2', title: 'Ужин у моря'),
  ];

  late _TestNetworkProvider network;
  late _FakeRemote remote;
  late ExpensesRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    network = _TestNetworkProvider();
    remote = _FakeRemote();
    repo = ExpensesRepository(
      remote: remote,
      localStore: ExpensesLocalStore(prefs),
      networkStatus: network,
    );
    await repo.startAutoSync();
  });

  tearDown(() {
    repo.dispose();
    network.dispose();
  });

  testWidgets(
      'creates EQUAL expense with kopeck remainder, PlanEvent, and receipt upload',
      (tester) async {
    Expense? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<Expense>(
                    MaterialPageRoute(
                      builder: (_) => ExpenseFormScreen(
                        tripId: 'trip-1',
                        repository: repo,
                        members: members,
                        currentUserId: 'u1',
                        planEvents: events,
                        pickReceiptFile: (_) async => '/tmp/check.jpg',
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final mainScrollable = find.byType(Scrollable).first;
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '100');
    await tester.enterText(fields.at(1), 'Кофе на троих');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('33,34 ₽'),
      200,
      scrollable: mainScrollable,
    );
    expect(find.text('33,34 ₽'), findsOneWidget);
    expect(find.text('33,33 ₽'), findsNWidgets(2));

    await tester.scrollUntilVisible(
      find.text('Прикрепить фото чека'),
      -200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Прикрепить фото чека'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Выбрать из галереи'));
    await tester.pumpAndSettle();

    expect(remote.lastUploadedFilePath, '/tmp/check.jpg');
    expect(find.text('Чек загружен'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Событие плана'),
      200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Событие плана'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Экскурсия на Роза Хутор'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Добавить расход'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(remote.lastCreated?.title, 'Кофе на троих');
    expect(remote.lastCreated?.amountKopecks, 10000);
    expect(remote.lastCreated?.planEventId, 'ev-1');
    expect(
      remote.lastCreated?.receiptUrl,
      'https://cdn.example.com/receipts/check.jpg',
    );
    expect(
      remote.lastCreated?.shares.map((s) => s.amountKopecks).toList(),
      [3334, 3333, 3333],
    );
  });

  testWidgets('validates EXACT split mismatch and allows saving when matched',
      (tester) async {
    Expense? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await Navigator.of(context).push<Expense>(
                    MaterialPageRoute(
                      builder: (_) => ExpenseFormScreen(
                        tripId: 'trip-1',
                        repository: repo,
                        members: members,
                        currentUserId: 'u1',
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    final mainScrollable = find.byType(Scrollable).first;
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '1000');
    await tester.enterText(fields.at(1), 'Такси');

    await tester.scrollUntilVisible(
      find.text('Точные суммы'),
      200,
      scrollable: mainScrollable,
    );
    await tester.tap(find.text('Точные суммы'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('exact_u3')),
      200,
      scrollable: mainScrollable,
    );
    await tester.enterText(find.byKey(const ValueKey('exact_u1')), '600');
    await tester.enterText(find.byKey(const ValueKey('exact_u2')), '200');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Осталось распределить: 200 ₽'),
      200,
      scrollable: mainScrollable,
    );
    expect(find.text('Осталось распределить: 200 ₽'), findsOneWidget);

    await tester.tap(find.text('Добавить расход'));
    await tester.pumpAndSettle();
    expect(result, isNull);

    await tester.enterText(find.byKey(const ValueKey('exact_u3')), '200');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Сумма распределена полностью'),
      200,
      scrollable: mainScrollable,
    );
    expect(find.text('Сумма распределена полностью'), findsOneWidget);

    await tester.tap(find.text('Добавить расход'));
    await tester.pumpAndSettle();

    expect(result?.splitType, SplitType.exact);
    expect(
      result?.shares.map((s) => s.amountKopecks).toList(),
      [60000, 20000, 20000],
    );
  });

  testWidgets('edits existing expense and submits updated fields',
      (tester) async {
    final existing = Expense(
      id: 'exp-99',
      clientTempId: 'tmp-99',
      tripId: 'trip-1',
      title: 'Старый обед',
      amountKopecks: 50000,
      category: ExpenseCategory.food,
      payerId: 'u2',
      payerName: 'Алексей',
      splitType: SplitType.equal,
      shares: const [
        ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 25000),
        ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 25000),
      ],
      expenseDate: DateTime(2026, 5, 14),
      createdAt: DateTime(2026, 5, 14),
    );

    Expense? updated;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  updated = await Navigator.of(context).push<Expense>(
                    MaterialPageRoute(
                      builder: (_) => ExpenseFormScreen(
                        tripId: 'trip-1',
                        repository: repo,
                        members: members,
                        currentUserId: 'u1',
                        initialExpense: existing,
                      ),
                    ),
                  );
                },
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(find.text('Редактировать расход'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), 'Новый обед');
    await tester.tap(find.text('Сохранить изменения'));
    await tester.pumpAndSettle();

    expect(updated?.title, 'Новый обед');
    expect(remote.lastUpdated?.title, 'Новый обед');
  });
}
