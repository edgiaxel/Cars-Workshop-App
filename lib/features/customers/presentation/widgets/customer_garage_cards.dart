import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/customers/models/customer_vehicle.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top summary grid on Customer Garage (2 columns on small screens, 4 on wide).
/// Add or remove items inside [Wrap.children] to add or remove a KPI card.
class CustomerGarageStatsRow extends StatelessWidget {
  const CustomerGarageStatsRow({
    super.key,
    required this.activeOrdersCount,
    required this.upcomingRemindersCount,
    required this.settledInvoicesCount,
    required this.vehicleCount,
  });

  final int activeOrdersCount;
  final int upcomingRemindersCount;
  final int settledInvoicesCount;
  final int vehicleCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth < 480 ? 2 : 4;
        final cardWidth = (constraints.maxWidth - (columns - 1) * 12) / columns;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _GarageStatCard(
              icon: Icons.speed,
              title: 'Active Bay Work',
              subtitle: activeOrdersCount == 0
                  ? '0 Active'
                  : '$activeOrdersCount In Progress',
              accentColor: AppColors.accentRed,
              isDark: isDark,
              width: cardWidth,
            ),
            _GarageStatCard(
              icon: Icons.calendar_today,
              title: 'Reminders',
              subtitle: '$upcomingRemindersCount Scheduled',
              accentColor: AppColors.warning,
              isDark: isDark,
              width: cardWidth,
            ),
            _GarageStatCard(
              icon: Icons.receipt,
              title: 'Past Invoices',
              subtitle: '$settledInvoicesCount Settled',
              accentColor: AppColors.success,
              isDark: isDark,
              width: cardWidth,
            ),
            _GarageStatCard(
              icon: Icons.health_and_safety_outlined,
              title: 'Registered Fleet',
              subtitle: '$vehicleCount Vehicle${vehicleCount == 1 ? '' : 's'}',
              accentColor: AppColors.info,
              isDark: isDark,
              width: cardWidth,
            ),
          ],
        );
      },
    );
  }
}

class _GarageStatCard extends StatelessWidget {
  const _GarageStatCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.isDark,
    required this.width,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final bool isDark;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: PitCard(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.12),
                borderRadius: AppSpacing.roundedSmall,
              ),
              child: Icon(icon, size: 18, color: accentColor),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: AppTypography.labelMedium(
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
                fontWeight: FontWeight.w700,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textMutedDark
                    : AppColors.textSecondaryLight,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Card displaying one registered customer vehicle, its status, and Track/Book action.
class CustomerVehicleCard extends StatelessWidget {
  const CustomerVehicleCard({super.key, required this.vehicle});

  final CustomerVehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final formattedMileage = vehicle.mileageKm.toString().replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]},',
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: PitCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedMedium,
                    border: Border.all(
                      color: isDark
                          ? AppColors.borderDark
                          : AppColors.borderLight,
                    ),
                  ),
                  child: const Center(
                    child: Icon(
                      Icons.directions_car,
                      color: AppColors.accentRed,
                      size: 28,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              vehicle.displayName,
                              style: AppTypography.headlineSmall(
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.graphitePrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.plateBackground,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: AppColors.borderStrongDark,
                                width: 1.5,
                              ),
                            ),
                            child: Text(
                              vehicle.licensePlate,
                              style: AppTypography.telemetrySmall(
                                color: AppColors.plateText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        vehicle.specsSubtitle,
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildStatusBadge(vehicle.status),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.speed,
                                size: 14,
                                color: isDark
                                    ? AppColors.textMutedDark
                                    : AppColors.textMutedLight,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '$formattedMileage km',
                                style: AppTypography.telemetrySmall(
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                          if (vehicle.activeServiceOrderId != null)
                            Text(
                              vehicle.activeServiceOrderId!,
                              style: AppTypography.telemetrySmall(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, thickness: 1),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  vehicle.bayAssignment != null
                      ? 'Assigned: ${vehicle.bayAssignment}'
                      : 'No active shop bay',
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
                TextButton.icon(
                  key: Key('vehicle-action-btn-${vehicle.id}'),
                  onPressed: () {
                    if (vehicle.activeServiceOrderId != null) {
                      context.go(RoutePaths.customerTracking);
                    } else {
                      context.go(
                        '${RoutePaths.bookService}?vehicleId=${vehicle.id}',
                      );
                    }
                  },
                  icon: const Icon(Icons.arrow_forward, size: 14),
                  label: Text(
                    vehicle.activeServiceOrderId != null
                        ? 'TRACK SERVICE'
                        : 'BOOK SERVICE',
                  ),
                  style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  StatusBadge _buildStatusBadge(VehicleStatus status) {
    switch (status) {
      case VehicleStatus.inWorkshop:
        return StatusBadge.info('IN WORKSHOP', icon: Icons.build);
      case VehicleStatus.passedQC:
        return StatusBadge.success('PASSED QC', icon: Icons.check_circle);
      case VehicleStatus.ready:
        return StatusBadge.success('READY', icon: Icons.check_circle);
      case VehicleStatus.serviceDue:
        return StatusBadge.warning('SERVICE DUE', icon: Icons.schedule);
      case VehicleStatus.awaitingAuth:
        return StatusBadge.warning('AWAITING AUTH', icon: Icons.pending);
    }
  }
}
