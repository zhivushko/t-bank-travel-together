import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/expense.dart';
import '../domain/models/expense_member.dart';

enum OfflineOperationType {
  createPlanEvent('CREATE_PLAN_EVENT'),
  createExpense('CREATE_EXPENSE'),
  updateExpense('UPDATE_EXPENSE'),
  createDispute('CREATE_DISPUTE'),
  closeDispute('CLOSE_DISPUTE');

  const OfflineOperationType(this.apiValue);

  final String apiValue;

  static OfflineOperationType fromApi(String value) {
    for (final type in OfflineOperationType.values) {
      if (type.apiValue == value) return type;
    }
    throw ArgumentError.value(value, 'value', 'Unknown OfflineOperationType');
  }
}

class OfflineQueueItem {
  const OfflineQueueItem({
    required this.operationId,
    required this.type,
    required this.tripId,
    required this.clientTempId,
    required this.payload,
    required this.createdAt,
  });

  final String operationId;
  final OfflineOperationType type;
  final String tripId;
  final String clientTempId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  factory OfflineQueueItem.fromJson(Map<String, dynamic> json) {
    return OfflineQueueItem(
      operationId: json['operation_id'].toString(),
      type: OfflineOperationType.fromApi(json['type'].toString()),
      tripId: json['trip_id'].toString(),
      clientTempId: json['client_temp_id'].toString(),
      payload: Map<String, dynamic>.from(json['payload'] as Map),
      createdAt: DateTime.parse(json['created_at'].toString()),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'operation_id': operationId,
      'type': type.apiValue,
      'trip_id': tripId,
      'client_temp_id': clientTempId,
      'payload': payload,
      'created_at': createdAt.toIso8601String(),
    };
  }

  OfflineQueueItem copyWith({
    Map<String, dynamic>? payload,
  }) {
    return OfflineQueueItem(
      operationId: operationId,
      type: type,
      tripId: tripId,
      clientTempId: clientTempId,
      payload: payload ?? this.payload,
      createdAt: createdAt,
    );
  }
}

class ExpensesLocalStore {
  ExpensesLocalStore(this._prefs);

  final SharedPreferences _prefs;

  static const _queueKey = 'expenses_offline_queue_v1';
  static const _idMapKey = 'expenses_temp_id_map_v1';
  static String _expensesKey(String tripId) => 'expenses_cache_$tripId';
  static String _eventsKey(String tripId) => 'plan_events_cache_$tripId';

  List<Expense> loadExpenses(String tripId) {
    final raw = _prefs.getString(_expensesKey(tripId));
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(Expense.fromJson)
        .toList();
  }

  Future<void> saveExpenses(String tripId, List<Expense> expenses) async {
    final encoded = jsonEncode(expenses.map((e) => e.toJson()).toList());
    await _prefs.setString(_expensesKey(tripId), encoded);
  }

  Future<List<Expense>> upsertExpense(String tripId, Expense expense) async {
    final list = loadExpenses(tripId);
    final index = list.indexWhere(
      (item) =>
          (expense.id != null && item.id == expense.id) ||
          item.clientTempId == expense.clientTempId,
    );
    if (index >= 0) {
      list[index] = expense;
    } else {
      list.insert(0, expense);
    }
    await saveExpenses(tripId, list);
    return list;
  }

  Future<List<Expense>> removeExpense(
    String tripId, {
    String? id,
    String? clientTempId,
  }) async {
    final list = loadExpenses(tripId)
      ..removeWhere(
        (item) =>
            (id != null && item.id == id) ||
            (clientTempId != null && item.clientTempId == clientTempId),
      );
    await saveExpenses(tripId, list);
    return list;
  }

  List<PlanEventRef> loadPlanEvents(String tripId) {
    final raw = _prefs.getString(_eventsKey(tripId));
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(PlanEventRef.fromJson)
        .toList();
  }

  Future<void> savePlanEvents(String tripId, List<PlanEventRef> events) async {
    final encoded = jsonEncode(events.map((e) => e.toJson()).toList());
    await _prefs.setString(_eventsKey(tripId), encoded);
  }

  Future<List<PlanEventRef>> upsertPlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    final list = loadPlanEvents(tripId);
    final index = list.indexWhere(
      (item) =>
          (event.id != null && item.id == event.id) ||
          (event.clientTempId != null &&
              item.clientTempId == event.clientTempId),
    );
    if (index >= 0) {
      list[index] = event;
    } else {
      list.add(event);
    }
    await savePlanEvents(tripId, list);
    return list;
  }

  List<OfflineQueueItem> loadQueue() {
    final raw = _prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return [];
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(OfflineQueueItem.fromJson)
        .toList();
  }

  Future<void> saveQueue(List<OfflineQueueItem> items) async {
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await _prefs.setString(_queueKey, encoded);
  }

  Future<void> enqueue(OfflineQueueItem item) async {
    final queue = loadQueue();
    final existingIndex = queue.indexWhere(
      (q) => q.type == item.type && q.clientTempId == item.clientTempId,
    );
    if (existingIndex >= 0) {
      queue[existingIndex] = item;
    } else {
      queue.add(item);
    }
    await saveQueue(queue);
  }

  Future<void> removeQueueItem(String operationId) async {
    final queue = loadQueue()
      ..removeWhere((item) => item.operationId == operationId);
    await saveQueue(queue);
  }

  Future<void> saveTempIdMapping(String clientTempId, String serverId) async {
    final map = loadTempIdMap();
    map[clientTempId] = serverId;
    await _prefs.setString(_idMapKey, jsonEncode(map));
  }

  Map<String, String> loadTempIdMap() {
    final raw = _prefs.getString(_idMapKey);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return decoded.map((key, value) => MapEntry(key, value.toString()));
  }

  Future<List<Expense>> mergeRemoteExpenses(
    String tripId,
    List<Expense> remoteExpenses,
  ) async {
    final local = loadExpenses(tripId);
    final merged = <Expense>[];

    for (final remote in remoteExpenses) {
      if (remote.disputes.isEmpty) {
        final localMatch = local.where(
          (item) =>
              (remote.id != null && item.id == remote.id) ||
              (remote.clientTempId.isNotEmpty &&
                  item.clientTempId == remote.clientTempId),
        );
        if (localMatch.isNotEmpty && localMatch.first.disputes.isNotEmpty) {
          final preserved = localMatch.first.disputes;
          merged.add(
            remote.copyWith(
              disputes: preserved,
              isDisputed:
                  remote.isDisputed || preserved.any((d) => d.status.isOpen),
            ),
          );
          continue;
        }
      }
      merged.add(remote);
    }

    for (final localItem in local) {
      if (localItem.isSynced) continue;
      final alreadyOnServer = merged.any(
        (remote) =>
            (localItem.id != null && remote.id == localItem.id) ||
            (localItem.clientTempId.isNotEmpty &&
                remote.clientTempId == localItem.clientTempId),
      );
      if (!alreadyOnServer) {
        merged.insert(0, localItem);
      }
    }

    await saveExpenses(tripId, merged);
    return merged;
  }
}
