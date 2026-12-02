class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.tripId,
    this.targetType,
    this.targetId,
    this.isRead = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String? tripId;
  final String? targetType;
  final String? targetId;
  final bool isRead;
  final DateTime createdAt;

  bool get hasDeepLink =>
      (targetType != null &&
          targetType!.isNotEmpty &&
          targetId != null &&
          targetId!.isNotEmpty) ||
      (tripId != null && tripId!.isNotEmpty);

  static String _titleForType(String type) {
    switch (type.toUpperCase()) {
      case 'EXPENSE_ADDED':
        return 'Новый расход';
      case 'EXPENSE_DISPUTED':
        return 'Спор по расходу';
      case 'DISPUTE_RESOLVED':
        return 'Спор закрыт';
      case 'TRANSFER_MARKED':
        return 'Входящий перевод';
      case 'TRANSFER_CONFIRMED':
        return 'Перевод подтверждён';
      case 'TRANSFER_REJECTED':
        return 'Перевод отклонён';
      case 'TRANSFER_REMINDER':
        return 'Напоминание о долге';
      case 'TRIP_INVITE':
        return 'Приглашение в поездку';
      default:
        return 'Уведомление';
    }
  }

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final type = (json['type'] ?? 'GENERAL').toString();
    final rawTitle = json['title']?.toString().trim();
    return AppNotification(
      id: (json['id'] ?? '').toString(),
      title: (rawTitle != null && rawTitle.isNotEmpty)
          ? rawTitle
          : _titleForType(type),
      body: (json['text'] ?? json['body'] ?? json['message'] ?? '').toString(),
      type: type,
      tripId: json['trip_id']?.toString(),
      targetType: json['target_type']?.toString(),
      targetId: json['target_id']?.toString(),
      isRead: json['is_read'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'type': type,
      if (tripId != null) 'trip_id': tripId,
      if (targetType != null) 'target_type': targetType,
      if (targetId != null) 'target_id': targetId,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
    };
  }

  AppNotification copyWith({
    String? id,
    String? title,
    String? body,
    String? type,
    String? tripId,
    String? targetType,
    String? targetId,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return AppNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      body: body ?? this.body,
      type: type ?? this.type,
      tripId: tripId ?? this.tripId,
      targetType: targetType ?? this.targetType,
      targetId: targetId ?? this.targetId,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppNotification &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          title == other.title &&
          body == other.body &&
          type == other.type &&
          tripId == other.tripId &&
          targetType == other.targetType &&
          targetId == other.targetId &&
          isRead == other.isRead &&
          createdAt == other.createdAt;

  @override
  int get hashCode => Object.hash(
        id,
        title,
        body,
        type,
        tripId,
        targetType,
        targetId,
        isRead,
        createdAt,
      );
}
