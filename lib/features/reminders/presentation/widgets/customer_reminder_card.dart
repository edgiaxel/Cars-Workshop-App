import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Card displaying one maintenance reminder with interval notice, Dismiss, and Book actions.
class CustomerReminderCard extends StatelessWidget {
  const CustomerReminderCard({
    super.key,
    required this.reminder,
    required this.onDismiss,
  });

  final MaintenanceReminder reminder;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final isOdo = reminder.reminderType == 'mileage_odometer';

    return PitCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isOdo ? AppColors.warning : AppColors.accentRed).withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                ),
                child: Icon(
                  isOdo ? Icons.speed : Icons.calendar_today,
                  color: isOdo ? AppColors.warning : AppColors.accentRed,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reminder.title,
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${reminder.vehicleMake ?? 'Vehicle'} ${reminder.vehicleModel ?? ''} • ${reminder.licensePlate ?? 'Plate'}',
                      style: AppTypography.telemetrySmall(color: subtextColor),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: reminder.status.toUpperCase(),
                type: _badgeTypeForStatus(reminder.status),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: subtextColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _formatIntervalText(reminder),
                    style: AppTypography.bodySmall(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (reminder.description != null && reminder.description!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              reminder.description!,
              style: AppTypography.bodySmall(color: subtextColor),
            ),
          ],
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  key: Key('btn_dismiss_reminder_${reminder.id}'),
                  onPressed: onDismiss,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: subtextColor,
                    minimumSize: const Size(0, 44),
                  ),
                  child: const Text('Dismiss'),
                ),
                ElevatedButton.icon(
                  key: Key('btn_book_reminder_${reminder.id}'),
                  onPressed: () =>
                      context.go('${RoutePaths.bookService}?vehicleId=${reminder.vehicleId}'),
                  icon: const Icon(Icons.calendar_month, size: 16),
                  label: const Text('Book Service'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentRed,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  StatusBadgeType _badgeTypeForStatus(String status) {
    switch (status) {
      case 'notified':
        return StatusBadgeType.warning;
      case 'completed':
        return StatusBadgeType.success;
      case 'dismissed':
        return StatusBadgeType.neutral;
      case 'pending':
      default:
        return StatusBadgeType.inProgress;
    }
  }

  String _formatIntervalText(MaintenanceReminder item) {
    if (item.reminderType == 'mileage_odometer' ||
        (item.dueOdometerKm != null && item.dueDate == null)) {
      final dueKm = item.dueOdometerKm ?? 10000;
      final currentKm = item.currentMileageKm ?? 0;
      final diff = dueKm - currentKm;
      if (diff <= 0) return 'Mileage overdue: target $dueKm KM reached';
      return 'Due at $dueKm KM ($diff KM remaining)';
    }

    if (item.dueDate == null) return 'Scheduled periodic check';
    final diffDays = item.dueDate!.difference(DateTime.now()).inDays;
    if (diffDays < 0) return 'Overdue by ${diffDays.abs()} days';
    if (diffDays == 0) return 'Due today';
    return 'Due in $diffDays days (${item.dueDate!.day}/${item.dueDate!.month}/${item.dueDate!.year})';
  }
}
