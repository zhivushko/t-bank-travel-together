import '../../../../l10n/app_strings.dart';
import '../utils/balance_formatter.dart';

class MemberBalance {
  const MemberBalance({
    required this.userId,
    required this.name,
    this.avatarUrl,
    required this.paidKopecks,
    required this.owedKopecks,
    required this.netBalanceKopecks,
  });

  final String userId;
  final String name;
  final String? avatarUrl;
  final int paidKopecks;
  final int owedKopecks;
  final int netBalanceKopecks;

  bool get isCreditor => netBalanceKopecks > 0;
  bool get isDebtor => netBalanceKopecks < 0;
  bool get isSettled => netBalanceKopecks == 0;

  factory MemberBalance.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map<String, dynamic>
        ? json['user'] as Map<String, dynamic>
        : null;
    final paid = parseMoneyKopecks(
      json['paid_amount'] ??
          json['paid_kopecks'] ??
          json['paid'] ??
          json['total_paid'],
    );
    final owed = parseMoneyKopecks(
      json['share_amount'] ??
          json['owed_kopecks'] ??
          json['owed'] ??
          json['total_owed'],
    );
    final rawNet = json['net_balance_kopecks'] ?? json['net_balance'];
    final net = rawNet != null ? parseMoneyKopecks(rawNet) : (paid - owed);

    return MemberBalance(
      userId: (user?['id'] ?? json['user_id'] ?? json['id'] ?? '').toString(),
      name:
          (user?['name'] ??
                  json['name'] ??
                  json['display_name'] ??
                  AppStrings.memberFallback)
              .toString(),
      avatarUrl: (user?['avatar_url'] ?? json['avatar_url']) as String?,
      paidKopecks: paid,
      owedKopecks: owed,
      netBalanceKopecks: net,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'name': name,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      'paid_kopecks': paidKopecks,
      'owed_kopecks': owedKopecks,
      'net_balance_kopecks': netBalanceKopecks,
    };
  }

  MemberBalance copyWith({
    String? userId,
    String? name,
    String? avatarUrl,
    int? paidKopecks,
    int? owedKopecks,
    int? netBalanceKopecks,
  }) {
    return MemberBalance(
      userId: userId ?? this.userId,
      name: name ?? this.name,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      paidKopecks: paidKopecks ?? this.paidKopecks,
      owedKopecks: owedKopecks ?? this.owedKopecks,
      netBalanceKopecks: netBalanceKopecks ?? this.netBalanceKopecks,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MemberBalance &&
          runtimeType == other.runtimeType &&
          userId == other.userId &&
          name == other.name &&
          avatarUrl == other.avatarUrl &&
          paidKopecks == other.paidKopecks &&
          owedKopecks == other.owedKopecks &&
          netBalanceKopecks == other.netBalanceKopecks;

  @override
  int get hashCode => Object.hash(
        userId,
        name,
        avatarUrl,
        paidKopecks,
        owedKopecks,
        netBalanceKopecks,
      );
}
