import 'dart:convert';
import 'dart:io';

import '../../l10n/app_strings.dart';

typedef Json = Map<String, dynamic>;

class ApiException implements Exception {
  const ApiException(this.message, [this.status]);

  final String message;
  final int? status;

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient(this.baseUrl);

  final String baseUrl;
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  String? token;
  void Function()? onUnauthorized;

  Future<Json> request(String method, String path, {Json? body}) async {
    final sessionToken = token;
    try {
      return await (() async {
        final request = await _client.openUrl(
          method,
          Uri.parse('${baseUrl.replaceFirst(RegExp(r'/+$'), '')}$path'),
        );
        request.headers.set(HttpHeaders.acceptHeader, 'application/json');
        if (sessionToken != null) {
          request.headers.set(
            HttpHeaders.authorizationHeader,
            'Bearer $sessionToken',
          );
        }
        if (body != null) {
          request.headers.contentType = ContentType.json;
          request.write(jsonEncode(body));
        }
        final response = await request.close();
        final content = await utf8.decoder.bind(response).join();
        if (response.statusCode < 200 || response.statusCode >= 300) {
          if (response.statusCode == 401 &&
              sessionToken != null &&
              sessionToken == token) {
            onUnauthorized?.call();
          }
          String? detail;
          try {
            final decoded = jsonDecode(content);
            if (decoded is Map) {
              final rawDetail = decoded['detail'] ?? decoded['message'];
              if (rawDetail is String && rawDetail.isNotEmpty) {
                detail = rawDetail;
              } else if (rawDetail is List && rawDetail.isNotEmpty) {
                final first = rawDetail.first;
                if (first is Map && first['msg'] != null) {
                  detail = first['msg'].toString();
                } else {
                  detail = first.toString();
                }
              }
            }
          } on FormatException catch (_) {
            detail = null;
          }
          throw ApiException(
            detail ?? AppStrings.serverError(response.statusCode),
            response.statusCode,
          );
        }
        return content.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(content) as Json;
      })().timeout(
        const Duration(seconds: 20),
        onTimeout: () => throw const ApiException(AppStrings.timeoutError),
      );
    } on IOException {
      throw const ApiException(AppStrings.connectionError);
    } on FormatException {
      throw const ApiException(AppStrings.invalidServerResponse);
    }
  }

  void close() => _client.close(force: true);
}
