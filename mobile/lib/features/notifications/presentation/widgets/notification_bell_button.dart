import 'package:flutter/material.dart';

import '../../data/notifications_repository.dart';
import 'notifications_sheet.dart';

/// AppBar bell button showing real-time unread notifications badge.
class NotificationBellButton extends StatelessWidget {
  const NotificationBellButton({
    super.key,
    required this.repository,
    this.onNavigate,
  });

  final NotificationsRepository repository;
  final NotificationDeepLinkHandler? onNavigate;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final count = repository.unreadCount;

        return IconButton(
          tooltip: 'Уведомления',
          onPressed: () => showNotificationsSheet(
            context,
            repository: repository,
            onNavigate: onNavigate,
          ),
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(
                Icons.notifications_outlined,
                color: Color(0xFF191C1F),
              ),
              if (count > 0)
                Positioned(
                  right: -6,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD92D20),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    constraints: const BoxConstraints(minWidth: 18),
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
