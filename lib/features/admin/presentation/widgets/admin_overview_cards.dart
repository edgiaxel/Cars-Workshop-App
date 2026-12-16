import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Reusable navigation banner card on the Admin Overview screen.
///
/// Add or adjust `PitCard` navigation items in `admin_overview_screen.dart`
/// to expose new admin consoles.
class AdminOverviewNavBanner extends StatelessWidget {
  const AdminOverviewNavBanner({
    super.key,
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: accentColor,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: accentColor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.labelLarge(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall(color: mutedColor),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: accentColor),
        ],
      ),
    );
  }
}

/// Compact side-by-side shortcut pair for Floor Part Requests and Compensation.
class AdminOverviewSecondaryShortcuts extends StatelessWidget {
  const AdminOverviewSecondaryShortcuts({
    super.key,
    required this.pendingPartRequestsCount,
    required this.onOpenPartRequests,
    required this.onOpenCompensation,
  });

  final int pendingPartRequestsCount;
  final VoidCallback onOpenPartRequests;
  final VoidCallback onOpenCompensation;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final reqCard = PitCard(
          key: const Key('card_admin_nav_requests'),
          accentBorderLeft: AppColors.warning,
          onTap: onOpenPartRequests,
          child: Row(
            children: [
              const Icon(
                Icons.handyman_outlined,
                color: AppColors.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'FLOOR PART REQUESTS ($pendingPartRequestsCount)',
                  style: AppTypography.labelMedium(color: textColor)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: AppColors.warning,
                size: 18,
              ),
            ],
          ),
        );

        final compCard = PitCard(
          key: const Key('card_admin_nav_compensation'),
          accentBorderLeft: AppColors.success,
          onTap: onOpenCompensation,
          child: Row(
            children: [
              const Icon(
                Icons.payments_outlined,
                color: AppColors.success,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MECHANIC COMPENSATION',
                  style: AppTypography.labelMedium(color: textColor)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(
                Icons.chevron_right,
                color: AppColors.success,
                size: 18,
              ),
            ],
          ),
        );

        if (isNarrow) {
          return Column(
            children: [
              reqCard,
              const SizedBox(height: 10),
              compCard,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: reqCard),
            const SizedBox(width: 12),
            Expanded(child: compCard),
          ],
        );
      },
    );
  }
}

/// Four-metric workshop KPI summary strip (2x2 on narrow screens, 4x1 on wide).
class AdminOverviewKpiStrip extends StatelessWidget {
  const AdminOverviewKpiStrip({
    super.key,
    required this.activeOrdersCount,
    required this.inProgressCount,
    required this.awaitingAuthCount,
    required this.qcPendingCount,
    this.onTapAwaitingAuth,
  });

  final int activeOrdersCount;
  final int inProgressCount;
  final int awaitingAuthCount;
  final int qcPendingCount;
  final VoidCallback? onTapAwaitingAuth;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    Widget buildKpi(
      String label,
      int value, {
      Color? accentColor,
      Color? valueColor,
      VoidCallback? onTap,
    }) {
      return PitCard(
        padding: const EdgeInsets.all(12),
        accentBorderLeft: accentColor,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.labelSmall(color: mutedColor),
            ),
            const SizedBox(height: 4),
            Text(
              '$value',
              style: AppTypography.headlineLarge(color: valueColor ?? textColor),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final kpi1 = buildKpi('ACTIVE ORDERS', activeOrdersCount);
        final kpi2 = buildKpi(
          'IN WORKSHOP',
          inProgressCount,
          accentColor: AppColors.accentRed,
          valueColor: AppColors.accentRed,
        );
        final kpi3 = buildKpi(
          'AWAITING AUTH',
          awaitingAuthCount,
          accentColor: AppColors.warning,
          valueColor: AppColors.warning,
          onTap: onTapAwaitingAuth,
        );
        final kpi4 = buildKpi(
          'QC READY',
          qcPendingCount,
          accentColor: AppColors.success,
          valueColor: AppColors.success,
        );

        if (isNarrow) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: kpi1),
                  const SizedBox(width: 10),
                  Expanded(child: kpi2),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: kpi3),
                  const SizedBox(width: 10),
                  Expanded(child: kpi4),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: kpi1),
            const SizedBox(width: 12),
            Expanded(child: kpi2),
            const SizedBox(width: 12),
            Expanded(child: kpi3),
            const SizedBox(width: 12),
            Expanded(child: kpi4),
          ],
        );
      },
    );
  }
}

/// Floor triage alert cards for mechanic assistance, extra findings, and inspections.
class AdminOverviewTriageRow extends StatelessWidget {
  const AdminOverviewTriageRow({
    super.key,
    required this.pendingAssistanceCount,
    required this.activeFindingsCount,
    required this.unassignedInspectionsCount,
    required this.onOpenFloor,
    required this.onOpenInspectionReview,
  });

  final int pendingAssistanceCount;
  final int activeFindingsCount;
  final int unassignedInspectionsCount;
  final VoidCallback onOpenFloor;
  final VoidCallback onOpenInspectionReview;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final muted =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 640;

        final assistCard = PitCard(
          key: const Key('card_overview_assistance_alerts'),
          padding: const EdgeInsets.all(14),
          accentBorderLeft: pendingAssistanceCount > 0
              ? AppColors.warning
              : AppColors.success,
          onTap: onOpenFloor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(
                    Icons.support_agent_outlined,
                    color: AppColors.warning,
                    size: 20,
                  ),
                  pendingAssistanceCount > 0
                      ? StatusBadge.warning('$pendingAssistanceCount PENDING')
                      : StatusBadge.success('0 PENDING'),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'ASSISTANCE REQUESTS',
                style: AppTypography.labelMedium(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Assign helper or resolve on floor',
                style: AppTypography.bodySmall(color: muted),
              ),
            ],
          ),
        );

        final findingsCard = PitCard(
          key: const Key('card_overview_findings_alerts'),
          padding: const EdgeInsets.all(14),
          accentBorderLeft:
              activeFindingsCount > 0 ? AppColors.danger : AppColors.success,
          onTap: onOpenFloor,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(
                    Icons.report_problem_outlined,
                    color: AppColors.danger,
                    size: 20,
                  ),
                  activeFindingsCount > 0
                      ? StatusBadge.danger('$activeFindingsCount ACTIVE')
                      : StatusBadge.success('0 ACTIVE'),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'ADDITIONAL FINDINGS',
                style: AppTypography.labelMedium(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Mid-repair issues awaiting triage',
                style: AppTypography.bodySmall(color: muted),
              ),
            ],
          ),
        );

        final unassignedCard = PitCard(
          key: const Key('card_overview_unassigned_inspections'),
          padding: const EdgeInsets.all(14),
          accentBorderLeft: unassignedInspectionsCount > 0
              ? AppColors.info
              : AppColors.success,
          onTap: onOpenInspectionReview,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(
                    Icons.assignment_ind_outlined,
                    color: AppColors.info,
                    size: 20,
                  ),
                  unassignedInspectionsCount > 0
                      ? StatusBadge.info(
                          '$unassignedInspectionsCount UNASSIGNED',
                        )
                      : StatusBadge.success('0 UNASSIGNED'),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'UNASSIGNED INSPECTIONS',
                style: AppTypography.labelMedium(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Assign inspection mechanic',
                style: AppTypography.bodySmall(color: muted),
              ),
            ],
          ),
        );

        if (isNarrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              assistCard,
              const SizedBox(height: 10),
              findingsCard,
              const SizedBox(height: 10),
              unassignedCard,
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: assistCard),
            const SizedBox(width: 12),
            Expanded(child: findingsCard),
            const SizedBox(width: 12),
            Expanded(child: unassignedCard),
          ],
        );
      },
    );
  }
}

/// Empty-state card displayed when no bays are occupied or configured.
class AdminOverviewEmptyBaysCard extends StatelessWidget {
  const AdminOverviewEmptyBaysCard({
    super.key,
    required this.totalBays,
    required this.onOpenFloor,
  });

  final int totalBays;
  final VoidCallback onOpenFloor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(
            Icons.warehouse_outlined,
            size: 40,
            color:
                isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
          ),
          const SizedBox(height: 10),
          Text(
            totalBays == 0
                ? 'No workshop bays configured yet.'
                : 'All $totalBays workshop bays are currently available.',
            style: AppTypography.bodyMedium(color: textColor),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onOpenFloor,
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('OPEN WORKSHOP FLOOR'),
          ),
        ],
      ),
    );
  }
}

/// Summary card for a currently occupied workshop bay.
class AdminOverviewOccupiedBayCard extends StatelessWidget {
  const AdminOverviewOccupiedBayCard({super.key, required this.bay});

  final WorkshopBayModel bay;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    bay.name.toUpperCase(),
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge.inProgress(
                    (bay.currentOrderStatus ?? 'OCCUPIED')
                        .replaceAll('_', ' ')
                        .toUpperCase(),
                    icon: Icons.play_arrow,
                  ),
                ],
              ),
              if (bay.customerName != null)
                Text(
                  'Client: ${bay.customerName}',
                  style: AppTypography.bodySmall(color: mutedColor),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${bay.vehicleModel ?? 'Vehicle'} [${bay.vehiclePlate ?? '-'}]',
            style: AppTypography.labelLarge(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (bay.currentOrderNumber != null)
            Text(
              'Order: ${bay.currentOrderNumber}',
              style: AppTypography.bodySmall(color: mutedColor),
            ),
        ],
      ),
    );
  }
}
