import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/notifications/data/notifications_remote_data_source.dart';
import 'package:mobile/features/notifications/data/notifications_repository.dart';
import 'package:mobile/features/notifications/data/notifications_socket_service.dart';
import 'package:mobile/features/notifications/domain/models/app_notification.dart';
import 'package:mobile/features/notifications/presentation/widgets/notification_bell_button.dart';

void main() {
  group('NotificationsRepository & UI', () {
    test('updates unread count in real time via WebSocket and markAsRead',
        () async {
      final socket = MockNotificationsSocketClient();
      final repo = NotificationsRepository(
        remote: MockNotificationsRemoteDataSource(latency: Duration.zero),
        socketClient: socket,
      );

      await repo.init();
      expect(repo.unreadCount, 2);
      expect(repo.isSocketConnected, isTrue);

      socket.emitNotification(
        AppNotification(
          id: 'notif_live',
          title: 'Подтверждение перевода',
          body: 'Алина подтвердила ваш перевод',
          type: 'TRANSFER_CONFIRMED',
          targetType: 'transfer',
          targetId: 'tr_9',
          isRead: false,
          createdAt: DateTime.now(),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(repo.unreadCount, 3);
      expect(repo.notifications.first.id, 'notif_live');

      await repo.markAsRead('notif_live');
      expect(repo.unreadCount, 2);

      await repo.markAllAsRead();
      expect(repo.unreadCount, 0);

      repo.dispose();
    });

    testWidgets('NotificationBellButton opens sheet and triggers deep-link',
        (tester) async {
      final socket = MockNotificationsSocketClient();
      final repo = NotificationsRepository(
        remote: MockNotificationsRemoteDataSource(latency: Duration.zero),
        socketClient: socket,
      );
      await repo.init();

      String? navigatedType;
      String? navigatedId;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              actions: [
                NotificationBellButton(
                  repository: repo,
                  onNavigate: (type, id) {
                    navigatedType = type;
                    navigatedId = id;
                  },
                ),
              ],
            ),
          ),
        ),
      );

      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byType(NotificationBellButton));
      await tester.pumpAndSettle();

      expect(find.text('Уведомления'), findsOneWidget);
      expect(find.text('Входящий перевод'), findsOneWidget);

      await tester.tap(find.text('Входящий перевод'));
      await tester.pumpAndSettle();

      expect(navigatedType, 'transfer');
      expect(navigatedId, 'tr_1');
      expect(find.text('1'), findsOneWidget);

      repo.dispose();
    });
  });
}
