import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../data/models/vehicle_handover_model.dart';

/// Top header and pending/closed metric strip for [AdminHandoverScreen].
class AdminHandoverHeader extends StatelessWidget {
  const AdminHandoverHeader({
    super.key,
    required this.pendingCount,
    required this.historyCount,
    required this.onRefresh,
  });

  final int pendingCount;
  final int historyCount;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.key,
                color: AppColors.accentRed,
                size: 24,
              ),
            ),
            const SizedBox(width: AppSpacing.space8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Vehicle Handover & Delivery Verification',
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                  Text(
                    'Verify physical checklist items, inspect payment balance, and execute delivery closure.',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondaryDark,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.refresh, size: 20),
              tooltip: 'Refresh Queue',
              onPressed: onRefresh,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        Row(
          children: [
            Expanded(
              child: _HandoverMetricTile(
                label: 'PENDING HANDOVER',
                value: '$pendingCount',
                color: pendingCount > 0 ? AppColors.warning : AppColors.success,
                icon: Icons.pending_actions,
              ),
            ),
            const SizedBox(width: AppSpacing.space8),
            Expanded(
              child: _HandoverMetricTile(
                label: 'HANDOVERS CLOSED',
                value: '$historyCount',
                color: AppColors.info,
                icon: Icons.task_alt,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HandoverMetricTile extends StatelessWidget {
  const _HandoverMetricTile({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      accentBorderLeft: color,
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.labelSmall(
                    color: AppColors.textSecondaryDark,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  value,
                  style: AppTypography.headlineSmall(color: color),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Error card shown when loading the handover queue or history fails.
class AdminHandoverErrorBanner extends StatelessWidget {
  const AdminHandoverErrorBanner({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      color: AppColors.danger.withValues(alpha: 0.08),
      borderColor: AppColors.danger.withValues(alpha: 0.4),
      padding: AppSpacing.p16,
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall(color: AppColors.danger),
            ),
          ),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Segmented queue/history selector, search bar, and list of handover candidates.
class AdminHandoverQueueView extends StatelessWidget {
  const AdminHandoverQueueView({
    super.key,
    required this.activeTab,
    required this.pendingCount,
    required this.historyCount,
    required this.searchQuery,
    required this.orders,
    required this.onTabChanged,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSelectOrder,
  });

  final int activeTab;
  final int pendingCount;
  final int historyCount;
  final String searchQuery;
  final List<HandoverOrderCandidate> orders;
  final ValueChanged<int> onTabChanged;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<HandoverOrderCandidate> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: SegmentedButton<int>(
                segments: [
                  ButtonSegment<int>(
                    value: 0,
                    label: Text(
                      'Ready for Handover ($pendingCount)',
                      style: AppTypography.labelSmall(),
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: const Icon(Icons.directions_car, size: 16),
                  ),
                  ButtonSegment<int>(
                    value: 1,
                    label: Text(
                      'Handover History ($historyCount)',
                      style: AppTypography.labelSmall(),
                      overflow: TextOverflow.ellipsis,
                    ),
                    icon: const Icon(Icons.history, size: 16),
                  ),
                ],
                selected: {activeTab},
                onSelectionChanged: (set) => onTabChanged(set.first),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        TextField(
          decoration: InputDecoration(
            hintText: 'Search order number, license plate, customer...',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: onClearSearch,
                  )
                : null,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            isDense: true,
          ),
          onChanged: onSearchChanged,
        ),
        const SizedBox(height: AppSpacing.space8),
        if (orders.isEmpty)
          PitCard(
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            child: Center(
              child: Column(
                children: [
                  Icon(
                    activeTab == 0
                        ? Icons.task_alt_outlined
                        : Icons.history_toggle_off,
                    size: 48,
                    color: AppColors.textSecondaryDark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    activeTab == 0
                        ? 'No vehicles currently waiting for handover.'
                        : 'No completed handover records found.',
                    style: AppTypography.bodyLarge(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    activeTab == 0
                        ? 'Service orders will appear here once quality control (QC) is passed.'
                        : 'Delivered orders will be archived in this history view.',
                    style: AppTypography.bodySmall(
                      color: AppColors.textSecondaryDark,
                    ),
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
            itemCount: orders.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppSpacing.space8),
            itemBuilder: (context, index) {
              final order = orders[index];
              return _HandoverOrderCard(
                order: order,
                onSelect: () => onSelectOrder(order),
              );
            },
          ),
      ],
    );
  }
}

class _HandoverOrderCard extends StatelessWidget {
  const _HandoverOrderCard({
    required this.order,
    required this.onSelect,
  });

  final HandoverOrderCandidate order;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final isPending = !order.isHandedOver;
    final isPaid = order.isPaid;
    final accentColor = isPending
        ? (isPaid
            ? AppColors.success
            : (order.hasInvoice ? AppColors.warning : AppColors.danger))
        : AppColors.info;

    return PitCard(
      onTap: onSelect,
      accentBorderLeft: accentColor,
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.directions_car_outlined,
                  color: accentColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          order.orderNumber,
                          style: AppTypography.bodyLarge(
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.plateBackground,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            order.vehiclePlate,
                            style: AppTypography.telemetrySmall(
                              color: AppColors.plateText,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: order.status.toUpperCase(),
                          type: isPending
                              ? StatusBadgeType.inProgress
                              : StatusBadgeType.success,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      order.vehicleDescription,
                      style: AppTypography.bodyMedium(
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Customer: ${order.customerName}${order.customerPhone != null ? ' • ${order.customerPhone}' : ''}',
                      style: AppTypography.bodySmall(
                        color: AppColors.textSecondaryDark,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (order.hasInvoice) ...[
                          if (isPaid)
                            StatusBadge.success('PAID IN FULL')
                          else
                            StatusBadge.warning(
                              'UNPAID: ${CurrencyFormatter.formatIdr(order.outstandingBalanceCents)}',
                            ),
                        ] else ...[
                          StatusBadge.danger('NO INVOICE'),
                        ],
                        Text(
                          'Odo: ${order.odometer} km',
                          style: AppTypography.labelSmall(
                            color: AppColors.textSecondaryDark,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Created: ${order.createdAt.toLocal().toString().substring(0, 16)}',
                style: AppTypography.labelSmall(
                  color: AppColors.textSecondaryDark,
                ),
              ),
              ElevatedButton.icon(
                onPressed: onSelect,
                icon: Icon(
                  isPending ? Icons.key : Icons.visibility_outlined,
                  size: 16,
                ),
                label: Text(
                  isPending ? 'Process Handover' : 'View Handover',
                  style: AppTypography.labelSmall(color: Colors.white),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isPending
                      ? AppColors.accentRed
                      : AppColors.graphiteSecondary,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Complete handover inspection & payment verification form for a selected vehicle order.
///
/// Split internally into Vehicle Info, Financial Verification, Pre-Delivery Checklist,
/// Customer Confirmation, and Completion Footer cards.
class AdminHandoverFormView extends StatelessWidget {
  const AdminHandoverFormView({
    super.key,
    required this.order,
    required this.checklist,
    required this.customerConfirmed,
    required this.allowUnpaidOverride,
    required this.isOverrideRequired,
    required this.isHandoverValid,
    required this.isSubmitting,
    required this.overrideReasonController,
    required this.notesController,
    required this.onBack,
    required this.onGoToInvoices,
    required this.onToggleUnpaidOverride,
    required this.onOverrideReasonChanged,
    required this.onVerifyAllChecklist,
    required this.onChecklistChanged,
    required this.onCustomerConfirmedChanged,
    required this.onSubmit,
  });

  final HandoverOrderCandidate order;
  final HandoverChecklist checklist;
  final bool customerConfirmed;
  final bool allowUnpaidOverride;
  final bool isOverrideRequired;
  final bool isHandoverValid;
  final bool isSubmitting;
  final TextEditingController overrideReasonController;
  final TextEditingController notesController;
  final VoidCallback onBack;
  final VoidCallback onGoToInvoices;
  final ValueChanged<bool> onToggleUnpaidOverride;
  final ValueChanged<String> onOverrideReasonChanged;
  final VoidCallback onVerifyAllChecklist;
  final ValueChanged<HandoverChecklist> onChecklistChanged;
  final ValueChanged<bool> onCustomerConfirmedChanged;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final isAlreadyDelivered = order.isHandedOver;
    final hasInvoice = order.hasInvoice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Back to Queue'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
              ),
            ),
            Text(
              'Handover: ${order.orderNumber} • ${order.vehiclePlate}',
              style: AppTypography.bodyLarge(
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            if (isAlreadyDelivered)
              StatusBadge.success('DELIVERED & CLOSED')
            else
              StatusBadge.inProgress('READY FOR RELEASE'),
          ],
        ),
        const SizedBox(height: AppSpacing.space16),
        _HandoverVehicleCard(order: order, textColor: textColor),
        const SizedBox(height: AppSpacing.space16),
        _HandoverFinancialCard(
          order: order,
          isDark: isDark,
          textColor: textColor,
          isAlreadyDelivered: isAlreadyDelivered,
          allowUnpaidOverride: allowUnpaidOverride,
          isOverrideRequired: isOverrideRequired,
          overrideReasonController: overrideReasonController,
          onGoToInvoices: onGoToInvoices,
          onToggleUnpaidOverride: onToggleUnpaidOverride,
          onOverrideReasonChanged: onOverrideReasonChanged,
        ),
        const SizedBox(height: AppSpacing.space16),
        _HandoverChecklistCard(
          checklist: checklist,
          isAlreadyDelivered: isAlreadyDelivered,
          textColor: textColor,
          onVerifyAll: onVerifyAllChecklist,
          onChecklistChanged: onChecklistChanged,
        ),
        const SizedBox(height: AppSpacing.space16),
        _HandoverConfirmationCard(
          customerConfirmed: customerConfirmed,
          isAlreadyDelivered: isAlreadyDelivered,
          textColor: textColor,
          notesController: notesController,
          onCustomerConfirmedChanged: onCustomerConfirmedChanged,
        ),
        const SizedBox(height: AppSpacing.space24),
        if (!isAlreadyDelivered) ...[
          ElevatedButton.icon(
            key: const Key('btn_complete_handover'),
            onPressed: isHandoverValid && !isSubmitting ? onSubmit : null,
            icon: isSubmitting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.key, size: 20),
            label: Text(
              isSubmitting
                  ? 'Recording Handover & Closing Order...'
                  : 'COMPLETE HANDOVER & FINISH SERVICE',
              style: AppTypography.labelLarge(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              disabledBackgroundColor: AppColors.graphiteSecondary,
              disabledForegroundColor: Colors.white70,
              minimumSize: const Size.fromHeight(50),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            ),
          ),
          if (!isHandoverValid) ...[
            const SizedBox(height: 8),
            Center(
              child: Text(
                !hasInvoice
                    ? 'Issue an invoice before completing vehicle handover.'
                    : !checklist.isComplete
                        ? 'All 4 pre-delivery checklist items must be checked.'
                        : (isOverrideRequired &&
                                (overrideReasonController.text.trim().isEmpty ||
                                    !allowUnpaidOverride))
                            ? 'Authorized override reason required due to unpaid balance.'
                            : '',
                style: AppTypography.labelSmall(
                  color: !hasInvoice ? AppColors.danger : AppColors.warning,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ] else
          PitCard(
            color: AppColors.success.withValues(alpha: 0.12),
            padding: AppSpacing.p16,
            child: Row(
              children: [
                const Icon(
                  Icons.verified,
                  color: AppColors.success,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delivery Recorded & Order Closed',
                        style: AppTypography.bodyLarge(
                          fontWeight: FontWeight.bold,
                          color: AppColors.success,
                        ),
                      ),
                      Text(
                        'This vehicle was formally handed over to the customer and the service order is archived as closed.',
                        style: AppTypography.bodySmall(color: textColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _HandoverVehicleCard extends StatelessWidget {
  const _HandoverVehicleCard({
    required this.order,
    required this.textColor,
  });

  final HandoverOrderCandidate order;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Vehicle & Intake Information',
            style: AppTypography.labelLarge(
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final leftCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _infoRow('Plate', order.vehiclePlate),
                  _infoRow(
                      'Vehicle', '${order.vehicleMake} ${order.vehicleModel}'),
                  if (order.vehicleYear != null)
                    _infoRow('Year', '${order.vehicleYear}'),
                  _infoRow('Odometer', '${order.odometer} km'),
                ],
              );
              final rightCol = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _infoRow('Customer', order.customerName),
                  _infoRow('Phone', order.customerPhone ?? 'N/A'),
                  _infoRow('Status', order.status.toUpperCase()),
                  if (order.customerComplaint != null)
                    _infoRow('Complaint', order.customerComplaint!),
                ],
              );
              if (constraints.maxWidth < 520) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    leftCol,
                    const SizedBox(height: 8),
                    rightCol,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: leftCol),
                  const SizedBox(width: 16),
                  Expanded(child: rightCol),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 75,
            child: Text(
              '$label:',
              style: AppTypography.labelSmall(
                color: AppColors.textSecondaryDark,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodySmall(
                fontWeight: FontWeight.w500,
                color: textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HandoverFinancialCard extends StatelessWidget {
  const _HandoverFinancialCard({
    required this.order,
    required this.isDark,
    required this.textColor,
    required this.isAlreadyDelivered,
    required this.allowUnpaidOverride,
    required this.isOverrideRequired,
    required this.overrideReasonController,
    required this.onGoToInvoices,
    required this.onToggleUnpaidOverride,
    required this.onOverrideReasonChanged,
  });

  final HandoverOrderCandidate order;
  final bool isDark;
  final Color textColor;
  final bool isAlreadyDelivered;
  final bool allowUnpaidOverride;
  final bool isOverrideRequired;
  final TextEditingController overrideReasonController;
  final VoidCallback onGoToInvoices;
  final ValueChanged<bool> onToggleUnpaidOverride;
  final ValueChanged<String> onOverrideReasonChanged;

  @override
  Widget build(BuildContext context) {
    final hasInvoice = order.hasInvoice;
    final isPaid = order.isPaid;

    return PitCard(
      accentBorderLeft: !hasInvoice
          ? AppColors.danger
          : (isPaid ? AppColors.success : AppColors.warning),
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Financial & Payment Verification',
                style: AppTypography.labelLarge(
                  fontWeight: FontWeight.bold,
                  color: textColor,
                ),
              ),
              if (!hasInvoice)
                StatusBadge.danger('NO INVOICE')
              else if (isPaid)
                StatusBadge.success('PAYMENT SETTLED')
              else
                StatusBadge.warning('OUTSTANDING BALANCE'),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: AppSpacing.p12,
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceElevatedDark
                  : AppColors.surfaceElevatedLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceAround,
              spacing: 16,
              runSpacing: 12,
              children: [
                _financeCol(
                  'Total Invoiced',
                  CurrencyFormatter.formatIdr(order.totalAmountCents),
                  textColor,
                ),
                _financeCol(
                  'Amount Paid',
                  CurrencyFormatter.formatIdr(order.amountPaidCents),
                  AppColors.success,
                ),
                _financeCol(
                  'Outstanding Balance',
                  CurrencyFormatter.formatIdr(order.outstandingBalanceCents),
                  !hasInvoice
                      ? AppColors.danger
                      : (isPaid ? AppColors.success : AppColors.danger),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (!hasInvoice) ...[
            Container(
              key: const Key('banner_no_invoice_issued'),
              padding: AppSpacing.p12,
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.12),
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.4),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.receipt_long_outlined,
                        color: AppColors.danger,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'NO INVOICE ISSUED YET',
                              style: AppTypography.labelMedium(
                                fontWeight: FontWeight.bold,
                                color: AppColors.danger,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Generate and issue an invoice for ${order.orderNumber} before completing vehicle handover.',
                              style: AppTypography.bodySmall(color: textColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    key: const Key('btn_handover_go_to_invoices'),
                    onPressed: onGoToInvoices,
                    icon: const Icon(Icons.receipt_long, size: 18),
                    label: const Text('GO TO INVOICES'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentRed,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (!isPaid) ...[
            Container(
              key: const Key('banner_unpaid_balance'),
              padding: AppSpacing.p12,
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.4),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.warning,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Payment Incomplete: Authorized Override Required',
                              style: AppTypography.labelMedium(
                                fontWeight: FontWeight.bold,
                                color: AppColors.warning,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'This vehicle has an unpaid balance of ${CurrencyFormatter.formatIdr(order.outstandingBalanceCents)} (${order.invoiceNumber ?? 'Active Invoice'}). '
                              'Settle payment in Invoices & Billing or enable Tempo release with an authorized reason below.',
                              style: AppTypography.bodySmall(color: textColor),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    key: const Key('btn_handover_go_to_invoices'),
                    onPressed: onGoToInvoices,
                    icon: const Icon(Icons.receipt_long, size: 18),
                    label: const Text('GO TO INVOICES'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.warning,
                      side: const BorderSide(color: AppColors.warning),
                      minimumSize: const Size(0, 44),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Material(
              color: Colors.transparent,
              child: CheckboxListTile(
                key: const Key('chk_handover_unpaid_override'),
                value: allowUnpaidOverride,
                contentPadding: EdgeInsets.zero,
                activeColor: AppColors.warning,
                title: Text(
                  'Release with unpaid balance (Tempo)',
                  style: AppTypography.bodyMedium(
                    fontWeight: FontWeight.w600,
                    color: textColor,
                  ),
                ),
                subtitle: Text(
                  'Allow handover release while invoice balance remains open.',
                  style: AppTypography.bodySmall(
                    color: AppColors.textSecondaryDark,
                  ),
                ),
                onChanged: isAlreadyDelivered
                    ? null
                    : (checked) => onToggleUnpaidOverride(checked ?? false),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const Key('input_handover_override_reason'),
              controller: overrideReasonController,
              enabled: !isAlreadyDelivered,
              decoration: InputDecoration(
                labelText: 'Payment Override Reason *',
                hintText:
                    'e.g. Approved corporate net-30 terms by Workshop Director',
                prefixIcon: const Icon(Icons.shield_outlined, size: 18),
                border: const OutlineInputBorder(),
                errorText: (isOverrideRequired &&
                        overrideReasonController.text.trim().isEmpty)
                    ? 'Authorized justification required for unpaid vehicle release'
                    : null,
              ),
              onChanged: onOverrideReasonChanged,
            ),
          ] else
            Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  color: AppColors.success,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Invoice is fully settled. No payment override required.',
                    style: AppTypography.bodySmall(
                      color: AppColors.success,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _financeCol(String label, String value, Color valueColor) {
    return Column(
      children: [
        Text(
          label,
          style: AppTypography.labelSmall(
            color: AppColors.textSecondaryDark,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.headlineSmall(color: valueColor),
        ),
      ],
    );
  }
}

class _HandoverChecklistCard extends StatelessWidget {
  const _HandoverChecklistCard({
    required this.checklist,
    required this.isAlreadyDelivered,
    required this.textColor,
    required this.onVerifyAll,
    required this.onChecklistChanged,
  });

  final HandoverChecklist checklist;
  final bool isAlreadyDelivered;
  final Color textColor;
  final VoidCallback onVerifyAll;
  final ValueChanged<HandoverChecklist> onChecklistChanged;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pre-Delivery Handover Checklist',
                      style: AppTypography.labelLarge(
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    Text(
                      'All 4 physical inspection criteria must be verified before release.',
                      style: AppTypography.bodySmall(
                        color: AppColors.textSecondaryDark,
                      ),
                    ),
                  ],
                ),
              ),
              if (!isAlreadyDelivered)
                TextButton.icon(
                  onPressed: onVerifyAll,
                  icon: const Icon(Icons.select_all, size: 16),
                  label: const Text('Verify All'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _checklistTile(
            title: 'Vehicle Cleaned & Sanitized',
            subtitle:
                'Exterior washed, interior vacuumed, workshop protective steering/seat covers removed.',
            value: checklist.vehicleCleaned,
            icon: Icons.local_car_wash_outlined,
            onChanged: (v) => onChecklistChanged(
              checklist.copyWith(vehicleCleaned: v ?? false),
            ),
          ),
          _checklistTile(
            title: 'Personal Belongings Returned',
            subtitle:
                'Customer valuables, cabin items, and trunk contents verified intact and returned.',
            value: checklist.personalItemsReturned,
            icon: Icons.luggage_outlined,
            onChanged: (v) => onChecklistChanged(
              checklist.copyWith(personalItemsReturned: v ?? false),
            ),
          ),
          _checklistTile(
            title: 'Old / Replaced Parts Handled',
            subtitle:
                'Worn components presented to customer or disposed according to customer preference.',
            value: checklist.oldPartsPresented,
            icon: Icons.build_circle_outlined,
            onChanged: (v) => onChecklistChanged(
              checklist.copyWith(oldPartsPresented: v ?? false),
            ),
          ),
          _checklistTile(
            title: 'Ignition Keys & Fob Returned',
            subtitle:
                'Main ignition key, alarm remote fobs, and vehicle service logbook handed back.',
            value: checklist.keysReturned,
            icon: Icons.key_outlined,
            onChanged: (v) => onChecklistChanged(
              checklist.copyWith(keysReturned: v ?? false),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              StatusBadge(
                label: checklist.isComplete
                    ? 'ALL 4 ITEMS VERIFIED'
                    : 'CHECKLIST INCOMPLETE',
                type: checklist.isComplete
                    ? StatusBadgeType.success
                    : StatusBadgeType.warning,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _checklistTile({
    required String title,
    required String subtitle,
    required bool value,
    required IconData icon,
    required ValueChanged<bool?> onChanged,
  }) {
    return Material(
      color: Colors.transparent,
      child: CheckboxListTile(
        value: value,
        onChanged: isAlreadyDelivered ? null : onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        secondary: Icon(
          icon,
          color: value ? AppColors.success : AppColors.textSecondaryDark,
          size: 24,
        ),
        title: Text(
          title,
          style: AppTypography.bodyMedium(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          subtitle,
          style: AppTypography.bodySmall(color: AppColors.textSecondaryDark),
        ),
      ),
    );
  }
}

class _HandoverConfirmationCard extends StatelessWidget {
  const _HandoverConfirmationCard({
    required this.customerConfirmed,
    required this.isAlreadyDelivered,
    required this.textColor,
    required this.notesController,
    required this.onCustomerConfirmedChanged,
  });

  final bool customerConfirmed;
  final bool isAlreadyDelivered;
  final Color textColor;
  final TextEditingController notesController;
  final ValueChanged<bool> onCustomerConfirmedChanged;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Customer Delivery Confirmation',
            style: AppTypography.labelLarge(
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: SwitchListTile(
              value: customerConfirmed,
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.success,
              title: Text(
                'Customer Handover Acknowledged',
                style: AppTypography.bodyMedium(
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
              subtitle: Text(
                'Customer physically inspected the vehicle, received keys, and agreed with completed operations.',
                style: AppTypography.bodySmall(
                  color: AppColors.textSecondaryDark,
                ),
              ),
              onChanged:
                  isAlreadyDelivered ? null : onCustomerConfirmedChanged,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: notesController,
            enabled: !isAlreadyDelivered,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Handover Notes / Feedback (Optional)',
              hintText:
                  'Customer remarks, special advice on parts, or next service recommendation...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }
}
