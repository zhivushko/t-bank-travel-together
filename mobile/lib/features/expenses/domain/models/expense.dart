import '../../../../l10n/app_strings.dart';
import 'dispute.dart';
import 'expense_category.dart';
import 'expense_share.dart';
import 'split_type.dart';

class Expense {
  const Expense({
    this.id,
    required this.clientTempId,
    required this.tripId,
    required this.title,
    required this.amountKopecks,
    required this.category,
    required this.payerId,
    required this.payerName,
    this.planEventId,
    this.planEventClientTempId,
    this.planEventTitle,
    required this.splitType,
    required this.shares,
    this.receiptUrl,
    this.localReceiptPath,
    this.isDisputed = false,
    this.disputes = const [],
    required this.expenseDate,
    required this.createdAt,
    this.isSynced = true,
  });

  final String? id;
  final String clientTempId;
  final String tripId;
  final String title;
  final int amountKopecks;
  final ExpenseCategory category;
  final String payerId;
  final String payerName;
  final String? planEventId;
  final String? planEventClientTempId;
  final String? planEventTitle;
  final SplitType splitType;
  final List<ExpenseShare> shares;
  final String? receiptUrl;
  final String? localReceiptPath;
  final bool isDisputed;
  final List<Dispute> disputes;
  final DateTime expenseDate;
  final DateTime createdAt;
  final bool isSynced;

  String get effectiveId => id ?? clientTempId;

  bool get hasActiveDispute =>
      isDisputed || disputes.any((dispute) => dispute.status.isOpen);

  bool get hasReceipt =>
      (receiptUrl != null && receiptUrl!.isNotEmpty) ||
      (localReceiptPath != null && localReceiptPath!.isNotEmpty);

  factory Expense.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    final tempId = (json['client_temp_id'] ?? id ?? '').toString();
    final rawShares = json['shares'] as List<dynamic>? ?? const [];
    final rawDisputes = json['disputes'] as List<dynamic>? ?? const [];
    final disputes = rawDisputes
        .whereType<Map<String, dynamic>>()
        .map(Dispute.fromJson)
        .toList();
    final serverDisputed = json['is_disputed'] as bool? ?? false;
    final paidBy = json['paid_by'] is Map<String, dynamic>
        ? json['paid_by'] as Map<String, dynamic>
        : null;

    return Expense(
      id: id,
      clientTempId: tempId,
      tripId: (json['trip_id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      amountKopecks: _parseKopecks(json['amount_kopecks'] ?? json['amount']),
      category: ExpenseCategory.fromApi(json['category'] as String?),
      payerId: (paidBy?['id'] ?? json['payer_id'] ?? '').toString(),
      payerName:
          (paidBy?['name'] ?? json['payer_name'] ?? AppStrings.memberFallback)
              .toString(),
      planEventId: json['plan_event_id']?.toString(),
      planEventClientTempId: json['plan_event_client_temp_id']?.toString(),
      planEventTitle: json['plan_event_title'] as String?,
      splitType: SplitType.fromApi(json['split_type'] as String?),
      shares: rawShares
          .whereType<Map<String, dynamic>>()
          .map(ExpenseShare.fromJson)
          .toList(),
      receiptUrl: json['receipt_url'] as String?,
      localReceiptPath: json['local_receipt_path'] as String?,
      isDisputed:
          serverDisputed || disputes.any((dispute) => dispute.status.isOpen),
      disputes: disputes,
      expenseDate: json['expense_date'] != null
          ? DateTime.tryParse(json['expense_date'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      isSynced: json['is_synced'] as bool? ?? id != null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'client_temp_id': clientTempId,
      'trip_id': tripId,
      'title': title,
      'amount_kopecks': amountKopecks,
      'category': category.apiValue,
      'payer_id': payerId,
      'payer_name': payerName,
      if (planEventId != null) 'plan_event_id': planEventId,
      if (planEventClientTempId != null)
        'plan_event_client_temp_id': planEventClientTempId,
      if (planEventTitle != null) 'plan_event_title': planEventTitle,
      'split_type': splitType.apiValue,
      'shares': shares.map((share) => share.toJson()).toList(),
      if (receiptUrl != null) 'receipt_url': receiptUrl,
      if (localReceiptPath != null) 'local_receipt_path': localReceiptPath,
      'is_disputed': hasActiveDispute,
      'disputes': disputes.map((dispute) => dispute.toJson()).toList(),
      'expense_date': expenseDate.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
      'is_synced': isSynced,
    };
  }

  Map<String, dynamic> toCreatePayload() {
    return {
      if (_isUuid(clientTempId)) 'client_temp_id': clientTempId,
      'title': title,
      'amount': amountKopecks,
      'category': category.serverApiValue,
      'paid_by_user_id': payerId,
      if (planEventId != null) 'plan_event_id': planEventId,
      'split_type': splitType.apiValue,
      'shares': shares
          .map(
            (share) => {
              'user_id': share.userId,
              'amount': share.amountKopecks,
            },
          )
          .toList(),
      if (receiptUrl != null) 'receipt_url': receiptUrl,
      'expense_date': expenseDate.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toUpdatePayload() {
    return {
      'title': title,
      'amount': amountKopecks,
      'category': category.serverApiValue,
      'paid_by_user_id': payerId,
      if (planEventId != null) 'plan_event_id': planEventId,
      'split_type': splitType.apiValue,
      'shares': shares
          .map(
            (share) => {
              'user_id': share.userId,
              'amount': share.amountKopecks,
            },
          )
          .toList(),
      if (receiptUrl != null) 'receipt_url': receiptUrl,
      'expense_date': expenseDate.toUtc().toIso8601String(),
    };
  }

  static bool _isUuid(String value) => RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value);

  Expense copyWith({
    String? id,
    String? clientTempId,
    String? tripId,
    String? title,
    int? amountKopecks,
    ExpenseCategory? category,
    String? payerId,
    String? payerName,
    String? planEventId,
    bool clearPlanEvent = false,
    String? planEventClientTempId,
    String? planEventTitle,
    SplitType? splitType,
    List<ExpenseShare>? shares,
    String? receiptUrl,
    bool clearReceiptUrl = false,
    String? localReceiptPath,
    bool clearLocalReceiptPath = false,
    bool? isDisputed,
    List<Dispute>? disputes,
    DateTime? expenseDate,
    DateTime? createdAt,
    bool? isSynced,
  }) {
    return Expense(
      id: id ?? this.id,
      clientTempId: clientTempId ?? this.clientTempId,
      tripId: tripId ?? this.tripId,
      title: title ?? this.title,
      amountKopecks: amountKopecks ?? this.amountKopecks,
      category: category ?? this.category,
      payerId: payerId ?? this.payerId,
      payerName: payerName ?? this.payerName,
      planEventId: clearPlanEvent ? null : (planEventId ?? this.planEventId),
      planEventClientTempId: clearPlanEvent
          ? null
          : (planEventClientTempId ?? this.planEventClientTempId),
      planEventTitle: clearPlanEvent
          ? null
          : (planEventTitle ?? this.planEventTitle),
      splitType: splitType ?? this.splitType,
      shares: shares ?? this.shares,
      receiptUrl: clearReceiptUrl ? null : (receiptUrl ?? this.receiptUrl),
      localReceiptPath: clearLocalReceiptPath
          ? null
          : (localReceiptPath ?? this.localReceiptPath),
      isDisputed: isDisputed ?? this.isDisputed,
      disputes: disputes ?? this.disputes,
      expenseDate: expenseDate ?? this.expenseDate,
      createdAt: createdAt ?? this.createdAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  static int _parseKopecks(dynamic raw) {
    if (raw is int) return raw;
    if (raw is double) return (raw * 100).round();
    if (raw is String) {
      final asInt = int.tryParse(raw);
      if (asInt != null) return asInt;
      final asDouble = double.tryParse(raw.replaceAll(',', '.'));
      if (asDouble != null) return (asDouble * 100).round();
    }
    return 0;
  }
}
