import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/models/app_notification.dart';

class NotificationsSocketEvent {
  const NotificationsSocketEvent({
    this.notification,
    this.unreadCount,
    this.isConnected,
  });

  final AppNotification? notification;
  final int? unreadCount;
  final bool? isConnected;
}

abstract class NotificationsSocketClient {
  Stream<NotificationsSocketEvent> get events;
  Future<void> connect();
  Future<void> disconnect();
  void dispose();
}

/// WebSocket client for `/ws/notifications` using `dart:io` [WebSocket].
class WebSocketNotificationsClient implements NotificationsSocketClient {
  WebSocketNotificationsClient({
    required this.wsUrl,
    this.authTokenProvider,
    this.reconnectDelay = const Duration(seconds: 3),
  });

  final String wsUrl;
  final Future<String?> Function()? authTokenProvider;
  final Duration reconnectDelay;

  final StreamController<NotificationsSocketEvent> _controller =
      StreamController<NotificationsSocketEvent>.broadcast();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSub;
  Timer? _reconnectTimer;
  bool _disposed = false;
  bool _manuallyDisconnected = false;

  @override
  Stream<NotificationsSocketEvent> get events => _controller.stream;

  @override
  Future<void> connect() async {
    if (_disposed) return;
    _manuallyDisconnected = false;
    _reconnectTimer?.cancel();

    try {
      final token = await authTokenProvider?.call();
      final uri = _buildUri(token);
      final headers = <String, dynamic>{};
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }

      _socket = await WebSocket.connect(uri.toString(), headers: headers);
      _controller.add(const NotificationsSocketEvent(isConnected: true));

      await _socketSub?.cancel();
      _socketSub = _socket!.listen(
        _handleMessage,
        onError: (_) => _handleDisconnect(),
        onDone: _handleDisconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _handleDisconnect();
    }
  }

  Uri _buildUri(String? token) {
    final parsed = Uri.parse(wsUrl);
    if (token == null || token.isEmpty) return parsed;
    final params = Map<String, String>.from(parsed.queryParameters);
    params.putIfAbsent('token', () => token);
    return parsed.replace(queryParameters: params);
  }

  void _handleMessage(dynamic raw) {
    if (raw is! String || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final rawNotif = decoded['notification'];
      final AppNotification? notification;
      if (rawNotif is Map<String, dynamic>) {
        notification = AppNotification.fromJson(rawNotif);
      } else if (decoded.containsKey('id') && decoded.containsKey('title')) {
        notification = AppNotification.fromJson(decoded);
      } else {
        notification = null;
      }

      final rawUnread = decoded['unread_count'];
      final unreadCount = rawUnread is int
          ? rawUnread
          : int.tryParse(rawUnread?.toString() ?? '');

      if (notification != null || unreadCount != null) {
        _controller.add(
          NotificationsSocketEvent(
            notification: notification,
            unreadCount: unreadCount,
          ),
        );
      }
    } catch (_) {
      // Ignore malformed frames so a single bad payload doesn't break the stream.
    }
  }

  void _handleDisconnect() {
    if (_disposed) return;
    _controller.add(const NotificationsSocketEvent(isConnected: false));
    if (!_manuallyDisconnected) {
      _reconnectTimer?.cancel();
      _reconnectTimer = Timer(reconnectDelay, () {
        if (!_disposed && !_manuallyDisconnected) {
          connect();
        }
      });
    }
  }

  @override
  Future<void> disconnect() async {
    _manuallyDisconnected = true;
    _reconnectTimer?.cancel();
    await _socketSub?.cancel();
    await _socket?.close();
    _socket = null;
    if (!_disposed) {
      _controller.add(const NotificationsSocketEvent(isConnected: false));
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _manuallyDisconnected = true;
    _reconnectTimer?.cancel();
    _socketSub?.cancel();
    _socket?.close();
    _controller.close();
  }
}

/// In-memory mock WebSocket client for testing real-time notification updates.
class MockNotificationsSocketClient implements NotificationsSocketClient {
  final StreamController<NotificationsSocketEvent> _controller =
      StreamController<NotificationsSocketEvent>.broadcast();

  @override
  Stream<NotificationsSocketEvent> get events => _controller.stream;

  @override
  Future<void> connect() async {
    _controller.add(const NotificationsSocketEvent(isConnected: true));
  }

  @override
  Future<void> disconnect() async {
    _controller.add(const NotificationsSocketEvent(isConnected: false));
  }

  void emitNotification(AppNotification notification, {int? unreadCount}) {
    _controller.add(
      NotificationsSocketEvent(
        notification: notification,
        unreadCount: unreadCount,
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
  }
}
