import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top highlight card showing estimated total monthly earnings for the mechanic.
class MechanicEarningsHeroCard extends StatelessWidget {
  const MechanicEarningsHeroCard({
    super.key,
    required this.estimatedTotalCents,
    required this.isProfileConfigured,
    required this.incentivePercentage,
  });

  final int estimatedTotalCents;
  final bool isProfileConfigured;
  final double incentivePercentage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: AppColors.success,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ESTIMATED MONTHLY EARNINGS',
            style: AppTypography.labelSmall(color: AppColors.success),
          ),
          const SizedBox(height: 8),
          Text(
            CurrencyFormatter.formatIdr(estimatedTotalCents),
            style: AppTypography.headlineLarge(color: textColor)
                .copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          Text(
            isProfileConfigured
                ? 'Includes configured base salary (${incentivePercentage.toStringAsFixed(1)}% incentive rate), job completion incentives, and audited performance adjustments.'
                : 'Includes accrued job completion incentives and audited performance adjustments. Base salary pending Admin configuration.',
            style: AppTypography.bodySmall(color: secondaryColor),
          ),
        ],
      ),
    );
  }
}

/// Three-card row breaking down Base Salary, Accrued Incentives, and Net Adjustments.
class MechanicEarningsMetricsRow extends StatelessWidget {
  const MechanicEarningsMetricsRow({
    super.key,
    required this.isProfileConfigured,
    required this.baseSalaryCents,
    required this.totalIncentivesCents,
    required this.netAdjustmentsCents,
  });

  final bool isProfileConfigured;
  final int baseSalaryCents;
  final int totalIncentivesCents;
  final int netAdjustmentsCents;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth =
            constraints.maxWidth < 600 ? constraints.maxWidth : (constraints.maxWidth - 24) / 3;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _MetricCard(
              label: 'BASE SALARY',
              value: isProfileConfigured
                  ? CurrencyFormatter.formatIdr(baseSalaryCents)
                  : 'Not Configured',
              accent: isProfileConfigured ? AppColors.info : AppColors.warning,
              width: cardWidth,
            ),
            _MetricCard(
              label: 'ACCRUED INCENTIVES',
              value: CurrencyFormatter.formatIdr(totalIncentivesCents),
              accent: AppColors.success,
              width: cardWidth,
            ),
            _MetricCard(
              label: 'NET ADJUSTMENTS',
              value:
                  '${netAdjustmentsCents >= 0 ? "+" : ""}${CurrencyFormatter.formatIdr(netAdjustmentsCents)}',
              accent: netAdjustmentsCents >= 0 ? AppColors.info : AppColors.accentRed,
              width: cardWidth,
            ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.accent,
    required this.width,
  });

  final String label;
  final String value;
  final Color accent;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: PitCard(
        accentBorderLeft: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.telemetrySmall(color: accent, fontWeight: FontWeight.w700)
                  .copyWith(fontSize: 11),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTypography.headlineSmall().copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ledger row card for one completed operation incentive allocation.
class MechanicAllocationCard extends StatelessWidget {
  const MechanicAllocationCard({super.key, required this.allocation});

  final MechanicEarningAllocation allocation;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final statusRaw = (allocation.earningStatus ?? 'accrued').toLowerCase();
    final statusType = switch (statusRaw) {
      'paid' => StatusBadgeType.success,
      'approved' => StatusBadgeType.info,
      _ => StatusBadgeType.warning,
    };
    final roleLabel = allocation.isLead ? 'LEAD' : 'HELPER';
    final shareFormatted = allocation.sharePercentage % 1 == 0
        ? allocation.sharePercentage.toStringAsFixed(0)
        : allocation.sharePercentage.toStringAsFixed(1);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PitCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  allocation.taskTitle ?? 'Operation',
                  style: AppTypography.labelMedium(color: textColor)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                StatusBadge(label: statusRaw.toUpperCase(), type: statusType),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text(
                  '${allocation.orderNumber ?? "Service Order"} • $roleLabel ($shareFormatted%)',
                  style: AppTypography.bodySmall(color: secondaryColor),
                ),
                Text(
                  CurrencyFormatter.formatIdr(allocation.allocatedCents),
                  style: AppTypography.telemetryMedium(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Row card for one audited payroll bonus or deduction adjustment.
class MechanicAdjustmentCard extends StatelessWidget {
  const MechanicAdjustmentCard({super.key, required this.adjustment});

  final MechanicPayrollAdjustment adjustment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final accent = adjustment.isDeduction ? AppColors.accentRed : AppColors.success;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PitCard(
        accentBorderLeft: accent,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                StatusBadge(
                  label: adjustment.adjustmentType.toUpperCase(),
                  color: accent,
                ),
                Text(
                  adjustment.reason,
                  style: AppTypography.bodySmall(color: textColor)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
            Text(
              '${adjustment.isDeduction ? "-" : "+"}${CurrencyFormatter.formatIdr(adjustment.amountCents)}',
              style: AppTypography.telemetryMedium(color: accent, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}
