import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../l10n/app_strings.dart';
import '../../expenses/domain/utils/temp_id_generator.dart';
import '../domain/models/member_balance.dart';
import '../domain/models/settlement_transfer.dart';
import '../domain/models/suggested_transfer.dart';

class BalancesApiException implements Exception {
  const BalancesApiException({
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() =>
      'BalancesApiException(statusCode: $statusCode, isNetworkError: $isNetworkError, message: $message)';
}

class BalancesSummary {
  const BalancesSummary({
    required this.memberBalances,
    required this.suggestedTransfers,
    required this.transfers,
  });

  const BalancesSummary.empty()
      : memberBalances = const [],
        suggestedTransfers = const [],
        transfers = const [];

  final List<MemberBalance> memberBalances;
  final List<SuggestedTransfer> suggestedTransfers;
  final List<SettlementTransfer> transfers;

  BalancesSummary copyWith({
    List<MemberBalance>? memberBalances,
    List<SuggestedTransfer>? suggestedTransfers,
    List<SettlementTransfer>? transfers,
  }) {
    return BalancesSummary(
      memberBalances: memberBalances ?? this.memberBalances,
      suggestedTransfers: suggestedTransfers ?? this.suggestedTransfers,
      transfers: transfers ?? this.transfers,
    );
  }
}

abstract class BalancesRemoteDataSource {
  Future<BalancesSummary> fetchBalances(String tripId);

  Future<void> remindTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
  });

  Future<SettlementTransfer> createTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
    required TransferBank bank,
    String? comment,
    String sticker = '✈️',
  });

  Future<SettlementTransfer> updateTransferStatus({
    required String tripId,
    required String transferId,
    required TransferStatus status,
  });
}

class HttpBalancesRemoteDataSource implements BalancesRemoteDataSource {
  HttpBalancesRemoteDataSource({
    required this.baseUrl,
    http.Client? client,
    this.authTokenProvider,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final Future<String?> Function()? authTokenProvider;
  final Duration timeout;

  Uri _uri(String path) {
    final trimmedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$trimmedBase$normalizedPath');
  }

  Future<Map<String, String>> _headers() async {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    final token = await authTokenProvider?.call();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  @override
  Future<BalancesSummary> fetchBalances(String tripId) async {
    final headers = await _headers();
    final responses = await Future.wait([
      _send(
        () async => _client
            .get(_uri('/trips/$tripId/balances'), headers: headers)
            .timeout(timeout),
      ),
      _send(
        () async => _client
            .get(_uri('/trips/$tripId/transfers'), headers: headers)
            .timeout(timeout),
      ),
    ]);
    final map = _decodeObject(utf8.decode(responses[0].bodyBytes));
    final transfersMap = _decodeObject(utf8.decode(responses[1].bodyBytes));

    final rawMembers =
        (map['member_balances'] ?? map['members'] ?? const []) as List<dynamic>;
    final rawSuggested =
        (map['suggested_transfers'] ?? map['suggestions'] ?? const [])
            as List<dynamic>;
    final rawTransfers =
        (transfersMap['items'] ??
                map['transfers'] ??
                map['settlement_transfers'] ??
                const [])
            as List<dynamic>;

    return BalancesSummary(
      memberBalances: rawMembers
          .whereType<Map<String, dynamic>>()
          .map(MemberBalance.fromJson)
          .toList(),
      suggestedTransfers: rawSuggested
          .whereType<Map<String, dynamic>>()
          .map(SuggestedTransfer.fromJson)
          .toList(),
      transfers: rawTransfers
          .whereType<Map<String, dynamic>>()
          .map(SettlementTransfer.fromJson)
          .toList(),
    );
  }

  @override
  Future<void> remindTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
  }) async {
    final payload = <String, dynamic>{
      'debtor_user_id': fromUserId,
      'amount': amountKopecks,
    };
    await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/transfers/remind'),
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(timeout),
    );
  }

  @override
  Future<SettlementTransfer> createTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
    required TransferBank bank,
    String? comment,
    String sticker = '✈️',
  }) async {
    final trimmedComment = comment?.trim();
    final payload = <String, dynamic>{
      'to_user_id': toUserId,
      'amount': amountKopecks,
      'bank_hint': bank.apiValue,
      'sticker': sticker,
      'client_temp_id': TempIdGenerator.generate(),
      if (trimmedComment != null && trimmedComment.isNotEmpty)
        'comment': trimmedComment,
    };
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/transfers'),
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return SettlementTransfer.fromJson(map);
  }

  @override
  Future<SettlementTransfer> updateTransferStatus({
    required String tripId,
    required String transferId,
    required TransferStatus status,
  }) async {
    if (status != TransferStatus.confirmed &&
        status != TransferStatus.rejected) {
      throw ArgumentError.value(
        status,
        'status',
        'Transfer status update requires CONFIRMED or REJECTED',
      );
    }
    final action = status == TransferStatus.confirmed ? 'confirm' : 'reject';
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/transfers/$transferId/$action'),
            headers: await _headers(),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return SettlementTransfer.fromJson(map);
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      final response = await call();
      _ensureSuccess(response);
      return response;
    } on BalancesApiException {
      rethrow;
    } on SocketException catch (e) {
      throw BalancesApiException(
        message: AppStrings.networkUnavailable(e.message),
        isNetworkError: true,
      );
    } on TimeoutException {
      throw const BalancesApiException(
        message: AppStrings.networkTimeoutError,
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw BalancesApiException(
        message: AppStrings.networkError(e.message),
        isNetworkError: true,
      );
    }
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }
    var detail = AppStrings.serverError(response.statusCode);
    if (response.bodyBytes.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final serverMsg = decoded['detail'] ?? decoded['message'];
          if (serverMsg is String && serverMsg.isNotEmpty) {
            detail = serverMsg;
          } else if (serverMsg is List && serverMsg.isNotEmpty) {
            final first = serverMsg.first;
            if (first is Map && first['msg'] != null) {
              detail = first['msg'].toString();
            } else {
              detail = first.toString();
            }
          } else if (serverMsg != null) {
            detail = serverMsg.toString();
          }
        }
      } catch (_) {
        detail = AppStrings.serverError(response.statusCode);
      }
    }
    throw BalancesApiException(
      message: detail,
      statusCode: response.statusCode,
    );
  }

  Map<String, dynamic> _decodeObject(String body) {
    if (body.trim().isEmpty) return const {};
    final decoded = jsonDecode(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw const BalancesApiException(
      message: AppStrings.invalidServerFormat,
    );
  }
}

class MockBalancesRemoteDataSource implements BalancesRemoteDataSource {
  MockBalancesRemoteDataSource({
    this.currentUserId = 'u1',
    this.latency = const Duration(milliseconds: 250),
  }) {
    _seed();
  }

  final String currentUserId;
  final Duration latency;

  late List<MemberBalance> _members;
  late List<SuggestedTransfer> _suggestions;
  late List<SettlementTransfer> _transfers;
  int _nextId = 100;

  void _seed() {
    _members = const [
      MemberBalance(
        userId: 'u1',
        name: 'Владик (Вы)',
        paidKopecks: 1200000,
        owedKopecks: 850000,
        netBalanceKopecks: 350000,
      ),
      MemberBalance(
        userId: 'u2',
        name: 'Артём',
        paidKopecks: 450000,
        owedKopecks: 800000,
        netBalanceKopecks: -350000,
      ),
      MemberBalance(
        userId: 'u3',
        name: 'Алина',
        paidKopecks: 900000,
        owedKopecks: 900000,
        netBalanceKopecks: 0,
      ),
    ];

    _suggestions = const [
      SuggestedTransfer(
        fromUserId: 'u2',
        fromUserName: 'Артём',
        toUserId: 'u1',
        toUserName: 'Владик (Вы)',
        amountKopecks: 350000,
      ),
      SuggestedTransfer(
        fromUserId: 'u1',
        fromUserName: 'Владик (Вы)',
        toUserId: 'u3',
        toUserName: 'Алина',
        amountKopecks: 125000,
      ),
    ];

    _transfers = [
      SettlementTransfer(
        id: 'tr_1',
        tripId: 'trip_1',
        fromUserId: 'u2',
        fromUserName: 'Артём',
        toUserId: currentUserId,
        toUserName: 'Владик (Вы)',
        amountKopecks: 150000,
        bank: TransferBank.tbank,
        comment: 'За билеты в Сочи',
        sticker: '✈️',
        status: TransferStatus.markedPaid,
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      SettlementTransfer(
        id: 'tr_2',
        tripId: 'trip_1',
        fromUserId: 'u3',
        fromUserName: 'Алина',
        toUserId: currentUserId,
        toUserName: 'Владик (Вы)',
        amountKopecks: 200000,
        bank: TransferBank.sber,
        comment: 'За ужин',
        sticker: '🍕',
        status: TransferStatus.confirmed,
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ];
  }

  Future<void> _delay() async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
  }

  @override
  Future<BalancesSummary> fetchBalances(String tripId) async {
    await _delay();
    return BalancesSummary(
      memberBalances: List.unmodifiable(_members),
      suggestedTransfers: List.unmodifiable(_suggestions),
      transfers: List.unmodifiable(_transfers),
    );
  }

  @override
  Future<void> remindTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
  }) async {
    await _delay();
    _suggestions = _suggestions.map((item) {
      if (item.fromUserId == fromUserId && item.toUserId == toUserId) {
        return item.copyWith(lastRemindedAt: DateTime.now());
      }
      return item;
    }).toList();
  }

  @override
  Future<SettlementTransfer> createTransfer({
    required String tripId,
    required String fromUserId,
    required String toUserId,
    required int amountKopecks,
    required TransferBank bank,
    String? comment,
    String sticker = '✈️',
  }) async {
    await _delay();
    _nextId++;
    final fromName = _members
        .where((m) => m.userId == fromUserId)
        .map((m) => m.name)
        .firstOrNull ??
        'Вы';
    final toName = _members
        .where((m) => m.userId == toUserId)
        .map((m) => m.name)
        .firstOrNull ??
        'Участник';

    final created = SettlementTransfer(
      id: 'tr_$_nextId',
      tripId: tripId,
      fromUserId: fromUserId,
      fromUserName: fromName,
      toUserId: toUserId,
      toUserName: toName,
      amountKopecks: amountKopecks,
      bank: bank,
      comment: comment,
      sticker: sticker,
      status: TransferStatus.markedPaid,
      createdAt: DateTime.now(),
    );
    _transfers = [created, ..._transfers];
    return created;
  }

  @override
  Future<SettlementTransfer> updateTransferStatus({
    required String tripId,
    required String transferId,
    required TransferStatus status,
  }) async {
    await _delay();
    final idx = _transfers.indexWhere((t) => t.id == transferId);
    if (idx < 0) {
      throw const BalancesApiException(
        message: 'Перевод не найден',
        statusCode: 404,
      );
    }
    final updated = _transfers[idx].copyWith(
      status: status,
      updatedAt: DateTime.now(),
    );
    final nextList = List<SettlementTransfer>.from(_transfers);
    nextList[idx] = updated;
    _transfers = nextList;
    return updated;
  }
}
