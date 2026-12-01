import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../../l10n/app_strings.dart';
import '../domain/models/dispute.dart';
import '../domain/models/expense.dart';
import '../domain/models/expense_member.dart';

class UploadedReceiptResult {
  const UploadedReceiptResult({
    required this.url,
    this.fileId,
  });

  final String url;
  final String? fileId;

  factory UploadedReceiptResult.fromJson(Map<String, dynamic> json) {
    final url = (json['url'] ?? json['file_url'] ?? json['path'] ?? '')
        .toString();
    return UploadedReceiptResult(
      url: url,
      fileId: json['file_id']?.toString() ?? json['id']?.toString(),
    );
  }
}

class ExpensesApiException implements Exception {
  const ExpensesApiException({
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  bool get isRetryableOffline =>
      isNetworkError || (statusCode != null && statusCode! >= 500);

  @override
  String toString() =>
      'ExpensesApiException(statusCode: $statusCode, isNetworkError: $isNetworkError, message: $message)';
}

abstract class ExpensesRemoteDataSource {
  Future<List<Expense>> fetchExpenses(String tripId);

  Future<Expense> fetchExpenseDetail(String tripId, String expenseId);

  Future<Expense> createExpense(String tripId, Expense expense);

  Future<Expense> updateExpense(
    String tripId,
    String expenseId,
    Expense expense,
  );

  Future<void> deleteExpense(String tripId, String expenseId);

  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  });

  Future<Dispute> createDispute(
    String tripId,
    String expenseId,
    Dispute dispute,
  );

  Future<Dispute> closeDispute(
    String tripId,
    String expenseId,
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  });

  Future<PlanEventRef> createPlanEvent(String tripId, PlanEventRef event);
}

class HttpExpensesRemoteDataSource implements ExpensesRemoteDataSource {
  HttpExpensesRemoteDataSource({
    required this.baseUrl,
    http.Client? client,
    this.authTokenProvider,
    this.urlResolver,
    this.timeout = const Duration(seconds: 15),
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;
  final Future<String?> Function()? authTokenProvider;
  final String? Function(String? url)? urlResolver;
  final Duration timeout;

  Expense _normalizeExpense(Expense expense) {
    final resolved = urlResolver?.call(expense.receiptUrl);
    if (resolved == null || resolved == expense.receiptUrl) return expense;
    return expense.copyWith(receiptUrl: resolved);
  }

  Uri _uri(String path) {
    final trimmedBase = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$trimmedBase$normalizedPath');
  }

  Future<Map<String, String>> _headers({bool jsonBody = true}) async {
    final headers = <String, String>{
      'Accept': 'application/json',
    };
    if (jsonBody) {
      headers['Content-Type'] = 'application/json';
    }
    final token = await authTokenProvider?.call();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  @override
  Future<List<Expense>> fetchExpenses(String tripId) async {
    final response = await _send(
      () async => _client
          .get(_uri('/trips/$tripId/expenses/'), headers: await _headers())
          .timeout(timeout),
    );
    final decoded = _decodeJson(utf8.decode(response.bodyBytes));
    final items = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['items'] ?? decoded['expenses'] ?? const []) as List
            : const []);
    return items
        .whereType<Map<String, dynamic>>()
        .map((json) => _normalizeExpense(Expense.fromJson(json)))
        .toList();
  }

  @override
  Future<Expense> fetchExpenseDetail(String tripId, String expenseId) async {
    final response = await _send(
      () async => _client
          .get(
            _uri('/trips/$tripId/expenses/$expenseId'),
            headers: await _headers(),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return _normalizeExpense(Expense.fromJson(map)).copyWith(isSynced: true);
  }

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/expenses/'),
            headers: await _headers(),
            body: jsonEncode(expense.toCreatePayload()),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return _normalizeExpense(Expense.fromJson(map)).copyWith(isSynced: true);
  }

  @override
  Future<Expense> updateExpense(
    String tripId,
    String expenseId,
    Expense expense,
  ) async {
    final response = await _send(
      () async => _client
          .patch(
            _uri('/trips/$tripId/expenses/$expenseId'),
            headers: await _headers(),
            body: jsonEncode(expense.toUpdatePayload()),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return _normalizeExpense(Expense.fromJson(map)).copyWith(isSynced: true);
  }

  @override
  Future<void> deleteExpense(String tripId, String expenseId) async {
    await _send(
      () async => _client
          .delete(
            _uri('/trips/$tripId/expenses/$expenseId'),
            headers: await _headers(),
          )
          .timeout(timeout),
    );
  }

  @override
  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  }) async {
    try {
      final request = http.MultipartRequest('POST', _uri('/files/upload'));
      request.headers.addAll(await _headers(jsonBody: false));

      if (bytes != null) {
        request.files.add(
          http.MultipartFile.fromBytes(
            'file',
            bytes,
            filename: filename ?? 'receipt.jpg',
          ),
        );
      } else {
        request.files.add(
          await http.MultipartFile.fromPath(
            'file',
            filePath,
            filename: filename,
          ),
        );
      }

      final streamed = await _client.send(request).timeout(timeout);
      final response = await http.Response.fromStream(streamed);
      _ensureSuccess(response);
      final map = _decodeObject(utf8.decode(response.bodyBytes));
      final parsed = UploadedReceiptResult.fromJson(map);
      final resolvedUrl = urlResolver?.call(parsed.url) ?? parsed.url;
      final result = UploadedReceiptResult(
        url: resolvedUrl,
        fileId: parsed.fileId,
      );
      if (result.url.isEmpty) {
        throw const ExpensesApiException(
          message: AppStrings.uploadEmptyUrlError,
        );
      }
      return result;
    } on ExpensesApiException {
      rethrow;
    } on SocketException catch (e) {
      throw ExpensesApiException(
        message: AppStrings.networkUnavailable(e.message),
        isNetworkError: true,
      );
    } on TimeoutException {
      throw const ExpensesApiException(
        message: AppStrings.networkTimeoutError,
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw ExpensesApiException(
        message: AppStrings.networkError(e.message),
        isNetworkError: true,
      );
    }
  }

  @override
  Future<Dispute> createDispute(
    String tripId,
    String expenseId,
    Dispute dispute,
  ) async {
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/expenses/$expenseId/disputes'),
            headers: await _headers(),
            body: jsonEncode(dispute.toCreatePayload()),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return Dispute.fromJson(map).copyWith(isSynced: true);
  }

  @override
  Future<Dispute> closeDispute(
    String tripId,
    String expenseId,
    String disputeId, {
    required DisputeStatus status,
    String? resolutionComment,
  }) async {
    if (status != DisputeStatus.resolved &&
        status != DisputeStatus.cancelled) {
      throw ArgumentError.value(
        status,
        'status',
        'Closing a dispute requires RESOLVED or CANCELLED status',
      );
    }
    final payload = <String, dynamic>{
      'status': status.apiValue,
    };
    final response = await _send(
      () async => _client
          .patch(
            _uri('/trips/$tripId/expenses/$expenseId/disputes/$disputeId'),
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return Dispute.fromJson(map).copyWith(isSynced: true);
  }

  @override
  Future<PlanEventRef> createPlanEvent(
    String tripId,
    PlanEventRef event,
  ) async {
    final payload = <String, dynamic>{
      if (event.clientTempId != null &&
          RegExp(
            r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
          ).hasMatch(event.clientTempId!))
        'client_temp_id': event.clientTempId,
      'title': event.title,
      if (event.startsAt != null)
        'scheduled_at': event.startsAt!.toUtc().toIso8601String(),
    };
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/plan-events/'),
            headers: await _headers(),
            body: jsonEncode(payload),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return PlanEventRef.fromJson(map).copyWith(isSynced: true);
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      final response = await call();
      _ensureSuccess(response);
      return response;
    } on ExpensesApiException {
      rethrow;
    } on SocketException catch (e) {
      throw ExpensesApiException(
        message: AppStrings.networkUnavailable(e.message),
        isNetworkError: true,
      );
    } on TimeoutException {
      throw const ExpensesApiException(
        message: AppStrings.networkTimeoutError,
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw ExpensesApiException(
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
    throw ExpensesApiException(
      message: detail,
      statusCode: response.statusCode,
    );
  }

  dynamic _decodeJson(String body) {
    if (body.trim().isEmpty) return const {};
    return jsonDecode(body);
  }

  Map<String, dynamic> _decodeObject(String body) {
    final decoded = _decodeJson(body);
    if (decoded is Map<String, dynamic>) {
      return decoded;
    }
    throw const ExpensesApiException(
      message: AppStrings.invalidServerFormat,
    );
  }
}
