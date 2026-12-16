import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../models/maintenance_reminder.dart';

/// Filter chips and action buttons bar for [AdminRemindersScreen].
///
/// Add new status filters in [_filters] or action buttons inside the trailing [Wrap].
class AdminRemindersFilterBar extends StatelessWidget {
  const AdminRemindersFilterBar({
    super.key,
    required this.selectedFilter,
    required this.isProcessing,
    required this.onFilterChanged,
    required this.onOpenNewReminder,
    required this.onOpenGenerateFromOrder,
    required this.onProcessDue,
  });

  final String selectedFilter;
  final bool isProcessing;
  final ValueChanged<String> onFilterChanged;
  final VoidCallback onOpenNewReminder;
  final VoidCallback onOpenGenerateFromOrder;
  final VoidCallback onProcessDue;

  static const List<MapEntry<String, String>> _filters = [
    MapEntry('all', 'All'),
    MapEntry('pending', 'Pending'),
    MapEntry('notified', 'Notified'),
    MapEntry('dismissed', 'Dismissed'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
        ),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < _filters.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  ChoiceChip(
                    key: Key('chip_${_filters[i].key}'),
                    label: Text(_filters[i].value),
                    selected: selectedFilter == _filters[i].key,
                    onSelected: (selected) {
                      if (selected) onFilterChanged(_filters[i].key);
                    },
                  ),
                ],
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                key: const Key('btn_admin_new_reminder'),
                onPressed: isProcessing ? null : onOpenNewReminder,
                icon: const Icon(Icons.add_alarm, size: 16),
                label: const Text('NEW REMINDER'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.graphitePrimary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('btn_admin_generate_from_order'),
                onPressed: isProcessing ? null : onOpenGenerateFromOrder,
                icon: const Icon(Icons.auto_awesome, size: 16),
                label: const Text('GENERATE FROM ORDER'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
              ),
              ElevatedButton.icon(
                key: const Key('process_due_reminders_button'),
                onPressed: isProcessing ? null : onProcessDue,
                icon: isProcessing
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_outlined, size: 16),
                label: const Text('Process Due'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Summary card for a single vehicle maintenance reminder in the Admin queue.
class AdminReminderCard extends StatelessWidget {
  const AdminReminderCard({
    super.key,
    required this.item,
  });

  final MaintenanceReminder item;

  String _formatTargetLabel() {
    if (item.reminderType == 'mileage_odometer' ||
        (item.dueOdometerKm != null && item.dueDate == null)) {
      return item.dueOdometerKm != null
          ? 'Interval Target: ${item.dueOdometerKm} KM'
          : 'Mileage Interval Reminder';
    }
    if (item.dueDate != null) {
      final d = item.dueDate!;
      return 'Due Date: ${d.day}/${d.month}/${d.year}';
    }
    return 'Scheduled Follow-up';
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            item.reminderType == 'mileage_odometer'
                ? Icons.speed
                : Icons.calendar_today,
            color: AppColors.accentRed,
            size: 20,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      item.title,
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    StatusBadge(
                      label: item.status.toUpperCase(),
                      type: _badgeTypeForStatus(item.status),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.vehicleMake ?? 'Vehicle'} ${item.vehicleModel ?? ''} (${item.licensePlate ?? 'Plate'}) • Customer: ${item.customerName ?? 'Verified Customer'}',
                  style: AppTypography.bodySmall(color: subtextColor),
                ),
                if (item.description != null &&
                    item.description!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.description!,
                    style: AppTypography.bodySmall(color: subtextColor),
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  _formatTargetLabel(),
                  style: AppTypography.telemetrySmall(color: AppColors.accentRed),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
