import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../l10n/app_strings.dart';
import '../domain/models/app_notification.dart';
import 'notifications_remote_data_source.dart';
import 'notifications_socket_service.dart';

class NotificationsRepository extends ChangeNotifier {
  NotificationsRepository({
    required this.remote,
    required this.socketClient,
  });

  final NotificationsRemoteDataSource remote;
  final NotificationsSocketClient socketClient;

  StreamSubscription<NotificationsSocketEvent>? _socketSub;
  List<AppNotification> _notifications = const [];
  int? _serverUnreadCount;
  bool _isLoading = false;
  bool _isSocketConnected = false;
  bool _hasCompletedInitialLoad = false;
  String? _errorMessage;

  List<AppNotification> get notifications => _notifications;
  bool get isLoading => _isLoading;
  bool get isSocketConnected => _isSocketConnected;
  String? get errorMessage => _errorMessage;

  int get unreadCount {
    if (_notifications.isEmpty && _serverUnreadCount != null) {
      return _serverUnreadCount!;
    }
    return _notifications.where((n) => !n.isRead).length;
  }

  Future<void> init() async {
    await _socketSub?.cancel();
    _socketSub = socketClient.events.listen(_onSocketEvent);
    await loadNotifications();
    _hasCompletedInitialLoad = true;
    await socketClient.connect();
  }

  Future<void> stop() async {
    _hasCompletedInitialLoad = false;
    _isSocketConnected = false;
    _notifications = const [];
    _serverUnreadCount = 0;
    await _socketSub?.cancel();
    _socketSub = null;
    await socketClient.disconnect();
    notifyListeners();
  }

  Future<void> loadNotifications() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _notifications = await remote.fetchNotifications();
      _serverUnreadCount = _notifications.where((n) => !n.isRead).length;
    } on NotificationsApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = AppStrings.notificationsLoadError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void _onSocketEvent(NotificationsSocketEvent event) {
    if (event.isConnected != null) {
      final reconnected = !_isSocketConnected && event.isConnected!;
      _isSocketConnected = event.isConnected!;
      if (reconnected && _hasCompletedInitialLoad) {
        unawaited(loadNotifications());
      }
    }
    if (event.unreadCount != null) {
      _serverUnreadCount = event.unreadCount;
    }
    if (event.notification != null) {
      final incoming = event.notification!;
      final existingIdx =
          _notifications.indexWhere((n) => n.id == incoming.id);
      if (existingIdx >= 0) {
        final next = List<AppNotification>.from(_notifications);
        next[existingIdx] = incoming;
        _notifications = next;
      } else {
        _notifications = [incoming, ..._notifications];
      }
    }
    notifyListeners();
  }

  Future<void> markAsRead(String notificationId) async {
    final idx = _notifications.indexWhere((n) => n.id == notificationId);
    if (idx >= 0 && !_notifications[idx].isRead) {
      final next = List<AppNotification>.from(_notifications);
      next[idx] = next[idx].copyWith(isRead: true);
      _notifications = next;
      _serverUnreadCount = unreadCount;
      notifyListeners();
    }

    try {
      await remote.markAsRead(notificationId);
    } catch (_) {
      return;
    }
  }

  Future<void> markAllAsRead() async {
    _notifications =
        _notifications.map((n) => n.copyWith(isRead: true)).toList();
    _serverUnreadCount = 0;
    notifyListeners();

    try {
      await remote.markAllAsRead();
    } catch (_) {
      return;
    }
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    socketClient.dispose();
    super.dispose();
  }
}
