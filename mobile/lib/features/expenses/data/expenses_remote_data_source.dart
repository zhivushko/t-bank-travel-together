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

  Future<Expense> createExpense(String tripId, Expense expense);

  Future<Expense> updateExpense(String expenseId, Expense expense);

  Future<void> deleteExpense(String expenseId);

  Future<UploadedReceiptResult> uploadReceipt({
    required String filePath,
    List<int>? bytes,
    String? filename,
  });

  Future<Dispute> createDispute(String expenseId, Dispute dispute);

  Future<Dispute> closeDispute(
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
          .get(_uri('/trips/$tripId/expenses'), headers: await _headers())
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
        .map(Expense.fromJson)
        .toList();
  }

  @override
  Future<Expense> createExpense(String tripId, Expense expense) async {
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/expenses'),
            headers: await _headers(),
            body: jsonEncode(expense.toCreatePayload()),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return Expense.fromJson(map).copyWith(isSynced: true);
  }

  @override
  Future<Expense> updateExpense(String expenseId, Expense expense) async {
    final response = await _send(
      () async => _client
          .patch(
            _uri('/expenses/$expenseId'),
            headers: await _headers(),
            body: jsonEncode(expense.toUpdatePayload()),
          )
          .timeout(timeout),
    );
    final map = _decodeObject(utf8.decode(response.bodyBytes));
    return Expense.fromJson(map).copyWith(isSynced: true);
  }

  @override
  Future<void> deleteExpense(String expenseId) async {
    await _send(
      () async => _client
          .delete(
            _uri('/expenses/$expenseId'),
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
      final result = UploadedReceiptResult.fromJson(map);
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
  Future<Dispute> createDispute(String expenseId, Dispute dispute) async {
    final response = await _send(
      () async => _client
          .post(
            _uri('/expenses/$expenseId/disputes'),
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
      if (resolutionComment != null && resolutionComment.trim().isNotEmpty)
        'resolution_comment': resolutionComment.trim(),
    };
    final response = await _send(
      () async => _client
          .patch(
            _uri('/disputes/$disputeId'),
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
      if (event.clientTempId != null) 'client_temp_id': event.clientTempId,
      'title': event.title,
      if (event.startsAt != null) 'starts_at': event.startsAt!.toIso8601String(),
    };
    final response = await _send(
      () async => _client
          .post(
            _uri('/trips/$tripId/events'),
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
          if (serverMsg != null) {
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
