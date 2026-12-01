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
import 'package:mobile/features/expenses/presentation/screens/expense_detail_screen.dart';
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
  int _seq = 0;

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async => [];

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
  Future<Dispute> createDispute(String expenseId, Dispute dispute) async {
    _seq++;
    return dispute.copyWith(
      id: 'srv-disp-$_seq',
      expenseId: expenseId,
      isSynced: true,
    );
  }

  @override
  Future<Dispute> closeDispute(
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    return Dispute(
      id: disputeId,
      clientTempId: 'tmp-d',
      expenseId: 'e1',
      openedByUserId: 'u1',
      openedByName: 'Вы',
      reason: 'Причина',
      status: status,
      resolutionComment: resolutionComment,
      createdAt: DateTime(2026, 5, 14, 10),
      closedAt: DateTime(2026, 5, 14, 12),
      isSynced: true,
    );
  }

  @override
  Future<PlanEventRef> createPlanEvent(String tripId, PlanEventRef event) =>
      throw UnimplementedError();
}

void main() {
  late _TestNetworkProvider network;
  late ExpensesRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    network = _TestNetworkProvider();
    repo = ExpensesRepository(
      remote: _FakeRemote(),
      localStore: ExpensesLocalStore(prefs),
      networkStatus: network,
    );
    await repo.startAutoSync();
  });

  tearDown(() {
    repo.dispose();
    network.dispose();
  });

  Expense sampleExpense() {
    return Expense(
      id: 'e1',
      clientTempId: 'tmp-e1',
      tripId: 'trip-1',
      title: 'Ски-пасс',
      amountKopecks: 1200000,
      category: ExpenseCategory.tickets,
      payerId: 'u1',
      payerName: 'Вы',
      planEventTitle: 'Подъёмник',
      splitType: SplitType.equal,
      shares: const [
        ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 600000),
        ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 600000),
      ],
      expenseDate: DateTime(2026, 5, 14),
      createdAt: DateTime(2026, 5, 14),
    );
  }

  testWidgets('displays shares, opens dispute, and closes as RESOLVED',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseDetailScreen(
          tripId: 'trip-1',
          initialExpense: sampleExpense(),
          repository: repo,
          currentUserId: 'u2',
          currentUserName: 'Алексей',
        ),
      ),
    );

    expect(find.text('12 000 ₽'), findsOneWidget);
    expect(find.text('Доли участников'), findsOneWidget);
    expect(find.text('6 000 ₽'), findsNWidgets(2));
    expect(find.text('Чек не прикреплён'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Споры (0)'), 200);
    expect(find.text('Споры (0)'), findsOneWidget);

    await tester.tap(find.text('Оспорить расход'));
    await tester.pumpAndSettle();

    expect(find.text('Оспорить расход'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField),
      'Тариф был дешевле по групповой скидке',
    );
    await tester.tap(find.text('Открыть спор'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Споры (1)'), -200);
    expect(find.text('Споры (1)'), findsOneWidget);
    expect(find.text('Открыт'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Спорный расход'),
      -200,
    );
    expect(find.textContaining('Спорный расход'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Урегулировать'), 200);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Урегулировать'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Скорректировали сумму',
    );
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Урегулировать'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Урегулирован'), findsOneWidget);
    expect(find.textContaining('Спорный расход'), findsNothing);
  });

  testWidgets('closes open dispute as CANCELLED', (tester) async {
    final disputed = sampleExpense().copyWith(
      isDisputed: true,
      disputes: [
        Dispute(
          id: 'd-1',
          clientTempId: 'tmp-d-1',
          expenseId: 'e1',
          openedByUserId: 'u2',
          openedByName: 'Алексей',
          reason: 'Ошибочно открыл спор',
          status: DisputeStatus.open,
          createdAt: DateTime(2026, 5, 14),
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ExpenseDetailScreen(
          tripId: 'trip-1',
          initialExpense: disputed,
          repository: repo,
          currentUserId: 'u2',
          currentUserName: 'Алексей',
        ),
      ),
    );

    await tester.scrollUntilVisible(find.text('Отменить'), 200);
    await tester.drag(find.byType(ListView), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отменить'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Отменить спор'));
    await tester.pumpAndSettle();

    expect(find.text('Отменён'), findsOneWidget);
    expect(find.textContaining('Спорный расход'), findsNothing);
  });
}
