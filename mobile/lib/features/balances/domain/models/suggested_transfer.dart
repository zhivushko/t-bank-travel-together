import '../../../../l10n/app_strings.dart';
import '../utils/balance_formatter.dart';

class SuggestedTransfer {
  const SuggestedTransfer({
    required this.fromUserId,
    required this.fromUserName,
    required this.toUserId,
    required this.toUserName,
    required this.amountKopecks,
    this.lastRemindedAt,
  });

  final String fromUserId;
  final String fromUserName;
  final String toUserId;
  final String toUserName;
  final int amountKopecks;
  final DateTime? lastRemindedAt;

  String get uniqueKey => '${fromUserId}_$toUserId';

  factory SuggestedTransfer.fromJson(Map<String, dynamic> json) {
    final fromUser = json['from_user'] is Map<String, dynamic>
        ? json['from_user'] as Map<String, dynamic>
        : null;
    final toUser = json['to_user'] is Map<String, dynamic>
        ? json['to_user'] as Map<String, dynamic>
        : null;
    return SuggestedTransfer(
      fromUserId: (fromUser?['id'] ?? json['from_user_id'] ?? '').toString(),
      fromUserName:
          (fromUser?['name'] ??
                  json['from_user_name'] ??
                  json['from_name'] ??
                  AppStrings.memberFallback)
              .toString(),
      toUserId: (toUser?['id'] ?? json['to_user_id'] ?? '').toString(),
      toUserName:
          (toUser?['name'] ??
                  json['to_user_name'] ??
                  json['to_name'] ??
                  AppStrings.memberFallback)
              .toString(),
      amountKopecks: parseMoneyKopecks(
        json['amount_kopecks'] ?? json['amount'],
      ),
      lastRemindedAt: json['last_reminded_at'] != null
          ? DateTime.tryParse(json['last_reminded_at'].toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'from_user_id': fromUserId,
      'from_user_name': fromUserName,
      'to_user_id': toUserId,
      'to_user_name': toUserName,
      'amount_kopecks': amountKopecks,
      if (lastRemindedAt != null)
        'last_reminded_at': lastRemindedAt!.toIso8601String(),
    };
  }

  SuggestedTransfer copyWith({
    String? fromUserId,
    String? fromUserName,
    String? toUserId,
    String? toUserName,
    int? amountKopecks,
    DateTime? lastRemindedAt,
  }) {
    return SuggestedTransfer(
      fromUserId: fromUserId ?? this.fromUserId,
      fromUserName: fromUserName ?? this.fromUserName,
      toUserId: toUserId ?? this.toUserId,
      toUserName: toUserName ?? this.toUserName,
      amountKopecks: amountKopecks ?? this.amountKopecks,
      lastRemindedAt: lastRemindedAt ?? this.lastRemindedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SuggestedTransfer &&
          runtimeType == other.runtimeType &&
          fromUserId == other.fromUserId &&
          fromUserName == other.fromUserName &&
          toUserId == other.toUserId &&
          toUserName == other.toUserName &&
          amountKopecks == other.amountKopecks &&
          lastRemindedAt == other.lastRemindedAt;

  @override
  int get hashCode => Object.hash(
        fromUserId,
        fromUserName,
        toUserId,
        toUserName,
        amountKopecks,
        lastRemindedAt,
      );
}
