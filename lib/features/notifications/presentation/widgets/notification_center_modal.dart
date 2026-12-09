import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/app/router/app_router.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/utils/notification_presentation.dart';
import 'package:pitmate/features/notifications/utils/notification_route_resolver.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';

/// Interactive modal sheet displaying role-routed notifications with realtime status.
class NotificationCenterModal extends ConsumerStatefulWidget {
  const NotificationCenterModal({
    super.key,
    this.onNavigate,
  });

  final void Function(String route)? onNavigate;

  static Future<void> show(
    BuildContext context, {
    void Function(String route)? onNavigate,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => NotificationCenterModal(onNavigate: onNavigate),
    );
  }

  @override
  ConsumerState<NotificationCenterModal> createState() =>
      _NotificationCenterModalState();
}

class _NotificationCenterModalState
    extends ConsumerState<NotificationCenterModal> {
  bool _filterOnlyUnread = false;

  void _handleNotificationTap(NotificationItem item, String? fallbackRole) {
    final notifier = ref.read(notificationsNotifierProvider.notifier);
    if (!item.isRead) {
      notifier.markAsRead(item.id);
    }
    notifier.dismissPopup(item.id);

    final route = resolveNotificationRoute(item, fallbackRole: fallbackRole);
    Navigator.of(context).maybePop();
    (widget.onNavigate ?? appRouter.go)(route);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsNotifierProvider);
    final authState = ref.watch(authNotifierProvider);
    final fallbackRole = authState is AuthAuthenticated
        ? authState.userProfile.role.name
        : null;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : NotificationUiTokens.lightTitle;
    final subtextColor = isDark
        ? AppColors.textSecondaryDark
        : NotificationUiTokens.lightMutedText;
    final actionColor = isDark ? AppColors.dangerDark : AppColors.racingRed;

    final displayedNotifications = _filterOnlyUnread
        ? state.notifications.where((n) => !n.isRead).toList()
        : state.notifications;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: borderColor,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Notifications',
                            style: AppTypography.headlineMedium(color: textColor),
                          ),
                          if (state.unreadCount > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.racingRed,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${state.unreadCount} NEW',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.sensors,
                            size: 13,
                            color: isDark
                                ? AppColors.successDark
                                : AppColors.success,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Realtime Connected',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.telemetrySmall(
                                color: subtextColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, size: 20, color: textColor),
                  tooltip: 'Close',
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ],
            ),
          ),

          // Filter Tab Bar & Bulk Action
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        key: const Key('filter_all_chip'),
                        label: Text('All (${state.notifications.length})'),
                        selected: !_filterOnlyUnread,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (val) {
                          if (val) setState(() => _filterOnlyUnread = false);
                        },
                      ),
                      ChoiceChip(
                        key: const Key('filter_unread_chip'),
                        label: Text('Unread (${state.unreadCount})'),
                        selected: _filterOnlyUnread,
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        onSelected: (val) {
                          if (val) setState(() => _filterOnlyUnread = true);
                        },
                      ),
                    ],
                  ),
                  if (state.unreadCount > 0)
                    TextButton.icon(
                      key: const Key('mark_all_read_button'),
                      onPressed: () {
                        final auth = ref.read(authNotifierProvider);
                        if (auth is AuthAuthenticated) {
                          ref
                              .read(notificationsNotifierProvider.notifier)
                              .markAllAsRead(auth.userProfile.id);
                        }
                      },
                      icon: const Icon(Icons.done_all, size: 16),
                      label: const Text('Mark all read'),
                      style: TextButton.styleFrom(
                        foregroundColor: actionColor,
                        minimumSize: const Size(44, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const Divider(height: 16, thickness: 1),

          // Notification List
          Expanded(
            child: displayedNotifications.isEmpty
                ? Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.notifications_none_outlined,
                            size: 56,
                            color: subtextColor.withValues(alpha: 0.5),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _filterOnlyUnread
                                ? 'No unread notifications'
                                : 'No notifications yet',
                            textAlign: TextAlign.center,
                            style: AppTypography.headlineSmall(color: textColor),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'All operational updates and vehicle telemetry will appear here.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    itemCount: displayedNotifications.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = displayedNotifications[index];
                      final typeColor = accentColorForNotificationType(
                        item.type,
                        isDark: isDark,
                      );

                      return PitCard(
                        padding: const EdgeInsets.all(12),
                        accentBorderLeft: !item.isRead ? typeColor : null,
                        onTap: () => _handleNotificationTap(item, fallbackRole),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Type Icon
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: typeColor.withValues(alpha: 0.12),
                                borderRadius: AppSpacing.roundedSmall,
                                border: Border.all(
                                  color: typeColor.withValues(alpha: 0.25),
                                ),
                              ),
                              child: Icon(
                                iconForNotificationType(item.type),
                                color: typeColor,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),

                            // Text Details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          style: AppTypography.labelLarge(
                                            color: textColor,
                                            fontWeight: item.isRead
                                                ? FontWeight.w500
                                                : FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        formatNotificationRelativeTime(
                                          item.createdAt,
                                        ),
                                        style: AppTypography.telemetrySmall(
                                          color: subtextColor,
                                        ),
                                      ),
                                      if (!item.isRead) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.racingRed,
                                            borderRadius:
                                                AppSpacing.roundedSmall,
                                          ),
                                          child: const Text(
                                            'UNREAD',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.3,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.message,
                                    style: AppTypography.bodySmall(
                                      color: isDark
                                          ? AppColors.textPrimaryDark
                                              .withValues(alpha: 0.88)
                                          : NotificationUiTokens.lightMutedText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
