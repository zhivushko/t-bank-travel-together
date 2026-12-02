import '../../../../l10n/app_strings.dart';

class ExpenseMember {
  const ExpenseMember({
    required this.id,
    required this.name,
    this.avatarUrl,
  });

  final String id;
  final String name;
  final String? avatarUrl;

  factory ExpenseMember.fromJson(Map<String, dynamic> json) {
    return ExpenseMember(
      id: (json['id'] ?? json['user_id'] ?? '').toString(),
      name: (json['name'] ?? json['display_name'] ?? AppStrings.memberFallback)
          .toString(),
      avatarUrl: json['avatar_url'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExpenseMember &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          name == other.name &&
          avatarUrl == other.avatarUrl;

  @override
  int get hashCode => Object.hash(id, name, avatarUrl);
}

class PlanEventRef {
  const PlanEventRef({
    this.id,
    this.clientTempId,
    required this.title,
    this.startsAt,
    this.isSynced = true,
  });

  final String? id;
  final String? clientTempId;
  final String title;
  final DateTime? startsAt;
  final bool isSynced;

  String get effectiveId => id ?? clientTempId ?? title;

  factory PlanEventRef.fromJson(Map<String, dynamic> json) {
    final rawDate = json['scheduled_at'] ?? json['starts_at'];
    return PlanEventRef(
      id: json['id']?.toString(),
      clientTempId: json['client_temp_id']?.toString(),
      title: (json['title'] ?? '').toString(),
      startsAt: rawDate != null
          ? DateTime.tryParse(rawDate.toString())?.toLocal()
          : null,
      isSynced: json['is_synced'] as bool? ?? json['id'] != null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      if (clientTempId != null) 'client_temp_id': clientTempId,
      'title': title,
      if (startsAt != null) 'starts_at': startsAt!.toIso8601String(),
      'is_synced': isSynced,
    };
  }

  PlanEventRef copyWith({
    String? id,
    String? clientTempId,
    String? title,
    DateTime? startsAt,
    bool? isSynced,
  }) {
    return PlanEventRef(
      id: id ?? this.id,
      clientTempId: clientTempId ?? this.clientTempId,
      title: title ?? this.title,
      startsAt: startsAt ?? this.startsAt,
      isSynced: isSynced ?? this.isSynced,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlanEventRef &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          clientTempId == other.clientTempId &&
          title == other.title &&
          startsAt == other.startsAt &&
          isSynced == other.isSynced;

  @override
  int get hashCode => Object.hash(id, clientTempId, title, startsAt, isSynced);
}
