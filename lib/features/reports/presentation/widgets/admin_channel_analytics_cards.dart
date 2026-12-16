import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../models/workshop_metrics_model.dart';

/// Analytics card separating Walk-in (Admin Counter), Registered (Admin Counter), and Registered (Customer App) activity.
class AdminChannelMixCard extends StatelessWidget {
  const AdminChannelMixCard({
    super.key,
    required this.channelBreakdown,
    required this.approvalSummary,
  });

  final ChannelBreakdown channelBreakdown;
  final ApprovalChannelSummary approvalSummary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.alt_route_outlined,
                color: AppColors.accentRed,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CUSTOMER & TRANSACTION CHANNEL MIX',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Walk-in counter vs registered counter vs registered customer app.',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (!channelBreakdown.hasData && approvalSummary.totalCount == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'No channel transactions recorded for this period.',
                  style: AppTypography.bodyMedium(color: subtextColor),
                ),
              ),
            )
          else ...[
            if (channelBreakdown.hasData) ...[
              _ChannelShareBar(
                breakdown: channelBreakdown,
                isDark: isDark,
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final segments = [
                    _SegmentTile(
                      key: const Key('channel_segment_walk_in'),
                      title: 'Walk-in (Admin Counter)',
                      subtitle: 'No app account',
                      accentColor: AppColors.warning,
                      metric: channelBreakdown.walkIn,
                      orderSharePct: channelBreakdown
                          .orderSharePercent(channelBreakdown.walkIn),
                      revenueSharePct: channelBreakdown
                          .revenueSharePercent(channelBreakdown.walkIn),
                      isDark: isDark,
                      textColor: textColor,
                      subtextColor: subtextColor,
                      borderColor: borderColor,
                    ),
                    _SegmentTile(
                      key: const Key('channel_segment_registered_admin'),
                      title: 'Registered (Admin Counter)',
                      subtitle: 'Handled in cashier',
                      accentColor: AppColors.info,
                      metric: channelBreakdown.registeredAdmin,
                      orderSharePct: channelBreakdown
                          .orderSharePercent(channelBreakdown.registeredAdmin),
                      revenueSharePct: channelBreakdown.revenueSharePercent(
                        channelBreakdown.registeredAdmin,
                      ),
                      isDark: isDark,
                      textColor: textColor,
                      subtextColor: subtextColor,
                      borderColor: borderColor,
                    ),
                    _SegmentTile(
                      key: const Key('channel_segment_registered_app'),
                      title: 'Registered (Customer App)',
                      subtitle: 'Booked, approved, or paid in app',
                      accentColor: AppColors.success,
                      metric: channelBreakdown.registeredApp,
                      orderSharePct: channelBreakdown
                          .orderSharePercent(channelBreakdown.registeredApp),
                      revenueSharePct: channelBreakdown
                          .revenueSharePercent(channelBreakdown.registeredApp),
                      isDark: isDark,
                      textColor: textColor,
                      subtextColor: subtextColor,
                      borderColor: borderColor,
                    ),
                  ];

                  if (constraints.maxWidth < 720) {
                    return Column(
                      children: [
                        for (var i = 0; i < segments.length; i++) ...[
                          segments[i],
                          if (i < segments.length - 1)
                            const SizedBox(height: 10),
                        ],
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < segments.length; i++) ...[
                        Expanded(child: segments[i]),
                        if (i < segments.length - 1) const SizedBox(width: 12),
                      ],
                    ],
                  );
                },
              ),
            ],
            if (approvalSummary.totalCount > 0) ...[
              const SizedBox(height: 14),
              _ApprovalSplitStrip(
                summary: approvalSummary,
                isDark: isDark,
                textColor: textColor,
                subtextColor: subtextColor,
                borderColor: borderColor,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// Analytics card showing settled revenue split by payment method and Admin Cashier vs Customer App channel.
class AdminPaymentChannelCard extends StatelessWidget {
  const AdminPaymentChannelCard({
    super.key,
    required this.methods,
  });

  final List<PaymentMethodChannelMetric> methods;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    final totalAdminCents =
        methods.fold<int>(0, (sum, m) => sum + m.adminCounterCents);
    final totalAppCents =
        methods.fold<int>(0, (sum, m) => sum + m.customerAppCents);
    final grandTotal = totalAdminCents + totalAppCents;
    final adminPct =
        grandTotal > 0 ? (totalAdminCents / grandTotal) * 100.0 : 0.0;
    final appPct = grandTotal > 0 ? (totalAppCents / grandTotal) * 100.0 : 0.0;

    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.point_of_sale_outlined,
                color: AppColors.accentRed,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PAYMENT METHOD & SETTLEMENT CHANNEL',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Admin cashier settlement compared with customer app online payment.',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (methods.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  'No settled payments recorded for this period.',
                  style: AppTypography.bodyMedium(color: subtextColor),
                ),
              ),
            )
          else ...[
            Container(
              padding: AppSpacing.p12,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.surfaceElevatedDark
                    : AppColors.surfaceElevatedLight,
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: borderColor),
              ),
              child: Wrap(
                spacing: 20,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  _ChannelTotalLabel(
                    dotColor: AppColors.info,
                    label: 'Admin Cashier',
                    value:
                        '${CurrencyFormatter.formatIdr(totalAdminCents)} (${adminPct.toStringAsFixed(0)}%)',
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                  _ChannelTotalLabel(
                    dotColor: AppColors.success,
                    label: 'Customer App',
                    value:
                        '${CurrencyFormatter.formatIdr(totalAppCents)} (${appPct.toStringAsFixed(0)}%)',
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: methods.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 16, color: borderColor),
              itemBuilder: (context, index) {
                final m = methods[index];
                return Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          m.displayMethod,
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${m.count} transactions • Admin ${CurrencyFormatter.formatIdr(m.adminCounterCents)} | App ${CurrencyFormatter.formatIdr(m.customerAppCents)}',
                          style: AppTypography.bodySmall(color: subtextColor),
                        ),
                      ],
                    ),
                    Text(
                      CurrencyFormatter.formatIdr(m.totalCents),
                      style: AppTypography.telemetryMedium(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _ChannelShareBar extends StatelessWidget {
  const _ChannelShareBar({
    required this.breakdown,
    required this.isDark,
  });

  final ChannelBreakdown breakdown;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final useRevenue = breakdown.totalRevenueCents > 0;
    final walkInWeight = useRevenue
        ? breakdown.walkIn.settledRevenueCents
        : breakdown.walkIn.ordersCount;
    final regAdminWeight = useRevenue
        ? breakdown.registeredAdmin.settledRevenueCents
        : breakdown.registeredAdmin.ordersCount;
    final regAppWeight = useRevenue
        ? breakdown.registeredApp.settledRevenueCents
        : breakdown.registeredApp.ordersCount;
    final total = walkInWeight + regAdminWeight + regAppWeight;

    if (total <= 0) return const SizedBox.shrink();

    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        height: 12,
        child: Row(
          children: [
            if (walkInWeight > 0)
              Expanded(
                flex: walkInWeight,
                child: Container(color: AppColors.warning),
              ),
            if (regAdminWeight > 0)
              Expanded(
                flex: regAdminWeight,
                child: Container(color: AppColors.info),
              ),
            if (regAppWeight > 0)
              Expanded(
                flex: regAppWeight,
                child: Container(color: AppColors.success),
              ),
          ],
        ),
      ),
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.metric,
    required this.orderSharePct,
    required this.revenueSharePct,
    required this.isDark,
    required this.textColor,
    required this.subtextColor,
    required this.borderColor,
  });

  final String title;
  final String subtitle;
  final Color accentColor;
  final ChannelSegmentMetric metric;
  final double orderSharePct;
  final double revenueSharePct;
  final bool isDark;
  final Color textColor;
  final Color subtextColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppSpacing.p12,
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surfaceElevatedDark
            : AppColors.surfaceElevatedLight,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.labelLarge(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTypography.bodySmall(color: subtextColor)),
          const SizedBox(height: 10),
          Text(
            CurrencyFormatter.formatIdr(metric.settledRevenueCents),
            style: AppTypography.headlineSmall(color: textColor),
          ),
          const SizedBox(height: 4),
          Text(
            '${metric.ordersCount} orders (${orderSharePct.toStringAsFixed(0)}%) • ${metric.completedOrdersCount} completed',
            style: AppTypography.bodySmall(color: subtextColor),
          ),
          const SizedBox(height: 2),
          Text(
            'Revenue Share: ${revenueSharePct.toStringAsFixed(1)}% • Avg: ${CurrencyFormatter.formatIdr(metric.averageTicketCents)}',
            style: AppTypography.telemetrySmall(
              color: accentColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ApprovalSplitStrip extends StatelessWidget {
  const _ApprovalSplitStrip({
    required this.summary,
    required this.isDark,
    required this.textColor,
    required this.subtextColor,
    required this.borderColor,
  });

  final ApprovalChannelSummary summary;
  final bool isDark;
  final Color textColor;
  final Color subtextColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: AppSpacing.p12,
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.surfaceElevatedDark
            : AppColors.surfaceElevatedLight,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'ESTIMATE APPROVAL CHANNEL',
            style: AppTypography.telemetrySmall(
              color: subtextColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _ChannelTotalLabel(
                dotColor: AppColors.info,
                label: 'Admin Counter',
                value: '${summary.adminCounterCount} approvals',
                textColor: textColor,
                subtextColor: subtextColor,
              ),
              _ChannelTotalLabel(
                dotColor: AppColors.success,
                label: 'Customer App',
                value: '${summary.customerAppCount} approvals',
                textColor: textColor,
                subtextColor: subtextColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ChannelTotalLabel extends StatelessWidget {
  const _ChannelTotalLabel({
    required this.dotColor,
    required this.label,
    required this.value,
    required this.textColor,
    required this.subtextColor,
  });

  final Color dotColor;
  final String label;
  final String value;
  final Color textColor;
  final Color subtextColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text.rich(
            TextSpan(
              text: '$label: ',
              style: AppTypography.bodySmall(color: subtextColor),
              children: [
                TextSpan(
                  text: value,
                  style: AppTypography.labelMedium(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
