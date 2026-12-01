import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/expenses/data/expenses_local_store.dart';
import 'package:mobile/features/expenses/data/expenses_remote_data_source.dart';
import 'package:mobile/features/expenses/data/expenses_repository.dart';
import 'package:mobile/features/expenses/domain/models/dispute.dart';
import 'package:mobile/features/expenses/domain/models/expense.dart';
import 'package:mobile/features/expenses/domain/models/expense_category.dart';
import 'package:mobile/features/expenses/domain/models/expense_member.dart';
import 'package:mobile/features/expenses/domain/models/expense_share.dart';
import 'package:mobile/features/expenses/domain/models/split_type.dart';
import 'package:mobile/features/expenses/presentation/widgets/expenses_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestNetworkProvider implements NetworkStatusProvider {
  _TestNetworkProvider({required this.online});

  bool online;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> get isConnected async => online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

class _TestRemote implements ExpensesRemoteDataSource {
  _TestRemote(this.items);

  final List<Expense> items;

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async => items;

  @override
  Future<Expense> createExpense(String tripId, Expense expense) =>
      throw UnimplementedError();

  @override
  Future<Expense> updateExpense(String expenseId, Expense expense) =>
      throw UnimplementedError();

  @override
  Future<void> deleteExpense(String expenseId) => throw UnimplementedError();

  @override
  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  }) =>
      throw UnimplementedError();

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
  late _TestNetworkProvider network;
  late ExpensesRepository repo;

  Future<void> initRepo({
    required bool online,
    List<Expense> remoteItems = const [],
  }) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final localStore = ExpensesLocalStore(prefs);
    network = _TestNetworkProvider(online: online);
    repo = ExpensesRepository(
      remote: _TestRemote(remoteItems),
      localStore: localStore,
      networkStatus: network,
    );
    await repo.startAutoSync();
  }

  tearDown(() {
    repo.dispose();
    network.dispose();
  });

  testWidgets('displays summary, categories, dates, and disputed badge',
      (tester) async {
    final expenses = [
      Expense(
        id: 'e1',
        clientTempId: 'tmp-1',
        tripId: 'trip-1',
        title: 'Отель Бархатные сезоны',
        amountKopecks: 1200000,
        category: ExpenseCategory.housing,
        payerId: 'u1',
        payerName: 'Вы',
        planEventTitle: 'Заселение',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 600000),
          ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 600000),
        ],
        isDisputed: true,
        expenseDate: DateTime(DateTime.now().year, 5, 14),
        createdAt: DateTime(DateTime.now().year, 5, 14),
      ),
      Expense(
        id: 'e2',
        clientTempId: 'tmp-2',
        tripId: 'trip-1',
        title: 'Ужин в ресторане',
        amountKopecks: 450000,
        category: ExpenseCategory.food,
        payerId: 'u2',
        payerName: 'Алексей',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 225000),
          ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 225000),
        ],
        isDisputed: false,
        expenseDate: DateTime(DateTime.now().year, 5, 15),
        createdAt: DateTime(DateTime.now().year, 5, 15),
      ),
    ];

    await initRepo(online: true, remoteItems: expenses);

    Expense? tapped;
    var addTapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExpensesTab(
            tripId: 'trip-1',
            repository: repo,
            onExpenseTap: (e) => tapped = e,
            onAddExpenseTap: () => addTapped = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('16 500 ₽'), findsOneWidget);
    expect(find.text('Отель Бархатные сезоны'), findsOneWidget);
    expect(find.text('Ужин в ресторане'), findsOneWidget);
    expect(find.text('⚠️ Спорный расход'), findsOneWidget);
    expect(find.text('⚠️ Споров: 1'), findsOneWidget);
    expect(find.textContaining('14 мая'), findsOneWidget);
    expect(find.textContaining('15 мая'), findsOneWidget);

    await tester.tap(find.text('Еда'));
    await tester.pumpAndSettle();

    expect(find.text('Ужин в ресторане'), findsOneWidget);
    expect(find.text('Отель Бархатные сезоны'), findsNothing);

    await tester.tap(find.text('Все'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Отель Бархатные сезоны'));
    expect(tapped?.id, 'e1');

    await tester.tap(find.byIcon(Icons.add_rounded));
    expect(addTapped, isTrue);
  });

  testWidgets('shows offline banner and pending badge for unsynced expense',
      (tester) async {
    await initRepo(online: false);
    await repo.createExpense(
      'trip-1',
      Expense(
        clientTempId: 'tmp-offline-1',
        tripId: 'trip-1',
        title: 'Ски-пасс',
        amountKopecks: 300000,
        category: ExpenseCategory.tickets,
        payerId: 'u1',
        payerName: 'Вы',
        splitType: SplitType.equal,
        shares: const [
          ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 300000),
        ],
        expenseDate: DateTime(DateTime.now().year, 5, 16),
        createdAt: DateTime(DateTime.now().year, 5, 16),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExpensesTab(
            tripId: 'trip-1',
            repository: repo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ски-пасс'), findsOneWidget);
    expect(find.text('Ожидает отправки'), findsOneWidget);
    expect(find.text('Вы оффлайн • В очереди: 1'), findsOneWidget);
  });
}
