import '../../../../l10n/app_strings.dart';
import '../utils/balance_formatter.dart';

enum TransferBank {
  tbank('TBANK', AppStrings.bankTbank),
  sber('SBER', AppStrings.bankSber),
  gpb('GPB', AppStrings.bankGpb);

  const TransferBank(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static TransferBank fromApi(String? value) {
    if (value == null) return TransferBank.tbank;
    final normalized = value.trim().toUpperCase();
    for (final bank in TransferBank.values) {
      if (bank.apiValue == normalized) return bank;
    }
    return TransferBank.tbank;
  }
}

enum TransferStatus {
  pending('PENDING', AppStrings.transferPending),
  markedPaid('MARKED_PAID', AppStrings.transferMarkedPaid),
  confirmed('CONFIRMED', AppStrings.transferConfirmed),
  rejected('REJECTED', AppStrings.transferRejected);

  const TransferStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get isMarkedPaid => this == TransferStatus.markedPaid;
  bool get isConfirmed => this == TransferStatus.confirmed;
  bool get isRejected => this == TransferStatus.rejected;

  static TransferStatus fromApi(String? value) {
    if (value == null) return TransferStatus.pending;
    final normalized = value.trim().toUpperCase();
    for (final status in TransferStatus.values) {
      if (status.apiValue == normalized) return status;
    }
    return TransferStatus.pending;
  }
}

class SettlementTransfer {
  const SettlementTransfer({
    required this.id,
    required this.tripId,
    required this.fromUserId,
    required this.fromUserName,
    required this.toUserId,
    required this.toUserName,
    required this.amountKopecks,
    required this.bank,
    this.comment,
    this.sticker = '✈️',
    this.status = TransferStatus.markedPaid,
    required this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String tripId;
  final String fromUserId;
  final String fromUserName;
  final String toUserId;
  final String toUserName;
  final int amountKopecks;
  final TransferBank bank;
  final String? comment;
  final String sticker;
  final TransferStatus status;
  final DateTime createdAt;
  final DateTime? updatedAt;

  factory SettlementTransfer.fromJson(Map<String, dynamic> json) {
    final fromUser = json['from_user'] is Map<String, dynamic>
        ? json['from_user'] as Map<String, dynamic>
        : null;
    final toUser = json['to_user'] is Map<String, dynamic>
        ? json['to_user'] as Map<String, dynamic>
        : null;
    final updatedRaw = json['confirmed_at'] ?? json['updated_at'];
    return SettlementTransfer(
      id: (json['id'] ?? '').toString(),
      tripId: (json['trip_id'] ?? '').toString(),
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
      bank: TransferBank.fromApi((json['bank_hint'] ?? json['bank']) as String?),
      comment: json['comment'] as String?,
      sticker: (json['sticker'] as String?)?.isNotEmpty == true
          ? json['sticker'] as String
          : '✈️',
      status: TransferStatus.fromApi(json['status'] as String?),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
      updatedAt: updatedRaw != null
          ? DateTime.tryParse(updatedRaw.toString())?.toLocal()
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'trip_id': tripId,
      'from_user_id': fromUserId,
      'from_user_name': fromUserName,
      'to_user_id': toUserId,
      'to_user_name': toUserName,
      'amount_kopecks': amountKopecks,
      'bank': bank.apiValue,
      if (comment != null) 'comment': comment,
      'sticker': sticker,
      'status': status.apiValue,
      'created_at': createdAt.toIso8601String(),
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
    };
  }

  SettlementTransfer copyWith({
    String? id,
    String? tripId,
    String? fromUserId,
    String? fromUserName,
    String? toUserId,
    String? toUserName,
    int? amountKopecks,
    TransferBank? bank,
    String? comment,
    String? sticker,
    TransferStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return SettlementTransfer(
      id: id ?? this.id,
      tripId: tripId ?? this.tripId,
      fromUserId: fromUserId ?? this.fromUserId,
      fromUserName: fromUserName ?? this.fromUserName,
      toUserId: toUserId ?? this.toUserId,
      toUserName: toUserName ?? this.toUserName,
      amountKopecks: amountKopecks ?? this.amountKopecks,
      bank: bank ?? this.bank,
      comment: comment ?? this.comment,
      sticker: sticker ?? this.sticker,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SettlementTransfer &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          tripId == other.tripId &&
          fromUserId == other.fromUserId &&
          fromUserName == other.fromUserName &&
          toUserId == other.toUserId &&
          toUserName == other.toUserName &&
          amountKopecks == other.amountKopecks &&
          bank == other.bank &&
          comment == other.comment &&
          sticker == other.sticker &&
          status == other.status &&
          createdAt == other.createdAt &&
          updatedAt == other.updatedAt;

  @override
  int get hashCode => Object.hash(
        id,
        tripId,
        fromUserId,
        fromUserName,
        toUserId,
        toUserName,
        amountKopecks,
        bank,
        comment,
        sticker,
        status,
        createdAt,
        updatedAt,
      );
}
