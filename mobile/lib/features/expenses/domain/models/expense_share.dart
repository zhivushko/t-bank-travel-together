/// Single participant's monetary share of an expense, stored in kopecks.
class ExpenseShare {
  const ExpenseShare({
    required this.userId,
    required this.userName,
    required this.amountKopecks,
  });

  final String userId;
  final String userName;

  /// Share amount in integer kopecks to prevent floating-point rounding drift.
  final int amountKopecks;

  factory ExpenseShare.fromJson(Map<String, dynamic> json) {
    return ExpenseShare(
      userId: (json['user_id'] ?? json['userId'] ?? '').toString(),
      userName:
          (json['user_name'] ?? json['userName'] ?? 'Участник').toString(),
      amountKopecks: _parseKopecks(json['amount_kopecks'] ?? json['amount']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'user_name': userName,
      'amount_kopecks': amountKopecks,
    };
  }

  ExpenseShare copyWith({
    String? userId,
    String? userName,
    int? amountKopecks,
  }) {
    return ExpenseShare(
      userId: userId ?? this.userId,
      userName: userName ?? this.userName,
      amountKopecks: amountKopecks ?? this.amountKopecks,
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

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExpenseShare &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          userName == other.userName &&
          amountKopecks == other.amountKopecks;

  @override
  int get hashCode => Object.hash(userId, userName, amountKopecks);
}
