/// In-app notification with optional deep-link target (`targetType` + `targetId`).
class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.targetType,
    this.targetId,
    this.isRead = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String? targetType;
  final String? targetId;
  final bool isRead;
  final DateTime createdAt;

  bool get hasDeepLink =>
      targetType != null &&
      targetType!.isNotEmpty &&
      targetId != null &&
      targetId!.isNotEmpty;

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    return AppNotification(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Уведомление').toString(),
      body: (json['body'] ?? json['message'] ?? '').toString(),
      type: (json['type'] ?? 'GENERAL').toString(),
      targetType: json['target_type']?.toString(),
      targetId: json['target_id']?.toString(),
      isRead: json['is_read'] as bool? ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'body': body,
      'type': type,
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
        targetType,
        targetId,
        isRead,
        createdAt,
      );
}
