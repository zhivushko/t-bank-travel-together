/// Lightweight representation of a trip participant used for payers and shares.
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
      name: (json['name'] ?? json['display_name'] ?? 'Участник').toString(),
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

/// Lightweight reference to a trip [PlanEvent] that an expense can link to.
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

  /// Stable identifier for UI selection before server sync assigns [id].
  String get effectiveId => id ?? clientTempId ?? title;

  factory PlanEventRef.fromJson(Map<String, dynamic> json) {
    return PlanEventRef(
      id: json['id']?.toString(),
      clientTempId: json['client_temp_id']?.toString(),
      title: (json['title'] ?? '').toString(),
      startsAt: json['starts_at'] != null
          ? DateTime.tryParse(json['starts_at'].toString())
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
  int get hashCode =>
      Object.hash(id, clientTempId, title, startsAt, isSynced);
}
