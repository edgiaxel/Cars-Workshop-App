import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/customer_tracking/models/customer_tracking_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Shared service template tag badge used on tracking header and history cards.
class TrackingTemplateBadge extends StatelessWidget {
  const TrackingTemplateBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? AppColors.infoDark : AppColors.info;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_outlined, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: AppTypography.labelSmall(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Choice-chip bar shown when the customer has multiple orders to inspect.
class TrackingMultiOrderSelector extends StatelessWidget {
  const TrackingMultiOrderSelector({
    super.key,
    required this.orders,
    required this.selectedOrderId,
    required this.onSelectOrder,
  });

  final List<CustomerServiceOrderHistoryItem> orders;
  final String? selectedOrderId;
  final ValueChanged<String> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      key: const Key('tracking_multi_order_selector'),
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.swap_horiz, size: 18, color: AppColors.accentRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'SELECT SERVICE ORDER TO INSPECT (${orders.length})',
                  style: AppTypography.telemetrySmall(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: orders.map((order) {
              final isSelected = selectedOrderId == order.id;
              return ChoiceChip(
                key: Key('tracking_order_chip_${order.id}'),
                selected: isSelected,
                label: Text(
                  '${order.orderNumber} (${order.licensePlate ?? '-'}) - ${order.statusLabel}',
                  style: AppTypography.labelSmall(
                    color: isSelected ? Colors.white : textColor,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                selectedColor: AppColors.accentRed,
                onSelected: (_) => onSelectOrder(order.id),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// Top telemetry card showing vehicle name, plate, service order number, and odometer.
class TrackingVehicleHeaderCard extends StatelessWidget {
  const TrackingVehicleHeaderCard({super.key, required this.summary});

  final CustomerTrackingSummary summary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    final make = summary.vehicleMake ?? 'Vehicle';
    final model = summary.vehicleModel ?? '';
    final plate = summary.licensePlate ?? 'NO PLATE';
    final orderNum = summary.orderNumber ?? 'SO-ACTIVE';

    return PitCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.accentRed.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(color: AppColors.accentRed.withValues(alpha: 0.3)),
                ),
                child: const Icon(Icons.directions_car, color: AppColors.accentRed, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('$make $model', style: AppTypography.headlineSmall(color: textColor)),
                        StatusBadge(
                          label: (summary.status ?? 'in_progress').toUpperCase(),
                          type: summary.status == 'completed' || summary.status == 'closed'
                              ? StatusBadgeType.success
                              : StatusBadgeType.inProgress,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppColors.surfaceElevatedDark
                                : AppColors.surfaceElevatedLight,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: borderColor),
                          ),
                          child: Text(
                            plate,
                            style: AppTypography.telemetrySmall(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Text('Order: $orderNum', style: AppTypography.bodySmall(color: subtextColor)),
                      ],
                    ),
                    if (summary.serviceTemplateName != null &&
                        summary.serviceTemplateName!.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      TrackingTemplateBadge(
                        key: const Key('badge_tracking_service_template'),
                        label: summary.serviceTemplateName!.trim(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (summary.mileageKm != null) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, thickness: 1),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.speed, size: 16, color: subtextColor),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Recorded Odometer: ${summary.mileageKm} KM',
                    style: AppTypography.telemetrySmall(color: subtextColor),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Guidance banner shown for `estimate_approved` and `completed` stages.
class TrackingStageGuidanceBanner extends StatelessWidget {
  const TrackingStageGuidanceBanner({super.key, required this.status});

  final String? status;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final isCompleted = status == 'completed';
    final bannerColor = isCompleted
        ? (isDark ? AppColors.successDark : AppColors.success)
        : (isDark ? AppColors.infoDark : AppColors.info);

    return PitCard(
      key: const Key('banner_tracking_stage_guidance'),
      accentBorderLeft: bannerColor,
      color: bannerColor.withValues(alpha: 0.1),
      borderColor: bannerColor.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isCompleted ? Icons.verified_outlined : Icons.schedule_send_outlined,
            color: bannerColor,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isCompleted
                      ? 'QC Passed - Ready for Invoice & Vehicle Handover'
                      : 'Estimate Approved - Waiting for Workshop Dispatch',
                  style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  isCompleted
                      ? 'Quality control inspection passed. Settle your invoice and prepare for vehicle handover.'
                      : 'Your repair authorization is recorded. Our workshop lead will assign a bay and mechanic shortly.',
                  style: AppTypography.bodySmall(color: subtextColor),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vertical 8-stage workshop progress timeline card.
class TrackingLifecycleStepperCard extends StatelessWidget {
  const TrackingLifecycleStepperCard({super.key, required this.summary});

  final CustomerTrackingSummary summary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'Service Workflow Progress',
                  style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Stage ${summary.currentStageIndex + 1} of 8',
                style: AppTypography.telemetrySmall(color: AppColors.accentRed),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: summary.timeline.length,
            itemBuilder: (_, index) {
              final stage = summary.timeline[index];
              final isLast = index == summary.timeline.length - 1;
              final dotColor = stage.completed
                  ? AppColors.success
                  : stage.active
                      ? AppColors.accentRed
                      : borderColor;

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: stage.completed
                                ? AppColors.success
                                : stage.active
                                    ? AppColors.accentRed
                                    : (isDark
                                        ? AppColors.surfaceElevatedDark
                                        : AppColors.surfaceElevatedLight),
                            border: Border.all(color: dotColor, width: 2),
                          ),
                          child: Center(
                            child: stage.completed
                                ? const Icon(Icons.check, size: 12, color: Colors.white)
                                : stage.active
                                    ? Container(
                                        width: 8,
                                        height: 8,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        '${index + 1}',
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: subtextColor,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                          ),
                        ),
                        if (!isLast)
                          Expanded(
                            child: Container(
                              width: 2,
                              color: stage.completed ? AppColors.success : borderColor,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              stage.stage,
                              style: AppTypography.bodyMedium(
                                color: stage.active || stage.completed ? textColor : subtextColor,
                                fontWeight: stage.active ? FontWeight.w700 : FontWeight.w500,
                              ),
                            ),
                            if (stage.active)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  'Current workshop stage in progress',
                                  style: AppTypography.telemetrySmall(color: AppColors.accentRed),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Quick action card linking to Invoices when an invoice exists or stage >= 6.
class TrackingInvoiceActionCard extends StatelessWidget {
  const TrackingInvoiceActionCard({super.key, required this.summary});

  final CustomerTrackingSummary summary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final balance = summary.outstandingBalanceCents ?? 0;
    final total = summary.totalAmountCents ?? 0;
    final isPaid = balance == 0 && total > 0;

    return PitCard(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 400;
          final infoRow = Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (isPaid ? AppColors.success : AppColors.warning).withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                ),
                child: Icon(
                  isPaid ? Icons.check_circle_outline : Icons.receipt_long,
                  color: isPaid ? AppColors.success : AppColors.warning,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPaid ? 'Invoice Settled' : 'Invoice Ready for Payment',
                      style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isPaid
                          ? 'Total paid: ${CurrencyFormatter.formatIdr(total)}'
                          : 'Outstanding balance: ${CurrencyFormatter.formatIdr(balance)}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
              ),
            ],
          );
          final cta = ElevatedButton(
            onPressed: () => context.go(RoutePaths.customerInvoices),
            style: ElevatedButton.styleFrom(
              backgroundColor: isPaid ? AppColors.graphitePrimary : AppColors.racingRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 44),
            ),
            child: Text(isPaid ? 'View Receipt' : 'Pay Now'),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [infoRow, const SizedBox(height: 12), cta],
            );
          }
          return Row(children: [Expanded(child: infoRow), const SizedBox(width: 12), cta]);
        },
      ),
    );
  }
}

/// Quick action card linking to Estimate Review when an estimate awaits decision.
class TrackingEstimateActionCard extends StatelessWidget {
  const TrackingEstimateActionCard({super.key, required this.summary});

  final CustomerTrackingSummary summary;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final isSupplementary = summary.pendingEstimateIsSupplementary;
    final accentColor = isSupplementary ? AppColors.warning : AppColors.info;

    final actionButton = ElevatedButton(
      key: const Key('btn_review_approve_estimate'),
      onPressed: () {
        final pendingEstId = summary.pendingEstimateId;
        if (pendingEstId != null && pendingEstId.isNotEmpty) {
          context.go('${RoutePaths.customerEstimateApproval}?estimateId=$pendingEstId');
        } else {
          context.go('${RoutePaths.customerEstimateApproval}?orderId=${summary.orderId}');
        }
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accentRed,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 44),
      ),
      child: const Text('Review & Approve Estimate'),
    );

    return PitCard(
      key: const Key('card_estimate_action'),
      padding: const EdgeInsets.all(16),
      accentBorderLeft: accentColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 460;
          final headerRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                ),
                child: Icon(Icons.assignment_turned_in_outlined, color: accentColor, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isSupplementary
                          ? 'Supplementary Estimate Awaiting Authorization'
                          : 'Diagnostic Estimate Awaiting Approval',
                      style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isSupplementary
                          ? 'Additional work discovered during active repair requires your approval.'
                          : 'Review recommended labor operations and replacement parts.',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
              ),
            ],
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [headerRow, const SizedBox(height: 12), actionButton],
            );
          }
          return Row(children: [Expanded(child: headerRow), const SizedBox(width: 12), actionButton]);
        },
      ),
    );
  }
}

/// Card listing authorized service operations for the tracked order.
class TrackingTasksCard extends StatelessWidget {
  const TrackingTasksCard({super.key, required this.tasks});

  final List<TrackingTaskItem> tasks;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Authorized Service Operations',
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: tasks.length,
            separatorBuilder: (_, _) => const Divider(height: 16),
            itemBuilder: (_, index) {
              final task = tasks[index];
              final statusColor = task.status == 'completed' ? AppColors.success : AppColors.info;
              return Row(
                children: [
                  const Icon(Icons.build_circle_outlined, size: 18, color: AppColors.accentRed),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(task.taskName, style: AppTypography.bodyMedium(color: textColor)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      task.status.toUpperCase(),
                      style: AppTypography.telemetrySmall(color: statusColor),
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

/// Card listing customer-visible mechanic inspection findings.
class TrackingFindingsCard extends StatelessWidget {
  const TrackingFindingsCard({super.key, required this.findings});

  final List<TrackingFindingItem> findings;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Multi-Point Inspection Findings',
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: findings.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final finding = findings[index];
              final isHigh = finding.severity == 'critical' || finding.severity == 'high';

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: isHigh ? AppColors.danger.withValues(alpha: 0.4) : AppColors.borderLight,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isHigh ? Icons.warning_amber_rounded : Icons.info_outline,
                      size: 20,
                      color: isHigh ? AppColors.danger : AppColors.info,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  finding.itemName,
                                  style: AppTypography.labelLarge(color: textColor),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                finding.category.toUpperCase(),
                                style: AppTypography.telemetrySmall(color: subtextColor),
                              ),
                            ],
                          ),
                          if (finding.description != null && finding.description!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              finding.description!,
                              style: AppTypography.bodySmall(color: subtextColor),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Bottom card listing completed and closed service orders with Inspect and Invoice actions.
class TrackingCompletedHistoryCard extends StatelessWidget {
  const TrackingCompletedHistoryCard({
    super.key,
    required this.allOrders,
    required this.onInspectOrder,
  });

  final List<CustomerServiceOrderHistoryItem> allOrders;
  final ValueChanged<String> onInspectOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final completedOrders = allOrders.where((o) => o.isCompletedOrClosed).toList();

    return PitCard(
      key: const Key('completed_service_history_section'),
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history, size: 20, color: AppColors.accentRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'COMPLETED SERVICE HISTORY',
                  style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label: '${completedOrders.length} ORDERS',
                type: completedOrders.isNotEmpty
                    ? StatusBadgeType.success
                    : StatusBadgeType.neutral,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (completedOrders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No completed or handed over service orders in your history yet.',
                style: AppTypography.bodySmall(color: subtextColor),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: completedOrders.length,
              separatorBuilder: (_, _) => Divider(height: 20, color: borderColor),
              itemBuilder: (_, index) {
                final order = completedOrders[index];
                final dateStr = order.updatedAt.toLocal().toIso8601String().split('T').first;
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
                        if (order.licensePlate != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.surfaceElevatedDark
                                  : AppColors.surfaceElevatedLight,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: borderColor),
                            ),
                            child: Text(
                              order.licensePlate!,
                              style: AppTypography.telemetrySmall(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        StatusBadge(
                          label: order.isClosed ? 'CLOSED' : 'COMPLETED',
                          type: order.isClosed ? StatusBadgeType.success : StatusBadgeType.info,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${order.vehicleLabel} • Date: $dateStr',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    if (order.serviceTemplateName != null &&
                        order.serviceTemplateName!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      TrackingTemplateBadge(
                        key: Key('badge_history_template_${order.id}'),
                        label: order.serviceTemplateName!.trim(),
                      ),
                    ],
                    if (order.hasInvoice) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Invoice: ${order.invoiceNumber} • ${CurrencyFormatter.formatIdr(order.totalAmountCents)}',
                        style: AppTypography.telemetrySmall(
                          color: order.isPaid ? AppColors.success : AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('btn_history_inspect_${order.id}'),
                          onPressed: () => onInspectOrder(order.id),
                          icon: const Icon(Icons.timeline, size: 16),
                          label: const Text('INSPECT PROGRESS'),
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                        ),
                        ElevatedButton.icon(
                          key: Key('btn_history_view_invoice_${order.id}'),
                          onPressed: () => context.go(RoutePaths.customerInvoices),
                          icon: const Icon(Icons.receipt_long, size: 16),
                          label: const Text('VIEW INVOICE'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.graphitePrimary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 44),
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
