import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../domain/models/app_notification.dart';

class NotificationsApiException implements Exception {
  const NotificationsApiException({
    required this.message,
    this.statusCode,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final bool isNetworkError;

  @override
  String toString() =>
      'NotificationsApiException(statusCode: $statusCode, isNetworkError: $isNetworkError, message: $message)';
}

abstract class NotificationsRemoteDataSource {
  Future<List<AppNotification>> fetchNotifications();

  Future<void> markAsRead(String notificationId);

  Future<void> markAllAsRead();
}

class HttpNotificationsRemoteDataSource
    implements NotificationsRemoteDataSource {
  HttpNotificationsRemoteDataSource({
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
  Future<List<AppNotification>> fetchNotifications() async {
    final response = await _send(
      () async => _client
          .get(_uri('/notifications'), headers: await _headers())
          .timeout(timeout),
    );
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final items = decoded is List
        ? decoded
        : (decoded is Map<String, dynamic>
            ? (decoded['items'] ?? decoded['notifications'] ?? const []) as List
            : const []);
    return items
        .whereType<Map<String, dynamic>>()
        .map(AppNotification.fromJson)
        .toList();
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _send(
      () async => _client
          .patch(
            _uri('/notifications/$notificationId/read'),
            headers: await _headers(),
          )
          .timeout(timeout),
    );
  }

  @override
  Future<void> markAllAsRead() async {
    await _send(
      () async => _client
          .post(
            _uri('/notifications/read-all'),
            headers: await _headers(),
          )
          .timeout(timeout),
    );
  }

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      final response = await call();
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return response;
      }
      throw NotificationsApiException(
        message: 'Ошибка сервера (${response.statusCode})',
        statusCode: response.statusCode,
      );
    } on NotificationsApiException {
      rethrow;
    } on SocketException catch (e) {
      throw NotificationsApiException(
        message: 'Нет подключения к сети: ${e.message}',
        isNetworkError: true,
      );
    } on TimeoutException {
      throw const NotificationsApiException(
        message: 'Превышено время ожидания ответа сервера',
        isNetworkError: true,
      );
    } on http.ClientException catch (e) {
      throw NotificationsApiException(
        message: 'Ошибка сети: ${e.message}',
        isNetworkError: true,
      );
    }
  }
}

class MockNotificationsRemoteDataSource
    implements NotificationsRemoteDataSource {
  MockNotificationsRemoteDataSource({
    this.latency = const Duration(milliseconds: 200),
  }) {
    _items = [
      AppNotification(
        id: 'notif_1',
        title: 'Входящий перевод',
        body: 'Артём отметил перевод на 1 500 ₽ через Т-Банк ✈️',
        type: 'TRANSFER_MARKED_PAID',
        targetType: 'transfer',
        targetId: 'tr_1',
        isRead: false,
        createdAt: DateTime.now().subtract(const Duration(minutes: 15)),
      ),
      AppNotification(
        id: 'notif_2',
        title: 'Новый расход в поездке',
        body: 'Алина добавила расход «Ужин у моря» на 3 200 ₽',
        type: 'EXPENSE_CREATED',
        targetType: 'expense',
        targetId: 'exp_1',
        isRead: false,
        createdAt: DateTime.now().subtract(const Duration(hours: 2)),
      ),
      AppNotification(
        id: 'notif_3',
        title: 'Напоминание о долге',
        body: 'Проверьте баланс по поездке «Сочи 2026»',
        type: 'TRANSFER_REMINDER',
        targetType: 'balance',
        targetId: 'trip_1',
        isRead: true,
        createdAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
    ];
  }

  final Duration latency;
  late List<AppNotification> _items;

  Future<void> _delay() async {
    if (latency > Duration.zero) {
      await Future<void>.delayed(latency);
    }
  }

  @override
  Future<List<AppNotification>> fetchNotifications() async {
    await _delay();
    return List.unmodifiable(_items);
  }

  @override
  Future<void> markAsRead(String notificationId) async {
    await _delay();
    _items = _items
        .map((n) => n.id == notificationId ? n.copyWith(isRead: true) : n)
        .toList();
  }

  @override
  Future<void> markAllAsRead() async {
    await _delay();
    _items = _items.map((n) => n.copyWith(isRead: true)).toList();
  }
}
