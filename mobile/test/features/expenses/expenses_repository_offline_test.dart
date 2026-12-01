import 'dart:async';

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
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNetworkStatusProvider implements NetworkStatusProvider {
  _FakeNetworkStatusProvider({required bool initialOnline})
      : _online = initialOnline;

  bool _online;
  final StreamController<bool> _controller = StreamController<bool>.broadcast();

  void setOnline(bool online) {
    _online = online;
    _controller.add(online);
  }

  @override
  Future<bool> get isConnected async => _online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() {
    _controller.close();
  }
}

class _FakeRemoteDataSource implements ExpensesRemoteDataSource {
  final List<String> callLog = [];
  int _seq = 0;

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async {
    callLog.add('fetchExpenses:$tripId');
    return [];
  }

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    _seq++;
    callLog.add(
      'createExpense:${expense.clientTempId}:event=${expense.planEventId}:receipt=${expense.receiptUrl}',
    );
    return expense.copyWith(id: 'srv-exp-$_seq', isSynced: true);
  }

  @override
  Future<Expense> updateExpense(String expenseId, Expense expense) async {
    callLog.add('updateExpense:$expenseId:${expense.title}');
    return expense.copyWith(id: expenseId, isSynced: true);
  }

  @override
  Future<void> deleteExpense(String expenseId) async {
    callLog.add('deleteExpense:$expenseId');
  }

  @override
  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  }) async {
    callLog.add('uploadReceipt:$filePath');
    return const UploadedReceiptResult(
      url: 'https://cdn.example.com/receipts/uploaded.jpg',
      fileId: 'file-1',
    );
  }

  @override
  Future<Dispute> createDispute(String expenseId, Dispute dispute) async {
    _seq++;
    callLog.add('createDispute:$expenseId:${dispute.clientTempId}');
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
    callLog.add('closeDispute:$disputeId:${status.apiValue}');
    return Dispute(
      id: disputeId,
      clientTempId: 'tmp',
      openedByUserId: 'u2',
      openedByName: 'Алексей',
      reason: 'Причина',
      status: status,
      resolutionComment: resolutionComment,
      createdAt: DateTime.utc(2026, 5, 14),
      closedAt: DateTime.utc(2026, 5, 15),
      isSynced: true,
    );
  }

  @override
  Future<PlanEventRef> createPlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    _seq++;
    callLog.add('createPlanEvent:${event.clientTempId}');
    return event.copyWith(id: 'srv-evt-$_seq', isSynced: true);
  }
}

Expense _buildDraftExpense({
  String tempId = 'tmp-exp-1',
  String? planEventClientTempId,
  String? localReceiptPath,
}) {
  return Expense(
    clientTempId: tempId,
    tripId: 'trip-1',
    title: 'Такси до отеля',
    amountKopecks: 150000,
    category: ExpenseCategory.transport,
    payerId: 'u1',
    payerName: 'Вы',
    planEventClientTempId: planEventClientTempId,
    splitType: SplitType.equal,
    shares: const [
      ExpenseShare(userId: 'u1', userName: 'Вы', amountKopecks: 75000),
      ExpenseShare(userId: 'u2', userName: 'Алексей', amountKopecks: 75000),
    ],
    localReceiptPath: localReceiptPath,
    expenseDate: DateTime.utc(2026, 5, 14),
    createdAt: DateTime.utc(2026, 5, 14),
  );
}

void main() {
  late SharedPreferences prefs;
  late ExpensesLocalStore localStore;
  late _FakeRemoteDataSource remote;
  late _FakeNetworkStatusProvider network;
  late ExpensesRepository repo;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    localStore = ExpensesLocalStore(prefs);
    remote = _FakeRemoteDataSource();
    network = _FakeNetworkStatusProvider(initialOnline: false);
    repo = ExpensesRepository(
      remote: remote,
      localStore: localStore,
      networkStatus: network,
    );
  });

  tearDown(() {
    repo.dispose();
    network.dispose();
  });

  test('queues offline expense with receipt and syncs automatically on reconnect',
      () async {
    await repo.startAutoSync();

    final created = await repo.createExpense(
      'trip-1',
      _buildDraftExpense(
        tempId: 'tmp-exp-1',
        localReceiptPath: '/local/receipt.jpg',
      ),
    );

    expect(created.isSynced, isFalse);
    expect(created.id, isNull);
    expect(repo.pendingCount, 1);
    expect(repo.getCachedExpenses('trip-1'), hasLength(1));
    expect(remote.callLog, isEmpty);

    // Restore network -> auto-sync should upload receipt first, then create expense.
    network.setOnline(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(repo.pendingCount, 0);
    expect(remote.callLog, [
      'uploadReceipt:/local/receipt.jpg',
      'createExpense:tmp-exp-1:event=null:receipt=https://cdn.example.com/receipts/uploaded.jpg',
    ]);

    final cached = repo.getCachedExpenses('trip-1');
    expect(cached.single.isSynced, isTrue);
    expect(cached.single.id, 'srv-exp-1');
  });

  test('resolves offline PlanEvent and Expense temp IDs for chained Dispute sync',
      () async {
    await repo.startAutoSync();

    final event = await repo.createPlanEvent(
      'trip-1',
      const PlanEventRef(
        clientTempId: 'tmp-evt-1',
        title: 'Трансфер',
      ),
    );
    final expense = await repo.createExpense(
      'trip-1',
      _buildDraftExpense(
        tempId: 'tmp-exp-2',
        planEventClientTempId: event.clientTempId,
      ),
    );
    final disputedExpense = await repo.openDispute(
      'trip-1',
      expense: expense,
      dispute: Dispute(
        clientTempId: 'tmp-disp-1',
        openedByUserId: 'u2',
        openedByName: 'Алексей',
        reason: 'Слишком дорого',
        createdAt: DateTime.utc(2026, 5, 14),
      ),
    );

    expect(disputedExpense.isDisputed, isTrue);
    expect(repo.pendingCount, 3);

    network.setOnline(true);
    final result = await repo.syncPendingOperations();

    expect(result.syncedCount, 3);
    expect(result.remainingCount, 0);
    expect(remote.callLog, [
      'createPlanEvent:tmp-evt-1',
      'createExpense:tmp-exp-2:event=srv-evt-1:receipt=null',
      'createDispute:srv-exp-2:tmp-disp-1',
    ]);

    final cached = repo.getCachedExpenses('trip-1').single;
    expect(cached.id, 'srv-exp-2');
    expect(cached.disputes.single.id, 'srv-disp-3');
    expect(cached.disputes.single.isSynced, isTrue);
  });

  test('updates pending createExpense in-place instead of queuing conflicting PATCH',
      () async {
    await repo.startAutoSync();

    final created = await repo.createExpense(
      'trip-1',
      _buildDraftExpense(tempId: 'tmp-exp-3'),
    );
    await repo.updateExpense(
      'trip-1',
      created.copyWith(title: 'Такси комфорт'),
    );

    expect(repo.pendingCount, 1);
    expect(repo.pendingItems.single.type, OfflineOperationType.createExpense);

    network.setOnline(true);
    await repo.syncPendingOperations();

    expect(remote.callLog, [
      'createExpense:tmp-exp-3:event=null:receipt=null',
    ]);
    expect(
      repo.getCachedExpenses('trip-1').single.title,
      'Такси комфорт',
    );
  });

  test('closes offline dispute and clears isDisputed optimistically', () async {
    await repo.startAutoSync();

    final created = await repo.createExpense(
      'trip-1',
      _buildDraftExpense(tempId: 'tmp-exp-4'),
    );
    final disputed = await repo.openDispute(
      'trip-1',
      expense: created,
      dispute: Dispute(
        clientTempId: 'tmp-disp-4',
        openedByUserId: 'u2',
        openedByName: 'Алексей',
        reason: 'Чек не тот',
        createdAt: DateTime.utc(2026, 5, 14),
      ),
    );
    final resolved = await repo.closeDispute(
      'trip-1',
      expense: disputed,
      dispute: disputed.disputes.single,
      status: DisputeStatus.resolved,
      resolutionComment: 'Проверили чек',
    );

    expect(resolved.hasActiveDispute, isFalse);
    expect(resolved.disputes.single.status, DisputeStatus.resolved);
    expect(repo.pendingCount, 3);

    network.setOnline(true);
    await repo.syncPendingOperations();

    expect(repo.pendingCount, 0);
    expect(remote.callLog, [
      'createExpense:tmp-exp-4:event=null:receipt=null',
      'createDispute:srv-exp-1:tmp-disp-4',
      'closeDispute:srv-disp-2:RESOLVED',
    ]);
  });
}
