import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import '../../../l10n/app_strings.dart';
import '../domain/models/dispute.dart';
import '../domain/models/expense.dart';
import '../domain/models/expense_member.dart';
import '../domain/utils/temp_id_generator.dart';
import 'expenses_local_store.dart';
import 'expenses_remote_data_source.dart';

abstract class NetworkStatusProvider {
  Future<bool> get isConnected;
  Stream<bool> get onConnectivityChanged;
}

class ConnectivityNetworkStatusProvider implements NetworkStatusProvider {
  ConnectivityNetworkStatusProvider([Connectivity? connectivity])
      : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> get isConnected async {
    final results = await _connectivity.checkConnectivity();
    return _hasConnection(results);
  }

  @override
  Stream<bool> get onConnectivityChanged =>
      _connectivity.onConnectivityChanged.map(_hasConnection).distinct();

  static bool _hasConnection(List<ConnectivityResult> results) {
    return results.any((result) => result != ConnectivityResult.none);
  }
}

class SyncResult {
  const SyncResult({
    required this.syncedCount,
    required this.remainingCount,
    this.lastError,
  });

  final int syncedCount;
  final int remainingCount;
  final String? lastError;
}

class ExpensesRepository extends ChangeNotifier {
  ExpensesRepository({
    required this.remote,
    required this.localStore,
    NetworkStatusProvider? networkStatus,
  }) : _networkStatus = networkStatus ?? ConnectivityNetworkStatusProvider() {
    _pendingCount = localStore.loadQueue().length;
  }

  final ExpensesRemoteDataSource remote;
  final ExpensesLocalStore localStore;
  final NetworkStatusProvider _networkStatus;

  StreamSubscription<bool>? _connectivitySub;
  Future<SyncResult>? _inFlightSync;
  bool _isOnline = true;
  bool _isSyncing = false;
  int _pendingCount = 0;
  String? _lastSyncError;

  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  int get pendingCount => _pendingCount;
  String? get lastSyncError => _lastSyncError;

  List<OfflineQueueItem> get pendingItems => localStore.loadQueue();

  Future<void> startAutoSync() async {
    _isOnline = await _networkStatus.isConnected;
    _pendingCount = localStore.loadQueue().length;
    notifyListeners();

    await _connectivitySub?.cancel();
    _connectivitySub = _networkStatus.onConnectivityChanged.listen((online) {
      final regained = !_isOnline && online;
      _isOnline = online;
      notifyListeners();
      if (regained || (online && _pendingCount > 0)) {
        unawaited(syncPendingOperations());
      }
    });

    if (_isOnline && _pendingCount > 0) {
      await syncPendingOperations();
    }
  }

  @override
  void dispose() {
    unawaited(_connectivitySub?.cancel());
    super.dispose();
  }

  Future<List<Expense>> getExpenses(
    String tripId, {
    bool forceRefresh = true,
  }) async {
    final cached = localStore.loadExpenses(tripId);
    if (!forceRefresh) {
      return cached;
    }

    final online = await _networkStatus.isConnected;
    _isOnline = online;
    if (!online) {
      notifyListeners();
      return cached;
    }

    try {
      if (localStore.loadQueue().isNotEmpty) {
        await syncPendingOperations();
      }
      final remoteList = await remote.fetchExpenses(tripId);
      final merged = await localStore.mergeRemoteExpenses(tripId, remoteList);
      notifyListeners();
      return merged;
    } on ExpensesApiException catch (e) {
      if (e.isRetryableOffline) {
        _isOnline = false;
        notifyListeners();
        return cached;
      }
      rethrow;
    }
  }

  List<Expense> getCachedExpenses(String tripId) =>
      localStore.loadExpenses(tripId);

  List<PlanEventRef> getCachedPlanEvents(String tripId) =>
      localStore.loadPlanEvents(tripId);

  Future<Expense?> getExpenseDetail(String tripId, String expenseId) async {
    if (!await _networkStatus.isConnected) return null;
    try {
      final detail = await remote.fetchExpenseDetail(tripId, expenseId);
      await localStore.upsertExpense(tripId, detail);
      notifyListeners();
      return detail;
    } on ExpensesApiException catch (e) {
      if (e.isRetryableOffline) return null;
      rethrow;
    }
  }

  Future<Expense> createExpense(String tripId, Expense draft) async {
    final clientTempId = draft.clientTempId.isNotEmpty
        ? draft.clientTempId
        : TempIdGenerator.generate(prefix: 'exp');
    final optimistic = draft.copyWith(
      clientTempId: clientTempId,
      tripId: tripId,
      isSynced: false,
    );

    await localStore.upsertExpense(tripId, optimistic);
    notifyListeners();

    if (!await _networkStatus.isConnected) {
      _isOnline = false;
      await _enqueueExpenseCreate(tripId, optimistic);
      return optimistic;
    }

    try {
      final synced = await _sendCreateExpense(tripId, optimistic);
      await localStore.upsertExpense(tripId, synced);
      notifyListeners();
      return synced;
    } on ExpensesApiException catch (e) {
      if (!e.isRetryableOffline) rethrow;
      _isOnline = false;
      await _enqueueExpenseCreate(tripId, optimistic);
      return optimistic;
    }
  }

  Future<Expense> updateExpense(String tripId, Expense updated) async {
    final optimistic = updated.copyWith(isSynced: false);
    await localStore.upsertExpense(tripId, optimistic);
    notifyListeners();

    final serverId =
        optimistic.id ?? localStore.loadTempIdMap()[optimistic.clientTempId];

    if (serverId == null) {
      await _enqueueExpenseCreate(tripId, optimistic);
      return optimistic;
    }

    if (!await _networkStatus.isConnected) {
      _isOnline = false;
      await _enqueueExpenseUpdate(tripId, optimistic.copyWith(id: serverId));
      return optimistic;
    }

    try {
      final synced = await _sendUpdateExpense(optimistic.copyWith(id: serverId));
      await localStore.upsertExpense(tripId, synced);
      notifyListeners();
      return synced;
    } on ExpensesApiException catch (e) {
      if (!e.isRetryableOffline) rethrow;
      _isOnline = false;
      await _enqueueExpenseUpdate(tripId, optimistic.copyWith(id: serverId));
      return optimistic;
    }
  }

  Future<Expense> openDispute(
    String tripId, {
    required Expense expense,
    required Dispute dispute,
  }) async {
    final disputeTempId = dispute.clientTempId.isNotEmpty
        ? dispute.clientTempId
        : TempIdGenerator.generate(prefix: 'disp');
    final optimisticDispute = dispute.copyWith(
      clientTempId: disputeTempId,
      expenseId: expense.id,
      expenseClientTempId: expense.clientTempId,
      isSynced: false,
    );

    final optimisticExpense = expense.copyWith(
      isDisputed: true,
      disputes: [...expense.disputes, optimisticDispute],
    );
    await localStore.upsertExpense(tripId, optimisticExpense);
    notifyListeners();

    final resolvedExpenseId =
        expense.id ?? localStore.loadTempIdMap()[expense.clientTempId];

    if (resolvedExpenseId == null || !await _networkStatus.isConnected) {
      _isOnline = resolvedExpenseId == null ? _isOnline : false;
      await _enqueueCreateDispute(tripId, optimisticDispute);
      return optimisticExpense;
    }

    try {
      final syncedDispute = await remote.createDispute(
        tripId,
        resolvedExpenseId,
        optimisticDispute,
      );
      if (syncedDispute.id != null) {
        await localStore.saveTempIdMapping(
          optimisticDispute.clientTempId,
          syncedDispute.id!,
        );
      }
      final updatedExpense = _replaceDisputeInExpense(
        optimisticExpense,
        syncedDispute.copyWith(isSynced: true),
      );
      await localStore.upsertExpense(tripId, updatedExpense);
      notifyListeners();
      return updatedExpense;
    } on ExpensesApiException catch (e) {
      if (!e.isRetryableOffline) rethrow;
      _isOnline = false;
      await _enqueueCreateDispute(tripId, optimisticDispute);
      return optimisticExpense;
    }
  }

  Future<Expense> closeDispute(
    String tripId, {
    required Expense expense,
    required Dispute dispute,
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    if (status != DisputeStatus.resolved &&
        status != DisputeStatus.cancelled) {
      throw ArgumentError.value(
        status,
        'status',
        'Closing a dispute requires RESOLVED or CANCELLED',
      );
    }

    final closedLocal = dispute.copyWith(
      status: status,
      resolutionComment: resolutionComment,
      closedAt: DateTime.now(),
      isSynced: false,
    );
    final optimisticExpense = _replaceDisputeInExpense(expense, closedLocal);
    await localStore.upsertExpense(tripId, optimisticExpense);
    notifyListeners();

    final resolvedDisputeId =
        dispute.id ?? localStore.loadTempIdMap()[dispute.clientTempId];
    final resolvedExpenseId =
        expense.id ?? localStore.loadTempIdMap()[expense.clientTempId];

    if (resolvedDisputeId == null ||
        resolvedExpenseId == null ||
        !await _networkStatus.isConnected) {
      _isOnline =
          (resolvedDisputeId == null || resolvedExpenseId == null)
              ? _isOnline
              : false;
      await _enqueueCloseDispute(
        tripId,
        dispute: closedLocal,
        status: status,
        resolutionComment: resolutionComment,
      );
      return optimisticExpense;
    }

    try {
      final synced = await remote.closeDispute(
        tripId,
        resolvedExpenseId,
        resolvedDisputeId,
        status: status,
        resolutionComment: resolutionComment,
      );
      final updatedExpense = _replaceDisputeInExpense(
        optimisticExpense,
        synced.copyWith(isSynced: true),
      );
      await localStore.upsertExpense(tripId, updatedExpense);
      notifyListeners();
      return updatedExpense;
    } on ExpensesApiException catch (e) {
      if (!e.isRetryableOffline) rethrow;
      _isOnline = false;
      await _enqueueCloseDispute(
        tripId,
        dispute: closedLocal,
        status: status,
        resolutionComment: resolutionComment,
      );
      return optimisticExpense;
    }
  }

  Future<PlanEventRef> createPlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    final tempId = (event.clientTempId != null && event.clientTempId!.isNotEmpty)
        ? event.clientTempId!
        : TempIdGenerator.generate(prefix: 'evt');
    final optimistic = event.copyWith(clientTempId: tempId, isSynced: false);
    await localStore.upsertPlanEvent(tripId, optimistic);
    notifyListeners();

    if (!await _networkStatus.isConnected) {
      _isOnline = false;
      await _enqueueCreatePlanEvent(tripId, optimistic);
      return optimistic;
    }

    try {
      final synced = await remote.createPlanEvent(tripId, optimistic);
      if (synced.id != null) {
        await localStore.saveTempIdMapping(tempId, synced.id!);
      }
      await localStore.upsertPlanEvent(tripId, synced);
      notifyListeners();
      return synced;
    } on ExpensesApiException catch (e) {
      if (!e.isRetryableOffline) rethrow;
      _isOnline = false;
      await _enqueueCreatePlanEvent(tripId, optimistic);
      return optimistic;
    }
  }

  Future<SyncResult> syncPendingOperations() {
    final inFlight = _inFlightSync;
    if (inFlight != null) {
      return inFlight;
    }
    final future = _runSync();
    _inFlightSync = future;
    future.whenComplete(() {
      if (identical(_inFlightSync, future)) {
        _inFlightSync = null;
      }
    });
    return future;
  }

  Future<SyncResult> _runSync() async {
    _isSyncing = true;
    _lastSyncError = null;
    notifyListeners();

    var syncedCount = 0;
    try {
      if (!await _networkStatus.isConnected) {
        _isOnline = false;
        _pendingCount = localStore.loadQueue().length;
        return SyncResult(syncedCount: 0, remainingCount: _pendingCount);
      }

      _isOnline = true;
      final queue = localStore.loadQueue();
      for (final item in queue) {
        try {
          await _processQueueItem(item);
          await localStore.removeQueueItem(item.operationId);
          syncedCount++;
        } on ExpensesApiException catch (e) {
          _lastSyncError = e.message;
          if (e.isRetryableOffline) {
            _isOnline = false;
            break;
          }
          await localStore.removeQueueItem(item.operationId);
        }
      }
    } finally {
      _isSyncing = false;
      _pendingCount = localStore.loadQueue().length;
      notifyListeners();
    }

    return SyncResult(
      syncedCount: syncedCount,
      remainingCount: _pendingCount,
      lastError: _lastSyncError,
    );
  }

  Future<void> _processQueueItem(OfflineQueueItem item) async {
    final idMap = localStore.loadTempIdMap();

    switch (item.type) {
      case OfflineOperationType.createPlanEvent:
        final event = PlanEventRef.fromJson(item.payload);
        final synced = await remote.createPlanEvent(item.tripId, event);
        if (synced.id != null && event.clientTempId != null) {
          await localStore.saveTempIdMapping(event.clientTempId!, synced.id!);
        }
        await localStore.upsertPlanEvent(item.tripId, synced);

      case OfflineOperationType.createExpense:
        var expense = Expense.fromJson(item.payload);
        final resolvedEventId = expense.planEventId ??
            (expense.planEventClientTempId != null
                ? idMap[expense.planEventClientTempId!]
                : null);
        if (resolvedEventId != null && expense.planEventId == null) {
          expense = expense.copyWith(planEventId: resolvedEventId);
        }
        final synced = await _sendCreateExpense(item.tripId, expense);
        await localStore.upsertExpense(item.tripId, synced);

      case OfflineOperationType.updateExpense:
        var expense = Expense.fromJson(item.payload);
        final resolvedId = expense.id ?? idMap[expense.clientTempId];
        if (resolvedId == null) {
          throw const ExpensesApiException(
            message: AppStrings.missingServerExpenseIdError,
            statusCode: 400,
          );
        }
        expense = expense.copyWith(id: resolvedId);
        final synced = await _sendUpdateExpense(expense);
        await localStore.upsertExpense(item.tripId, synced);

      case OfflineOperationType.createDispute:
        final dispute = Dispute.fromJson(item.payload);
        final resolvedExpenseId = dispute.expenseId ??
            (dispute.expenseClientTempId != null
                ? idMap[dispute.expenseClientTempId!]
                : null);
        if (resolvedExpenseId == null) {
          throw const ExpensesApiException(
            message: AppStrings.waitingParentExpenseSync,
            isNetworkError: true,
          );
        }
        final synced = await remote.createDispute(
          item.tripId,
          resolvedExpenseId,
          dispute,
        );
        if (synced.id != null) {
          await localStore.saveTempIdMapping(
            dispute.clientTempId,
            synced.id!,
          );
        }
        await _updateCachedExpenseDispute(item.tripId, resolvedExpenseId, synced);

      case OfflineOperationType.closeDispute:
        final dispute = Dispute.fromJson(item.payload);
        final status =
            DisputeStatus.fromApi(item.payload['target_status'] as String?);
        final comment = item.payload['resolution_comment'] as String?;
        final resolvedDisputeId = dispute.id ?? idMap[dispute.clientTempId];
        final resolvedExpenseId = dispute.expenseId ??
            (dispute.expenseClientTempId != null
                ? idMap[dispute.expenseClientTempId!]
                : null);
        if (resolvedDisputeId == null || resolvedExpenseId == null) {
          throw const ExpensesApiException(
            message: AppStrings.waitingDisputeSync,
            isNetworkError: true,
          );
        }
        final synced = await remote.closeDispute(
          item.tripId,
          resolvedExpenseId,
          resolvedDisputeId,
          status: status,
          resolutionComment: comment,
        );
        await _updateCachedExpenseDispute(
          item.tripId,
          resolvedExpenseId,
          synced,
        );
    }
  }

  Future<Expense> _sendCreateExpense(String tripId, Expense expense) async {
    var ready = await _uploadPendingReceiptIfNeeded(expense);
    final created = await remote.createExpense(tripId, ready);
    if (created.id != null) {
      await localStore.saveTempIdMapping(ready.clientTempId, created.id!);
    }
    return created.copyWith(
      localReceiptPath: ready.localReceiptPath,
      isSynced: true,
    );
  }

  Future<Expense> _sendUpdateExpense(Expense expense) async {
    var ready = await _uploadPendingReceiptIfNeeded(expense);
    final updated = await remote.updateExpense(ready.tripId, ready.id!, ready);
    return updated.copyWith(
      localReceiptPath: ready.localReceiptPath,
      isSynced: true,
    );
  }

  Future<Expense> _uploadPendingReceiptIfNeeded(Expense expense) async {
    if (expense.receiptUrl != null && expense.receiptUrl!.isNotEmpty) {
      return expense;
    }
    final localPath = expense.localReceiptPath;
    if (localPath == null || localPath.isEmpty) {
      return expense;
    }
    final uploaded = await remote.uploadReceipt(filePath: localPath);
    return expense.copyWith(receiptUrl: uploaded.url);
  }

  Future<void> _enqueueExpenseCreate(String tripId, Expense expense) async {
    await _enqueue(
      OfflineQueueItem(
        operationId: TempIdGenerator.generate(prefix: 'op'),
        type: OfflineOperationType.createExpense,
        tripId: tripId,
        clientTempId: expense.clientTempId,
        payload: expense.toJson(),
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _enqueueExpenseUpdate(String tripId, Expense expense) async {
    await _enqueue(
      OfflineQueueItem(
        operationId: TempIdGenerator.generate(prefix: 'op'),
        type: OfflineOperationType.updateExpense,
        tripId: tripId,
        clientTempId: expense.clientTempId,
        payload: expense.toJson(),
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _enqueueCreateDispute(String tripId, Dispute dispute) async {
    await _enqueue(
      OfflineQueueItem(
        operationId: TempIdGenerator.generate(prefix: 'op'),
        type: OfflineOperationType.createDispute,
        tripId: tripId,
        clientTempId: dispute.clientTempId,
        payload: dispute.toJson(),
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _enqueueCloseDispute(
    String tripId, {
    required Dispute dispute,
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    final payload = dispute.toJson()
      ..['target_status'] = status.apiValue
      ..['resolution_comment'] = resolutionComment;
    await _enqueue(
      OfflineQueueItem(
        operationId: TempIdGenerator.generate(prefix: 'op'),
        type: OfflineOperationType.closeDispute,
        tripId: tripId,
        clientTempId: dispute.clientTempId,
        payload: payload,
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _enqueueCreatePlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    await _enqueue(
      OfflineQueueItem(
        operationId: TempIdGenerator.generate(prefix: 'op'),
        type: OfflineOperationType.createPlanEvent,
        tripId: tripId,
        clientTempId: event.clientTempId ?? event.effectiveId,
        payload: event.toJson(),
        createdAt: DateTime.now(),
      ),
    );
  }

  Future<void> _enqueue(OfflineQueueItem item) async {
    await localStore.enqueue(item);
    _pendingCount = localStore.loadQueue().length;
    notifyListeners();
  }

  Future<void> _updateCachedExpenseDispute(
    String tripId,
    String expenseId,
    Dispute syncedDispute,
  ) async {
    final expenses = localStore.loadExpenses(tripId);
    final index = expenses.indexWhere(
      (e) =>
          e.id == expenseId ||
          e.clientTempId == syncedDispute.expenseClientTempId,
    );
    if (index < 0) return;
    final updated = _replaceDisputeInExpense(
      expenses[index],
      syncedDispute.copyWith(isSynced: true),
    );
    await localStore.upsertExpense(tripId, updated);
  }

  Expense _replaceDisputeInExpense(Expense expense, Dispute target) {
    final nextDisputes = List<Dispute>.from(expense.disputes);
    final idx = nextDisputes.indexWhere(
      (d) =>
          (target.id != null && d.id == target.id) ||
          d.clientTempId == target.clientTempId,
    );
    if (idx >= 0) {
      nextDisputes[idx] = target;
    } else {
      nextDisputes.add(target);
    }
    final hasOpen = nextDisputes.any((d) => d.status.isOpen);
    return expense.copyWith(
      disputes: nextDisputes,
      isDisputed: hasOpen,
    );
  }
}
