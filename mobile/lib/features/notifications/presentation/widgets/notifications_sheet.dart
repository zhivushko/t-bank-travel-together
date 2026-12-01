import 'package:flutter/material.dart';

import '../../../../l10n/app_strings.dart';
import '../../../../theme/travel_theme.dart';
import '../../data/notifications_repository.dart';
import '../../domain/models/app_notification.dart';

typedef NotificationDeepLinkHandler = void Function(
  String targetType,
  String targetId,
);

Future<void> showNotificationsSheet(
  BuildContext context, {
  required NotificationsRepository repository,
  NotificationDeepLinkHandler? onNavigate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: TravelColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(TravelRadii.dialog),
      ),
    ),
    builder: (sheetContext) => DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollController) => NotificationsSheet(
        repository: repository,
        scrollController: scrollController,
        onNavigate: (targetType, targetId) {
          Navigator.of(sheetContext).pop();
          onNavigate?.call(targetType, targetId);
        },
      ),
    ),
  );
}

class NotificationsSheet extends StatelessWidget {
  const NotificationsSheet({
    super.key,
    required this.repository,
    this.scrollController,
    this.onNavigate,
  });

  final NotificationsRepository repository;
  final ScrollController? scrollController;
  final NotificationDeepLinkHandler? onNavigate;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final items = repository.notifications;

        return Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: TravelColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      AppStrings.notificationsTitle,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: TravelColors.text,
                      ),
                    ),
                  ),
                  if (repository.unreadCount > 0)
                    TextButton(
                      onPressed: repository.markAllAsRead,
                      child: const Text(
                        AppStrings.markAllAsRead,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: TravelColors.text,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: TravelColors.border),
            Expanded(
              child: repository.isLoading && items.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: TravelColors.yellow,
                      ),
                    )
                  : items.isEmpty
                  ? const Center(
                      child: Text(
                        AppStrings.notificationsEmpty,
                        style: TextStyle(
                          fontSize: 15,
                          color: TravelColors.secondaryText,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      color: TravelColors.text,
                      backgroundColor: TravelColors.yellow,
                      onRefresh: repository.loadNotifications,
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return _NotificationTile(
                            notification: item,
                            onTap: () async {
                              await repository.markAsRead(item.id);
                              if (item.targetType != null &&
                                  item.targetType!.isNotEmpty &&
                                  item.targetId != null &&
                                  item.targetId!.isNotEmpty) {
                                onNavigate?.call(
                                  item.targetType!,
                                  item.targetId!,
                                );
                              }
                            },
                          );
                        },
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.notification,
    required this.onTap,
  });

  final AppNotification notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final unread = !notification.isRead;

    return Material(
      color: unread
          ? TravelColors.unreadNotificationBackground
          : TravelColors.background,
      borderRadius: BorderRadius.circular(TravelRadii.button),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(TravelRadii.button),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(TravelRadii.button),
            border: Border.all(
              color: unread ? TravelColors.yellow : TravelColors.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                margin: const EdgeInsets.only(top: 5),
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: unread ? TravelColors.danger : Colors.transparent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                        color: TravelColors.text,
                      ),
                    ),
                    if (notification.body.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        notification.body,
                        style: const TextStyle(
                          fontSize: 13,
                          color: TravelColors.secondaryText,
                        ),
                      ),
                    ],
                    if (notification.hasDeepLink) ...[
                      const SizedBox(height: 6),
                      const Text(
                        AppStrings.openLink,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: TravelColors.text,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
