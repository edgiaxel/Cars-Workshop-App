import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../models/workshop_metrics_model.dart';
import 'admin_channel_analytics_cards.dart';

/// Error state card shown when daily or monthly analytics fail to load.
class AdminReportsErrorCard extends StatelessWidget {
  const AdminReportsErrorCard({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              color: AppColors.danger,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'Failed to Load Workshop Analytics',
              style: AppTypography.headlineSmall(color: textColor),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium(color: subtextColor),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(140, 44),
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Daily operations tab showing single-day KPI cards, receivables, bay capacity, and closed orders.
class AdminReportsDailyTab extends StatelessWidget {
  const AdminReportsDailyTab({
    super.key,
    required this.metrics,
    required this.dateLabel,
    required this.onRefresh,
    required this.onPrevDay,
    required this.onToday,
    required this.onNextDay,
  });

  final WorkshopDailyMetrics? metrics;
  final String dateLabel;
  final Future<void> Function() onRefresh;
  final VoidCallback onPrevDay;
  final VoidCallback onToday;
  final VoidCallback onNextDay;

  @override
  Widget build(BuildContext context) {
    final daily = metrics;
    if (daily == null) {
      return const Center(child: Text('No daily data available'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIVE WORKSHOP OVERVIEW',
                    style: AppTypography.telemetrySmall(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Date: $dateLabel (WIB)',
                    style: AppTypography.bodySmall(color: subtextColor),
                  ),
                ],
              ),
              AdminReportsPeriodSwitcher(
                prevKey: const Key('btn_daily_prev_day'),
                resetKey: const Key('btn_daily_today'),
                nextKey: const Key('btn_daily_next_day'),
                resetLabel: 'Today',
                borderColor: borderColor,
                onPrev: onPrevDay,
                onReset: onToday,
                onNext: onNextDay,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = constraints.maxWidth < 520
                  ? constraints.maxWidth
                  : 240.0;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'ACTIVE SERVICE ORDERS',
                    value: '${daily.activeOrdersCount}',
                    subtitle: 'In intake, repair or QC',
                    icon: Icons.directions_car,
                    accentColor: AppColors.info,
                    cardKey: 'card_active_orders',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'COMPLETED TODAY',
                    value: '${daily.completedTodayCount}',
                    subtitle: 'Ready for delivery or closed',
                    icon: Icons.check_circle_outline,
                    accentColor: AppColors.success,
                    cardKey: 'card_completed_today',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'BAY OCCUPANCY',
                    value: '${daily.bayOccupancyRate.toStringAsFixed(1)}%',
                    subtitle:
                        '${daily.baysOccupied} of ${daily.totalBays} active bays',
                    icon: Icons.garage,
                    accentColor: daily.bayOccupancyRate > 80.0
                        ? AppColors.warning
                        : AppColors.accentRed,
                    cardKey: 'card_bay_occupancy',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'SETTLED REVENUE TODAY',
                    value: CurrencyFormatter.formatIdr(daily.settledRevenueCents),
                    subtitle: 'Cash, Card, QRIS settled',
                    icon: Icons.payments_outlined,
                    accentColor: AppColors.success,
                    cardKey: 'card_settled_revenue',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),
          PitCard(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.warning,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL OUTSTANDING RECEIVABLES',
                            style: AppTypography.telemetrySmall(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatIdr(
                              daily.outstandingReceivablesCents,
                            ),
                            key: const Key('text_outstanding_receivables'),
                            style: AppTypography.headlineMedium(color: textColor),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Issued invoices pending full settlement from customers',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const StatusBadge(
                  label: 'Pending Settlement',
                  type: StatusBadgeType.warning,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          PitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BAY CAPACITY & OCCUPANCY METRIC',
                  style: AppTypography.telemetrySmall(
                    color: subtextColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (daily.totalBays > 0)
                        ? (daily.baysOccupied / daily.totalBays).clamp(0.0, 1.0)
                        : 0.0,
                    minHeight: 12,
                    backgroundColor: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      daily.bayOccupancyRate > 80.0
                          ? AppColors.warning
                          : AppColors.accentRed,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${daily.baysOccupied} Bays Engaged',
                        style: AppTypography.bodySmall(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${daily.totalBays - daily.baysOccupied} Bays Available',
                        style: AppTypography.bodySmall(
                          color: AppColors.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          AdminChannelMixCard(
            key: const Key('daily_channel_mix_card'),
            channelBreakdown: daily.channelBreakdown,
            approvalSummary: daily.approvalChannelSummary,
          ),
          if (daily.paymentMethodBreakdown.isNotEmpty) ...[
            const SizedBox(height: 20),
            AdminPaymentChannelCard(
              key: const Key('daily_payment_channel_card'),
              methods: daily.paymentMethodBreakdown,
            ),
          ],
          const SizedBox(height: 20),
          AdminCompletedOrdersSection(
            orders: daily.completedOrders,
            sectionKey: const Key('daily_completed_orders_section'),
            emptyMessage:
                'No completed or handed over service orders recorded for $dateLabel.',
          ),
        ],
      ),
      ),
    );
  }
}

/// Monthly financials tab showing revenue/COGS/margin KPIs, top parts, mechanic workload, and closed orders.
class AdminReportsMonthlyTab extends StatelessWidget {
  const AdminReportsMonthlyTab({
    super.key,
    required this.metrics,
    required this.monthLabel,
    required this.monthRangeLabel,
    required this.onRefresh,
    required this.onPrevMonth,
    required this.onCurrentMonth,
    required this.onNextMonth,
  });

  final WorkshopMonthlyMetrics? metrics;
  final String monthLabel;
  final String monthRangeLabel;
  final Future<void> Function() onRefresh;
  final VoidCallback onPrevMonth;
  final VoidCallback onCurrentMonth;
  final VoidCallback onNextMonth;

  @override
  Widget build(BuildContext context) {
    final monthly = metrics;
    if (monthly == null) {
      return const Center(child: Text('No monthly data available'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MONTHLY FINANCIAL PERFORMANCE',
                    style: AppTypography.telemetrySmall(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    monthRangeLabel,
                    style: AppTypography.bodySmall(color: subtextColor),
                  ),
                ],
              ),
              AdminReportsPeriodSwitcher(
                prevKey: const Key('btn_monthly_prev_month'),
                resetKey: const Key('btn_monthly_current_month'),
                nextKey: const Key('btn_monthly_next_month'),
                resetLabel: 'Current Month',
                borderColor: borderColor,
                onPrev: onPrevMonth,
                onReset: onCurrentMonth,
                onNext: onNextMonth,
              ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = constraints.maxWidth < 520
                  ? constraints.maxWidth
                  : 240.0;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'ORDERS COMPLETED',
                    value: '${monthly.totalOrdersCompleted}',
                    subtitle: 'Delivered in selected month',
                    icon: Icons.task_alt,
                    accentColor: AppColors.info,
                    cardKey: 'card_monthly_completed',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'GROSS SETTLED REVENUE',
                    value:
                        CurrencyFormatter.formatIdr(monthly.grossRevenueCents),
                    subtitle: 'Total settled payments',
                    icon: Icons.monetization_on_outlined,
                    accentColor: AppColors.success,
                    cardKey: 'card_gross_revenue',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'PARTS COGS CONSUMED',
                    value: CurrencyFormatter.formatIdr(monthly.partsCogsCents),
                    subtitle: 'Direct inventory cost',
                    icon: Icons.inventory_2_outlined,
                    accentColor: AppColors.warning,
                    cardKey: 'card_parts_cogs',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'LABOR REVENUE',
                    value:
                        CurrencyFormatter.formatIdr(monthly.laborRevenueCents),
                    subtitle: 'Service operations total',
                    icon: Icons.handyman_outlined,
                    accentColor: AppColors.accentRed,
                    cardKey: 'card_labor_revenue',
                  ),
                  _ReportMetricCard(
                    width: cardWidth,
                    title: 'GROSS MARGIN',
                    value:
                        CurrencyFormatter.formatIdr(monthly.grossMarginCents),
                    subtitle:
                        'Margin Rate: ${monthly.grossMarginPercentage.toStringAsFixed(1)}%',
                    icon: Icons.trending_up,
                    accentColor: AppColors.success,
                    cardKey: 'card_gross_margin',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          AdminChannelMixCard(
            key: const Key('monthly_channel_mix_card'),
            channelBreakdown: monthly.channelBreakdown,
            approvalSummary: monthly.approvalChannelSummary,
          ),
          const SizedBox(height: 20),
          AdminPaymentChannelCard(
            key: const Key('monthly_payment_channel_card'),
            methods: monthly.paymentMethodBreakdown,
          ),
          const SizedBox(height: 20),
          _TopConsumedPartsCard(
            parts: monthly.topConsumedParts,
            textColor: textColor,
            subtextColor: subtextColor,
            borderColor: borderColor,
          ),
          const SizedBox(height: 20),
          _MechanicWorkloadCard(
            workload: monthly.mechanicWorkload,
            isDark: isDark,
            textColor: textColor,
            subtextColor: subtextColor,
            borderColor: borderColor,
          ),
          const SizedBox(height: 20),
          AdminCompletedOrdersSection(
            orders: monthly.completedOrders,
            sectionKey: const Key('monthly_completed_orders_section'),
            emptyMessage:
                'No completed or handed over service orders recorded for $monthLabel.',
          ),
        ],
      ),
      ),
    );
  }
}

class _TopConsumedPartsCard extends StatelessWidget {
  const _TopConsumedPartsCard({
    required this.parts,
    required this.textColor,
    required this.subtextColor,
    required this.borderColor,
  });

  final List<TopPartMetric> parts;
  final Color textColor;
  final Color subtextColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.star_outline,
                color: AppColors.accentRed,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'TOP CONSUMED PARTS (BY VOLUME & COGS)',
                  style: AppTypography.telemetrySmall(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (parts.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No parts consumption recorded for this period',
                  style: AppTypography.bodyMedium(color: subtextColor),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: parts.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 16, color: borderColor),
              itemBuilder: (context, index) {
                final item = parts[index];
                return Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.accentRed.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${index + 1}',
                        style: AppTypography.labelMedium(
                          color: AppColors.accentRed,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: AppTypography.labelLarge(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            'SKU: ${item.sku}',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${item.unitsConsumed} units',
                          style: AppTypography.labelMedium(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'COGS: ${CurrencyFormatter.formatIdr(item.totalCogsCents)}',
                          style: AppTypography.bodySmall(color: subtextColor),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MechanicWorkloadCard extends StatelessWidget {
  const _MechanicWorkloadCard({
    required this.workload,
    required this.isDark,
    required this.textColor,
    required this.subtextColor,
    required this.borderColor,
  });

  final List<MechanicWorkloadMetric> workload;
  final bool isDark;
  final Color textColor;
  final Color subtextColor;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.engineering_outlined,
                color: AppColors.accentRed,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MECHANIC WORKLOAD & INCENTIVE ALLOCATION',
                  style: AppTypography.telemetrySmall(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (workload.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No mechanic workload recorded for this period',
                  style: AppTypography.bodyMedium(color: subtextColor),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: workload.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 16, color: borderColor),
              itemBuilder: (context, index) {
                final item = workload[index];
                return Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: isDark
                          ? AppColors.surfaceElevatedDark
                          : AppColors.surfaceElevatedLight,
                      child: Text(
                        item.fullName.isNotEmpty
                            ? item.fullName[0].toUpperCase()
                            : 'M',
                        style: TextStyle(
                          color: textColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.fullName,
                            style: AppTypography.labelLarge(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${item.completedTasksCount} operations completed',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        CurrencyFormatter.formatIdr(item.totalIncentiveCents),
                        style: AppTypography.labelMedium(
                          color: AppColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

/// Reusable date or month navigation button strip for daily and monthly reports.
class AdminReportsPeriodSwitcher extends StatelessWidget {
  const AdminReportsPeriodSwitcher({
    super.key,
    required this.prevKey,
    required this.resetKey,
    required this.nextKey,
    required this.resetLabel,
    required this.borderColor,
    required this.onPrev,
    required this.onReset,
    required this.onNext,
  });

  final Key prevKey;
  final Key resetKey;
  final Key nextKey;
  final String resetLabel;
  final Color borderColor;
  final VoidCallback onPrev;
  final VoidCallback onReset;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton(
          key: prevKey,
          onPressed: onPrev,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            side: BorderSide(color: borderColor),
          ),
          child: const Icon(Icons.chevron_left, size: 20),
        ),
        OutlinedButton(
          key: resetKey,
          onPressed: onReset,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            side: BorderSide(color: borderColor),
          ),
          child: Text(resetLabel),
        ),
        OutlinedButton(
          key: nextKey,
          onPressed: onNext,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            side: BorderSide(color: borderColor),
          ),
          child: const Icon(Icons.chevron_right, size: 20),
        ),
      ],
    );
  }
}

/// Completed and handed-over orders list shared across daily and monthly report tabs.
class AdminCompletedOrdersSection extends StatefulWidget {
  const AdminCompletedOrdersSection({
    super.key,
    required this.orders,
    required this.sectionKey,
    required this.emptyMessage,
  });

  final List<CompletedOrderSummary> orders;
  final Key sectionKey;
  final String emptyMessage;

  @override
  State<AdminCompletedOrdersSection> createState() =>
      _AdminCompletedOrdersSectionState();
}

class _AdminCompletedOrdersSectionState
    extends State<AdminCompletedOrdersSection> {
  String _selectedChannel = 'all';

  StatusBadgeType _channelBadgeType(String channel) {
    switch (channel) {
      case 'walk_in':
        return StatusBadgeType.warning;
      case 'registered_admin':
        return StatusBadgeType.info;
      case 'registered_app':
        return StatusBadgeType.success;
      default:
        return StatusBadgeType.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    final hasChannelData =
        widget.orders.any((o) => o.transactionChannel.isNotEmpty);
    final filteredOrders = (!hasChannelData || _selectedChannel == 'all')
        ? widget.orders
        : widget.orders
            .where((o) => o.transactionChannel == _selectedChannel)
            .toList();

    return PitCard(
      key: widget.sectionKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.assignment_turned_in_outlined,
                    color: AppColors.accentRed,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'COMPLETED & HANDED OVER ORDERS',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label: '${filteredOrders.length} ORDERS',
                type: filteredOrders.isNotEmpty
                    ? StatusBadgeType.success
                    : StatusBadgeType.neutral,
              ),
            ],
          ),
          if (hasChannelData) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in const [
                  ('all', 'All Channels'),
                  ('walk_in', 'Walk-in'),
                  ('registered_admin', 'Registered Counter'),
                  ('registered_app', 'Registered App'),
                ])
                  FilterChip(
                    key: Key('chip_orders_filter_${entry.$1}'),
                    label: Text(entry.$2),
                    selected: _selectedChannel == entry.$1,
                    onSelected: (_) {
                      setState(() => _selectedChannel = entry.$1);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          if (filteredOrders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 36,
                      color: subtextColor,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.orders.isEmpty
                          ? widget.emptyMessage
                          : 'No completed orders match the selected channel.',
                      style: AppTypography.bodyMedium(color: subtextColor),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredOrders.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 18, color: borderColor),
              itemBuilder: (context, index) {
                final order = filteredOrders[index];
                final isFullyPaid = order.hasInvoice &&
                    order.amountPaidCents >= order.totalAmountCents;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          order.orderNumber,
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.plateBackground,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            order.licensePlate,
                            style: AppTypography.telemetrySmall(
                              color: AppColors.plateText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: order.status.toUpperCase(),
                          type: order.isClosed
                              ? StatusBadgeType.success
                              : StatusBadgeType.info,
                        ),
                        if (order.channelBadgeLabel.isNotEmpty)
                          StatusBadge(
                            label: order.channelBadgeLabel,
                            type: _channelBadgeType(order.transactionChannel),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${order.vehicleLabel} • Customer: ${order.customerName}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          order.hasInvoice
                              ? 'Invoice: ${order.invoiceNumber}'
                              : 'Invoice: Not issued yet',
                          style: AppTypography.telemetrySmall(
                            color: order.hasInvoice
                                ? textColor
                                : AppColors.warning,
                          ),
                        ),
                        if (order.hasInvoice)
                          Text(
                            'Paid ${CurrencyFormatter.formatIdr(order.amountPaidCents)} / ${CurrencyFormatter.formatIdr(order.totalAmountCents)}',
                            style: AppTypography.telemetrySmall(
                              color: isFullyPaid
                                  ? AppColors.success
                                  : AppColors.warning,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ReportMetricCard extends StatelessWidget {
  const _ReportMetricCard({
    this.width = 240,
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.cardKey,
  });

  final double width;
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final String cardKey;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return SizedBox(
      width: width,
      child: PitCard(
        key: Key(cardKey),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.telemetrySmall(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: accentColor, size: 20),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: AppTypography.headlineMedium(color: textColor),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: AppTypography.bodySmall(color: subtextColor),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
