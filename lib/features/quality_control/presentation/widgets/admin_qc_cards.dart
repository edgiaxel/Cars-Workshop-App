import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/quality_control/data/models/qc_inspection_model.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Left sidebar listing all service orders currently awaiting Quality Control.
class QcPendingOrdersSidebar extends StatelessWidget {
  const QcPendingOrdersSidebar({
    super.key,
    required this.pendingOrders,
    required this.selectedOrderId,
    required this.onSelectOrder,
  });

  final List<ServiceOrderModel> pendingOrders;
  final String? selectedOrderId;
  final ValueChanged<ServiceOrderModel> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      color: surfaceColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: AppSpacing.p16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(
                        Icons.fact_check_outlined,
                        size: 20,
                        color: AppColors.accentRed,
                      ),
                      const SizedBox(width: AppSpacing.space8),
                      Text(
                        'QC QUEUE',
                        style: AppTypography.labelLarge(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warning, width: 1),
                  ),
                  child: Text(
                    '${pendingOrders.length} PENDING',
                    style: AppTypography.labelSmall(
                      color: AppColors.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              itemCount: pendingOrders.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final order = pendingOrders[index];
                final isSelected = order.id == selectedOrderId;

                return InkWell(
                  key: Key('qc_order_tile_${order.orderNumber}'),
                  onTap: () => onSelectOrder(order),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    color: isSelected
                        ? (isDark
                            ? AppColors.surfaceElevatedDark
                            : AppColors.surfaceElevatedLight)
                        : Colors.transparent,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 4,
                          height: 52,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? AppColors.accentRed
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    order.orderNumber,
                                    style: AppTypography.labelLarge(
                                      color: isSelected
                                          ? AppColors.accentRed
                                          : textColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      order.assignedBay ?? 'Bay --',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: AppTypography.bodySmall(
                                        color: mutedColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                order.vehicleDescription,
                                style: AppTypography.bodySmall(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (order.customerName != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  order.customerName!,
                                  style: AppTypography.bodySmall(
                                    color: mutedColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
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

/// Mobile dropdown selector for picking a QC-pending service order.
class QcPendingOrdersDropdown extends StatelessWidget {
  const QcPendingOrdersDropdown({
    super.key,
    required this.pendingOrders,
    required this.selectedOrderId,
    required this.onSelectOrder,
  });

  final List<ServiceOrderModel> pendingOrders;
  final String? selectedOrderId;
  final ValueChanged<ServiceOrderModel> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'SELECT PENDING ORDER FOR QC',
                  style: AppTypography.labelMedium(color: AppColors.accentRed),
                ),
              ),
              const SizedBox(width: 8),
              Text('${pendingOrders.length} in queue',
                  style: AppTypography.labelSmall()),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          DropdownButtonFormField<String>(
            key: const Key('qc_order_dropdown'),
            initialValue: selectedOrderId,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            items: pendingOrders.map((order) {
              return DropdownMenuItem<String>(
                value: order.id,
                child: Text(
                  '${order.orderNumber} • ${order.vehicleDescription}',
                ),
              );
            }).toList(),
            onChanged: (newId) {
              if (newId == null) return;
              final selected = pendingOrders.firstWhere((o) => o.id == newId);
              onSelectOrder(selected);
            },
          ),
        ],
      ),
    );
  }
}

/// Lock notice banner displayed once a QC inspection has passed or failed.
class QcFinalizedBanner extends StatelessWidget {
  const QcFinalizedBanner({
    super.key,
    required this.inspection,
    required this.onOpenInvoices,
    required this.onOpenHandover,
    required this.onOpenWorkshopFloor,
  });

  final QcInspectionModel inspection;
  final VoidCallback onOpenInvoices;
  final VoidCallback onOpenHandover;
  final VoidCallback onOpenWorkshopFloor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final isPassed = inspection.status == QcStatus.passed;
    final accentColor = isPassed ? AppColors.success : AppColors.danger;
    final defectNotes =
        (inspection.correctionNotes ?? inspection.failureReason ?? '').trim();

    return PitCard(
      key: const Key('banner_qc_finalized'),
      padding: AppSpacing.p16,
      accentBorderLeft: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isPassed
                    ? Icons.verified_outlined
                    : Icons.assignment_return_outlined,
                color: accentColor,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.space8),
              Expanded(
                child: Text(
                  isPassed
                      ? 'QUALITY CONTROL PASSED - FINALIZED'
                      : 'QUALITY CONTROL FAILED - RETURNED TO REPAIR',
                  style: AppTypography.labelLarge(
                    color: accentColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            isPassed
                ? 'This Quality Control inspection has been finalized and locked. Proceed to invoicing or vehicle handover.'
                : 'This Quality Control inspection failed and returned the vehicle to repair. Checklist controls are locked.',
            style: AppTypography.bodySmall(color: mutedColor),
          ),
          if (!isPassed && defectNotes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.space8),
            Text(
              'Correction Notes: $defectNotes',
              style: AppTypography.bodySmall(
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.space12),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space8,
            children: isPassed
                ? [
                    ElevatedButton.icon(
                      key: const Key('btn_qc_finalized_invoices'),
                      onPressed: onOpenInvoices,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 44),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text('OPEN INVOICES'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_qc_finalized_handover'),
                      onPressed: onOpenHandover,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.key_outlined, size: 18),
                      label: const Text('OPEN HANDOVER'),
                    ),
                  ]
                : [
                    ElevatedButton.icon(
                      key: const Key('btn_qc_finalized_workshop_floor'),
                      onPressed: onOpenWorkshopFloor,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 44),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.warehouse_outlined, size: 18),
                      label: const Text('OPEN WORKSHOP FLOOR'),
                    ),
                  ],
          ),
        ],
      ),
    );
  }
}

/// Prompt card displayed when an order has not yet initialized its 5-point QC session.
class QcNoActiveInspectionCard extends StatelessWidget {
  const QcNoActiveInspectionCard({
    super.key,
    required this.orderNumber,
    required this.isActionInProgress,
    required this.onStartInspection,
  });

  final String orderNumber;
  final bool isActionInProgress;
  final VoidCallback onStartInspection;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(
            Icons.engineering_outlined,
            size: 48,
            color: AppColors.warning,
          ),
          const SizedBox(height: AppSpacing.space12),
          Text(
            'No Active QC Session for $orderNumber',
            style: AppTypography.headlineSmall(color: textColor),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'Initialize the standardized 5-point Quality Control inspection (Mechanical, Fluids, Electrical, Safety, Cosmetics) for this service order.',
            style: AppTypography.bodySmall(),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.space12),
          ElevatedButton.icon(
            key: const Key('qc_start_inspection_button'),
            onPressed: isActionInProgress ? null : onStartInspection,
            icon: const Icon(Icons.play_arrow_outlined),
            label: isActionInProgress
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('INITIALIZE QC INSPECTION'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Header card summarizing order telemetry, checklist progress, and quick QC actions.
class QcOrderHeaderCard extends StatelessWidget {
  const QcOrderHeaderCard({
    super.key,
    required this.order,
    required this.inspection,
    required this.templateScopeLabel,
    required this.totalCount,
    required this.passedCount,
    required this.progressFraction,
    required this.isQcFinalized,
    required this.isActionInProgress,
    required this.onAddCustomCheck,
    required this.onPassAllChecks,
  });

  final ServiceOrderModel order;
  final QcInspectionModel inspection;
  final String? templateScopeLabel;
  final int totalCount;
  final int passedCount;
  final double progressFraction;
  final bool isQcFinalized;
  final bool isActionInProgress;
  final VoidCallback onAddCustomCheck;
  final VoidCallback onPassAllChecks;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      accentBorderTop: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runAlignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.space8,
                    runSpacing: 4,
                    children: [
                      Text(
                        order.orderNumber,
                        style: AppTypography.headlineSmall(color: textColor),
                      ),
                      StatusBadge(
                        label: inspection.status.isPassed
                            ? 'QC PASSED'
                            : inspection.status.isFailed
                                ? 'QC FAILED'
                                : 'QC IN PROGRESS',
                        type: inspection.status.isPassed
                            ? StatusBadgeType.success
                            : inspection.status.isFailed
                                ? StatusBadgeType.danger
                                : StatusBadgeType.warning,
                      ),
                      if (templateScopeLabel != null)
                        KeyedSubtree(
                          key: const Key('qc_template_scope_chip'),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: StatusBadge.info(
                              templateScopeLabel!,
                              icon: Icons.layers_outlined,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    order.vehicleDescription,
                    style: AppTypography.bodyLarge(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bay: ${order.assignedBay ?? 'Bay 01'}',
                    style: AppTypography.labelLarge(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (order.customerName != null)
                    Text(
                      'Customer: ${order.customerName}',
                      style: AppTypography.bodySmall(),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.space12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'CHECKLIST COMPLETION: $passedCount OF $totalCount VERIFIED',
                  style: AppTypography.labelMedium(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(progressFraction * 100).toInt()}%',
                style: AppTypography.labelLarge(
                  color: progressFraction == 1.0
                      ? AppColors.success
                      : AppColors.warning,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressFraction,
              minHeight: 8,
              backgroundColor:
                  isDark ? AppColors.borderDark : AppColors.borderLight,
              valueColor: AlwaysStoppedAnimation<Color>(
                progressFraction == 1.0
                    ? AppColors.success
                    : AppColors.accentRed,
              ),
            ),
          ),
          if (!isQcFinalized) ...[
            const SizedBox(height: AppSpacing.space12),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_add_custom_qc_check'),
                    onPressed: isActionInProgress ? null : onAddCustomCheck,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('+ Custom QC Check'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.info,
                      side: const BorderSide(color: AppColors.info),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                  if (totalCount > 0)
                    OutlinedButton.icon(
                      key: const Key('btn_qc_pass_all'),
                      onPressed: isActionInProgress ? null : onPassAllChecks,
                      icon: const Icon(
                        Icons.done_all,
                        size: 18,
                        color: AppColors.success,
                      ),
                      label: Text(
                        totalCount == 5
                            ? 'PASS ALL 5 CHECKS'
                            : 'PASS ALL $totalCount CHECKS',
                        style: AppTypography.labelMedium(
                          color: AppColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        side: const BorderSide(color: AppColors.success),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Grouped checklist category cards with PASS/FAIL item toggles and defect note inputs.
class QcChecklistCategoriesView extends StatelessWidget {
  const QcChecklistCategoriesView({
    super.key,
    required this.canonicalCategories,
    required this.items,
    required this.itemPassStatus,
    required this.itemNoteControllers,
    required this.isQcFinalized,
    required this.onToggleItem,
  });

  final List<String> canonicalCategories;
  final List<QcChecklistItemModel> items;
  final Map<String, bool> itemPassStatus;
  final Map<String, TextEditingController> itemNoteControllers;
  final bool isQcFinalized;
  final void Function(String itemId, bool isPassed) onToggleItem;

  IconData _categoryIcon(String categoryName) {
    switch (categoryName) {
      case 'Mechanical':
        return Icons.build_circle_outlined;
      case 'Fluids':
        return Icons.water_drop_outlined;
      case 'Electrical':
        return Icons.bolt_outlined;
      case 'Safety':
        return Icons.security_outlined;
      case 'Cosmetics':
        return Icons.auto_awesome_outlined;
      default:
        return Icons.checklist_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final categorizedItems = <String, List<QcChecklistItemModel>>{};
    for (final cat in canonicalCategories) {
      categorizedItems[cat] = [];
    }
    for (final item in items) {
      categorizedItems.putIfAbsent(item.category, () => []).add(item);
    }

    return Column(
      children: categorizedItems.entries.map((entry) {
        final categoryName = entry.key;
        final groupItems = entry.value;
        if (groupItems.isEmpty) return const SizedBox.shrink();

        final catPassed =
            groupItems.where((i) => itemPassStatus[i.id] == true).length;
        final isAllPassed = catPassed == groupItems.length;

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.space12),
          child: PitCard(
            padding: AppSpacing.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            _categoryIcon(categoryName),
                            color: AppColors.accentRed,
                            size: 22,
                          ),
                          const SizedBox(width: AppSpacing.space8),
                          Flexible(
                            child: Text(
                              categoryName.toUpperCase(),
                              style: AppTypography.headlineSmall(
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isAllPassed
                            ? AppColors.success.withValues(alpha: 0.15)
                            : AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isAllPassed
                              ? AppColors.success
                              : AppColors.warning,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        '$catPassed / ${groupItems.length} PASSED',
                        style: AppTypography.labelSmall(
                          color: isAllPassed
                              ? AppColors.success
                              : AppColors.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space8),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.space8),
                ...groupItems.map((item) {
                  final isPassed = itemPassStatus[item.id] ?? false;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.itemName,
                                style: AppTypography.bodyMedium(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.space8),
                            AbsorbPointer(
                              absorbing: isQcFinalized,
                              child: Opacity(
                                opacity: isQcFinalized ? 0.65 : 1.0,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _QcToggleOption(
                                      optionKey: Key('qc_toggle_fail_${item.id}'),
                                      label: 'FAIL',
                                      icon: Icons.close,
                                      isSelected: !isPassed,
                                      activeColor: AppColors.danger,
                                      onTap: isQcFinalized
                                          ? null
                                          : () => onToggleItem(item.id, false),
                                    ),
                                    const SizedBox(width: 6),
                                    _QcToggleOption(
                                      optionKey: Key('qc_toggle_pass_${item.id}'),
                                      label: 'PASS',
                                      icon: Icons.check,
                                      isSelected: isPassed,
                                      activeColor: AppColors.success,
                                      onTap: isQcFinalized
                                          ? null
                                          : () => onToggleItem(item.id, true),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (!isPassed ||
                            (isQcFinalized &&
                                (item.notes?.isNotEmpty ?? false)))
                          Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: TextField(
                              key: Key('qc_item_notes_${item.id}'),
                              controller: itemNoteControllers[item.id],
                              readOnly: isQcFinalized,
                              style: AppTypography.bodySmall(),
                              decoration: InputDecoration(
                                hintText:
                                    'Notes / defect observation for ${item.itemName}',
                                isDense: true,
                                border: const OutlineInputBorder(),
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

class _QcToggleOption extends StatelessWidget {
  const _QcToggleOption({
    required this.optionKey,
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.activeColor,
    required this.onTap,
  });

  final Key optionKey;
  final String label;
  final IconData icon;
  final bool isSelected;
  final Color activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: optionKey,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isSelected ? activeColor : AppColors.borderLight,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color:
                    isSelected ? Colors.white : AppColors.textSecondaryLight,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTypography.labelSmall(
                  color:
                      isSelected ? Colors.white : AppColors.textSecondaryLight,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom action buttons for passing QC or returning the vehicle to repair.
class QcActionButtonsBar extends StatelessWidget {
  const QcActionButtonsBar({
    super.key,
    required this.isActionInProgress,
    required this.onPassQc,
    required this.onFailAndReturn,
  });

  final bool isActionInProgress;
  final VoidCallback onPassQc;
  final VoidCallback onFailAndReturn;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 600;
        final passButton = ElevatedButton.icon(
          key: const Key('qc_pass_button'),
          onPressed: isActionInProgress ? null : onPassQc,
          icon: const Icon(
            Icons.check_circle_outline,
            color: Colors.white,
            size: 20,
          ),
          label: Text(
            'PASS QUALITY CONTROL',
            style: AppTypography.labelLarge(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            minimumSize: const Size(200, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            elevation: 2,
          ),
        );

        final returnButton = ElevatedButton.icon(
          key: const Key('qc_fail_return_button'),
          onPressed: isActionInProgress ? null : onFailAndReturn,
          icon: const Icon(
            Icons.assignment_return_outlined,
            color: Colors.white,
            size: 20,
          ),
          label: Text(
            'FAIL & RETURN TO REPAIR',
            style: AppTypography.labelLarge(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(200, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            elevation: 2,
          ),
        );

        if (isSmall) {
          return Wrap(
            spacing: AppSpacing.space12,
            runSpacing: AppSpacing.space12,
            children: [
              SizedBox(width: constraints.maxWidth, child: passButton),
              SizedBox(width: constraints.maxWidth, child: returnButton),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: returnButton),
            const SizedBox(width: AppSpacing.space12),
            Expanded(child: passButton),
          ],
        );
      },
    );
  }
}
