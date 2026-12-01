/// Lifecycle state of an expense dispute.
enum DisputeStatus {
  open('OPEN', 'Открыт'),
  resolved('RESOLVED', 'Урегулирован'),
  cancelled('CANCELLED', 'Отменён');

  const DisputeStatus(this.apiValue, this.label);

  /// Backend wire identifier.
  final String apiValue;

  /// Human-readable Russian label.
  final String label;

  /// Whether this dispute is still active.
  bool get isOpen => this == DisputeStatus.open;

  /// Parses a [DisputeStatus] from a backend string, defaulting to [open].
  static DisputeStatus fromApi(String? value) {
    if (value == null) return DisputeStatus.open;
    final normalized = value.trim().toUpperCase();
    for (final status in DisputeStatus.values) {
      if (status.apiValue == normalized) {
        return status;
      }
    }
    return DisputeStatus.open;
  }
}

/// Dispute opened on an expense by a trip participant.
class Dispute {
  const Dispute({
    this.id,
    required this.clientTempId,
    this.expenseId,
    this.expenseClientTempId,
    required this.openedByUserId,
    required this.openedByName,
    required this.reason,
    this.status = DisputeStatus.open,
    this.resolutionComment,
    required this.createdAt,
    this.closedAt,
    this.isSynced = true,
  });

  final String? id;
  final String clientTempId;
  final String? expenseId;
  final String? expenseClientTempId;
  final String openedByUserId;
  final String openedByName;
  final String reason;
  final DisputeStatus status;
  final String? resolutionComment;
  final DateTime createdAt;
  final DateTime? closedAt;
  final bool isSynced;

  /// Stable identifier across offline creation and server sync.
  String get effectiveId => id ?? clientTempId;

  factory Dispute.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString();
    final tempId =
        (json['client_temp_id'] ?? id ?? '').toString();
    return Dispute(
      id: id,
      clientTempId: tempId,
      expenseId: json['expense_id']?.toString(),
      expenseClientTempId: json['expense_client_temp_id']?.toString(),
      openedByUserId:
          (json['opened_by_user_id'] ?? json['author_id'] ?? '').toString(),
      openedByName:
          (json['opened_by_name'] ?? json['author_name'] ?? 'Участник')
              .toString(),
      reason: (json['reason'] ?? json['comment'] ?? '').toString(),
      status: DisputeStatus.fromApi(json['status'] as String?),
      resolutionComment: json['resolution_comment'] as String?,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
      closedAt: json['closed_at'] != null
          ? DateTime.tryParse(json['closed_at'].toString())
          : null,
      isSynced: json['is_synced'] as bool? ?? id != null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'client_temp_id': clientTempId,
      if (expenseId != null) 'expense_id': expenseId,
      if (expenseClientTempId != null)
        'expense_client_temp_id': expenseClientTempId,
      'opened_by_user_id': openedByUserId,
      'opened_by_name': openedByName,
      'reason': reason,
      'status': status.apiValue,
      if (resolutionComment != null) 'resolution_comment': resolutionComment,
      'created_at': createdAt.toIso8601String(),
      if (closedAt != null) 'closed_at': closedAt!.toIso8601String(),
      'is_synced': isSynced,
    };
  }

  /// Payload sent to `POST /expenses/{expenseId}/disputes`.
  Map<String, dynamic> toCreatePayload() {
    return {
      'client_temp_id': clientTempId,
      'opened_by_user_id': openedByUserId,
      'reason': reason,
    };
  }

  Dispute copyWith({
    String? id,
    String? clientTempId,
    String? expenseId,
    String? expenseClientTempId,
    String? openedByUserId,
    String? openedByName,
    String? reason,
    DisputeStatus? status,
    String? resolutionComment,
    DateTime? createdAt,
    DateTime? closedAt,
    bool? isSynced,
  }) {
    return Dispute(
      id: id ?? this.id,
      clientTempId: clientTempId ?? this.clientTempId,
      expenseId: expenseId ?? this.expenseId,
      expenseClientTempId: expenseClientTempId ?? this.expenseClientTempId,
      openedByUserId: openedByUserId ?? this.openedByUserId,
      openedByName: openedByName ?? this.openedByName,
      reason: reason ?? this.reason,
      status: status ?? this.status,
      resolutionComment: resolutionComment ?? this.resolutionComment,
      createdAt: createdAt ?? this.createdAt,
      closedAt: closedAt ?? this.closedAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Dispute &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          clientTempId == other.clientTempId &&
          expenseId == other.expenseId &&
          expenseClientTempId == other.expenseClientTempId &&
          openedByUserId == other.openedByUserId &&
          openedByName == other.openedByName &&
          reason == other.reason &&
          status == other.status &&
          resolutionComment == other.resolutionComment &&
          createdAt == other.createdAt &&
          closedAt == other.closedAt &&
          isSynced == other.isSynced;

  @override
  int get hashCode => Object.hash(
        id,
        clientTempId,
        expenseId,
        expenseClientTempId,
        openedByUserId,
        openedByName,
        reason,
        status,
        resolutionComment,
        createdAt,
        closedAt,
        isSynced,
      );
}
