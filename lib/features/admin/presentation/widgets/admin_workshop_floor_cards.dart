import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top banner showing live workshop bay occupancy status.
class AdminFloorHeaderCard extends StatelessWidget {
  const AdminFloorHeaderCard({
    super.key,
    required this.occupiedCount,
    required this.totalBays,
  });

  final int occupiedCount;
  final int totalBays;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600;

          final iconWidget = Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.accentRed.withValues(alpha: 0.1),
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: const Icon(
              Icons.precision_manufacturing,
              color: AppColors.accentRed,
              size: 28,
            ),
          );

          final badgeWidget = Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: occupiedCount > 0 ? AppColors.warning : AppColors.success,
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: Text(
              totalBays > 0
                  ? '$occupiedCount / $totalBays OCCUPIED'
                  : '0 BAYS INITIALIZED',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        iconWidget,
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WORKSHOP OPERATIONS CONSOLE',
                                style: AppTypography.headlineSmall(
                                  color: textColor,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.success,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'LIVE DISPATCH',
                                    style: AppTypography.telemetrySmall(
                                      color: AppColors.success,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    badgeWidget,
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Physical bay allocation, conflict detection, and live workload dispatch.',
                  style: AppTypography.bodySmall(color: mutedColor),
                ),
              ],
            );
          }

          return Row(
            children: [
              iconWidget,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'PITMATE BAY OPERATIONS CONSOLE',
                            style: AppTypography.headlineMedium(color: textColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'LIVE',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.success,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Physical bay allocation, conflict detection, and live workload dispatch.',
                      style: AppTypography.bodySmall(color: mutedColor),
                    ),
                  ],
                ),
              ),
              badgeWidget,
            ],
          );
        },
      ),
    );
  }
}

/// Grid of physical workshop bays with per-bay status badges and workflow actions.
class AdminWorkshopBaysGrid extends StatelessWidget {
  const AdminWorkshopBaysGrid({
    super.key,
    required this.bays,
    required this.togglingBayIds,
    required this.undispatchedOrderIds,
    required this.isInitializingBays,
    required this.onInitializeBays,
    required this.onToggleMaintenance,
    required this.onDispatchBay,
    required this.onOpenInspectionReview,
    required this.onOpenEstimateBuilder,
    required this.onOpenPartRequests,
    required this.onOpenQualityControl,
    required this.onOpenInvoices,
    required this.onOpenHandover,
  });

  final List<WorkshopBayModel> bays;
  final Set<String> togglingBayIds;
  final Set<String> undispatchedOrderIds;
  final bool isInitializingBays;
  final VoidCallback onInitializeBays;
  final ValueChanged<WorkshopBayModel> onToggleMaintenance;
  final ValueChanged<WorkshopBayModel> onDispatchBay;
  final ValueChanged<String> onOpenInspectionReview;
  final ValueChanged<String> onOpenEstimateBuilder;
  final VoidCallback onOpenPartRequests;
  final VoidCallback onOpenQualityControl;
  final VoidCallback onOpenInvoices;
  final VoidCallback onOpenHandover;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textMutedDark : AppColors.textMutedLight;

    if (bays.isEmpty) {
      return PitCard(
        accentBorderLeft: AppColors.warning,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.warehouse_outlined,
                    color: AppColors.warning,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No workshop bays configured yet.',
                          style: AppTypography.headlineSmall(color: textColor),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Initialize the 5 standard PitMate service bays to enable bay check-ins and technician job dispatch.',
                          style: AppTypography.bodySmall(
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                key: const Key('btn_initialize_bays'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                ),
                icon: isInitializingBays
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.add_business_outlined, size: 18),
                label: Text(
                  isInitializingBays
                      ? 'INITIALIZING BAYS...'
                      : 'INITIALIZE 5 WORKSHOP BAYS',
                ),
                onPressed: isInitializingBays ? null : onInitializeBays,
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 700 ? 3 : 1;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: bays.map((bay) {
            final cardWidth = constraints.maxWidth > 700
                ? (constraints.maxWidth - (crossAxisCount - 1) * 12) /
                    crossAxisCount
                : constraints.maxWidth;
            final isToggling = togglingBayIds.contains(bay.id);

            return SizedBox(
              width: cardWidth,
              child: PitCard(
                accentBorderLeft: bay.isOccupied
                    ? AppColors.accentRed
                    : bay.isMaintenance
                        ? AppColors.warning
                        : AppColors.success,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            bay.name.toUpperCase(),
                            style: AppTypography.labelLarge(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (bay.isOccupied)
                          StatusBadge.danger('OCCUPIED')
                        else if (bay.isMaintenance)
                          StatusBadge.warning('MAINTENANCE')
                        else
                          StatusBadge.success('AVAILABLE'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (bay.isOccupied) ...[
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_car,
                            size: 16,
                            color: AppColors.accentRed,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              bay.vehiclePlate ?? 'Vehicle Assigned',
                              style: AppTypography.headlineSmall(
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bay.vehicleModel ?? 'Vehicle Assigned',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Order: ${bay.currentOrderNumber ?? ''} (${(bay.currentOrderStatus ?? 'active').replaceAll('_', ' ')})',
                        style: AppTypography.telemetrySmall(color: mutedColor),
                      ),
                      const SizedBox(height: 10),
                      _BayQuickActions(
                        bay: bay,
                        hasUndispatched: bay.currentServiceOrderId != null &&
                            undispatchedOrderIds
                                .contains(bay.currentServiceOrderId),
                        onDispatchBay: () => onDispatchBay(bay),
                        onOpenInspectionReview: onOpenInspectionReview,
                        onOpenEstimateBuilder: onOpenEstimateBuilder,
                        onOpenPartRequests: onOpenPartRequests,
                        onOpenQualityControl: onOpenQualityControl,
                        onOpenInvoices: onOpenInvoices,
                        onOpenHandover: onOpenHandover,
                      ),
                    ] else ...[
                      Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          bay.isMaintenance
                              ? 'Bay is in maintenance mode and excluded from intake.'
                              : 'Ready to receive next vehicle operation.',
                          style: AppTypography.bodySmall(color: mutedColor),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: Key('btn_toggle_maintenance_${bay.bayNumber}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: bay.isMaintenance
                                ? AppColors.success
                                : AppColors.warning,
                            side: BorderSide(
                              color: bay.isMaintenance
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                          onPressed: isToggling
                              ? null
                              : () => onToggleMaintenance(bay),
                          icon: isToggling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  bay.isMaintenance
                                      ? Icons.check_circle_outline
                                      : Icons.build_outlined,
                                  size: 16,
                                ),
                          label: Text(
                            bay.isMaintenance
                                ? 'SET AVAILABLE'
                                : 'SET MAINTENANCE',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }
}

class _BayQuickActions extends StatelessWidget {
  const _BayQuickActions({
    required this.bay,
    required this.hasUndispatched,
    required this.onDispatchBay,
    required this.onOpenInspectionReview,
    required this.onOpenEstimateBuilder,
    required this.onOpenPartRequests,
    required this.onOpenQualityControl,
    required this.onOpenInvoices,
    required this.onOpenHandover,
  });

  final WorkshopBayModel bay;
  final bool hasUndispatched;
  final VoidCallback onDispatchBay;
  final ValueChanged<String> onOpenInspectionReview;
  final ValueChanged<String> onOpenEstimateBuilder;
  final VoidCallback onOpenPartRequests;
  final VoidCallback onOpenQualityControl;
  final VoidCallback onOpenInvoices;
  final VoidCallback onOpenHandover;

  @override
  Widget build(BuildContext context) {
    final status = (bay.currentOrderStatus ?? '').toLowerCase();
    final orderId = bay.currentServiceOrderId;
    if (orderId == null || orderId.isEmpty) {
      return const SizedBox.shrink();
    }

    if (status == 'estimate_approved') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          key: Key('btn_dispatch_bay_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('DISPATCH OPERATIONS'),
          onPressed: onDispatchBay,
        ),
      );
    }

    if (status == 'in_progress') {
      if (hasUndispatched) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: Key('btn_bay_action_${bay.bayNumber}'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
              icon: const Icon(Icons.fact_check_outlined, size: 16),
              label: const Text('INSPECTION REVIEW'),
              onPressed: () => onOpenInspectionReview(orderId),
            ),
            ElevatedButton.icon(
              key: Key('btn_dispatch_bay_${bay.bayNumber}'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('DISPATCH SUPPLEMENTARY'),
              onPressed: onDispatchBay,
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            key: Key('status_repair_active_${bay.bayNumber}'),
            child: StatusBadge.success(
              'REPAIR ACTIVE',
              icon: Icons.build_circle_outlined,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('btn_bay_parts_${bay.bayNumber}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.handyman_outlined, size: 16),
                label: const Text('PART REQUESTS'),
                onPressed: onOpenPartRequests,
              ),
              OutlinedButton.icon(
                key: Key('btn_bay_action_${bay.bayNumber}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('INSPECTION'),
                onPressed: () => onOpenInspectionReview(orderId),
              ),
            ],
          ),
        ],
      );
    }

    if (status == 'qc_pending') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.info,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.verified_outlined, size: 16),
          label: const Text('QUALITY CONTROL'),
          onPressed: onOpenQualityControl,
        ),
      );
    }

    if (status == 'completed') {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ElevatedButton.icon(
            key: Key('btn_bay_action_${bay.bayNumber}'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined, size: 16),
            label: const Text('INVOICES'),
            onPressed: onOpenInvoices,
          ),
          OutlinedButton.icon(
            key: Key('btn_bay_handover_${bay.bayNumber}'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
            icon: const Icon(Icons.key_outlined, size: 16),
            label: const Text('HANDOVER'),
            onPressed: onOpenHandover,
          ),
        ],
      );
    }

    if (status == 'closed') {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
          icon: const Icon(Icons.key_outlined, size: 16),
          label: const Text('VEHICLE HANDOVER'),
          onPressed: onOpenHandover,
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ElevatedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.info,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.fact_check_outlined, size: 16),
          label: const Text('INSPECTION REVIEW'),
          onPressed: () => onOpenInspectionReview(orderId),
        ),
        if (status == 'estimate_pending' || status == 'estimate_rejected')
          OutlinedButton.icon(
            key: Key('btn_bay_estimate_${bay.bayNumber}'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
            icon: const Icon(Icons.calculate_outlined, size: 16),
            label: Text(
              status == 'estimate_pending' ? 'APPROVE ESTIMATE' : 'ESTIMATE',
            ),
            onPressed: () => onOpenEstimateBuilder(orderId),
          ),
      ],
    );
  }
}

/// Queue of active orders waiting for bay placement or operation dispatch.
class AdminUnassignedQueueSection extends StatelessWidget {
  const AdminUnassignedQueueSection({
    super.key,
    required this.orders,
    required this.undispatchedOrderIds,
    required this.onAssignBay,
    required this.onDispatchOrder,
    this.onOpenEstimateBuilder,
  });

  final List<ServiceOrderModel> orders;
  final Set<String> undispatchedOrderIds;
  final ValueChanged<ServiceOrderModel> onAssignBay;
  final ValueChanged<ServiceOrderModel> onDispatchOrder;
  final ValueChanged<String>? onOpenEstimateBuilder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    if (orders.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text(
              'No vehicles currently waiting for bay assignment.',
              style: AppTypography.bodyMedium(
                color:
                    isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: orders.map((order) {
        final canDispatch = order.status == 'estimate_approved' ||
            (order.status == 'in_progress' &&
                undispatchedOrderIds.contains(order.id));
        final canOpenEstimate = order.status == 'inspection_completed' ||
            order.status == 'estimate_pending' ||
            order.status == 'estimate_rejected';
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PitCard(
            child: LayoutBuilder(
              builder: (context, c) {
                final isCompact = c.maxWidth < 540;
                final iconBox = Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  child: const Icon(Icons.car_repair, size: 24),
                );

                final detailsCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.orderNumber} • ${order.vehicleDescription}',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Customer: ${order.customerName ?? 'Walk-in'} • Status: ${order.status}',
                      style: AppTypography.bodySmall(color: mutedColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                );

                final actionButtons = Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: Key('btn_assign_bay_${order.id}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.login, size: 16),
                      label: const Text('ASSIGN BAY'),
                      onPressed: () => onAssignBay(order),
                    ),
                    if (canOpenEstimate && onOpenEstimateBuilder != null)
                      ElevatedButton.icon(
                        key: Key('btn_unassigned_estimate_${order.id}'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: order.status == 'estimate_pending'
                              ? AppColors.success
                              : AppColors.info,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppSpacing.roundedSmall,
                          ),
                        ),
                        icon: const Icon(Icons.fact_check_outlined, size: 16),
                        label: Text(
                          order.status == 'estimate_pending'
                              ? 'APPROVE ESTIMATE'
                              : 'CREATE ESTIMATE',
                        ),
                        onPressed: () => onOpenEstimateBuilder!(order.id),
                      ),
                    if (canDispatch)
                      ElevatedButton.icon(
                        key: Key('btn_dispatch_ops_${order.id}'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: AppColors.accentRed,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppSpacing.roundedSmall,
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: Text(
                          order.status == 'in_progress'
                              ? 'DISPATCH SUPPLEMENTARY'
                              : 'DISPATCH OPERATIONS',
                        ),
                        onPressed: () => onDispatchOrder(order),
                      ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          iconBox,
                          const SizedBox(width: 12),
                          Expanded(child: detailsCol),
                        ],
                      ),
                      const SizedBox(height: 10),
                      actionButtons,
                    ],
                  );
                }

                return Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(child: detailsCol),
                    const SizedBox(width: 12),
                    actionButtons,
                  ],
                );
              },
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Live mechanic assistance requests needing helper assignment or resolution.
class AdminAssistanceRequestsSection extends StatelessWidget {
  const AdminAssistanceRequestsSection({
    super.key,
    required this.requests,
    required this.mutatingItemIds,
    required this.onAssignHelper,
    required this.onResolveRequest,
  });

  final List<TaskAssistanceRequestModel> requests;
  final Set<String> mutatingItemIds;
  final ValueChanged<TaskAssistanceRequestModel> onAssignHelper;
  final ValueChanged<TaskAssistanceRequestModel> onResolveRequest;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final activeRequests = requests.where((r) => !r.isResolved).toList();

    return Column(
      key: const Key('section_assistance_requests'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'FLOOR ASSISTANCE REQUESTS (${activeRequests.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (activeRequests.isNotEmpty)
              StatusBadge.warning('${activeRequests.length} ACTIVE'),
          ],
        ),
        const SizedBox(height: 10),
        if (activeRequests.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No active floor assistance requests.',
                  style: AppTypography.bodyMedium(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
              ),
            ),
          )
        else
          ...activeRequests.map((req) {
            final isMutating = mutatingItemIds.contains(req.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('assistance_card_${req.id}'),
                accentBorderLeft:
                    req.isAccepted ? AppColors.info : AppColors.warning,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              req.orderNumber ?? 'Service Order',
                              style: AppTypography.labelLarge(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (req.vehiclePlate != null &&
                                req.vehiclePlate!.isNotEmpty)
                              _FloorPlatePill(plate: req.vehiclePlate!),
                            if (req.assignedBay != null &&
                                req.assignedBay!.isNotEmpty)
                              StatusBadge.info(req.assignedBay!),
                          ],
                        ),
                        req.isAccepted
                            ? StatusBadge.info('ACCEPTED')
                            : StatusBadge.warning('PENDING'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      req.taskTitle ?? 'Operation Task',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Requested by: ${req.requesterName ?? 'Mechanic'}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reason: ${req.reason}',
                      style: AppTypography.bodyMedium(color: textColor),
                    ),
                    if (req.helperName != null &&
                        req.helperName!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Assigned Helper: ${req.helperName}',
                        style: AppTypography.bodySmall(
                          color: AppColors.info,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('btn_assign_helper_${req.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed:
                              isMutating ? null : () => onAssignHelper(req),
                          icon: const Icon(Icons.person_add_outlined, size: 16),
                          label: const Text('ASSIGN HELPER'),
                        ),
                        ElevatedButton.icon(
                          key: Key('btn_resolve_assistance_${req.id}'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                          onPressed:
                              isMutating ? null : () => onResolveRequest(req),
                          icon: const Icon(Icons.check_circle_outline, size: 16),
                          label: const Text('MARK RESOLVED'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Active mid-repair additional findings requiring review, estimate creation, or dismissal.
class AdminAdditionalFindingsSection extends StatelessWidget {
  const AdminAdditionalFindingsSection({
    super.key,
    required this.findings,
    required this.mutatingItemIds,
    required this.onMarkReviewed,
    required this.onOpenReviewEstimate,
    required this.onDismiss,
  });

  final List<AdditionalFindingModel> findings;
  final Set<String> mutatingItemIds;
  final ValueChanged<AdditionalFindingModel> onMarkReviewed;
  final ValueChanged<AdditionalFindingModel> onOpenReviewEstimate;
  final ValueChanged<AdditionalFindingModel> onDismiss;

  StatusBadge _severityBadge(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return StatusBadge.danger(severity.toUpperCase());
      case 'low':
        return StatusBadge.info(severity.toUpperCase());
      case 'medium':
      default:
        return StatusBadge.warning(severity.toUpperCase());
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final activeFindings = findings.where((f) => !f.isResolved).toList();

    return Column(
      key: const Key('section_additional_findings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'ACTIVE ADDITIONAL FINDINGS (${activeFindings.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (activeFindings.isNotEmpty)
              StatusBadge.danger('${activeFindings.length} OPEN'),
          ],
        ),
        const SizedBox(height: 10),
        if (activeFindings.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No active mid-repair additional findings.',
                  style: AppTypography.bodyMedium(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
              ),
            ),
          )
        else
          ...activeFindings.map((finding) {
            final isMutating = mutatingItemIds.contains(finding.id);
            final isReviewed = finding.status == 'reviewed';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('finding_card_${finding.id}'),
                accentBorderLeft: isReviewed ? AppColors.info : AppColors.danger,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              finding.orderNumber ?? 'Service Order',
                              style: AppTypography.labelLarge(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (finding.vehiclePlate != null &&
                                finding.vehiclePlate!.isNotEmpty)
                              _FloorPlatePill(plate: finding.vehiclePlate!),
                            if (finding.assignedBay != null &&
                                finding.assignedBay!.isNotEmpty)
                              StatusBadge.info(finding.assignedBay!),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _severityBadge(finding.severity),
                            isReviewed
                                ? StatusBadge.info('REVIEWED')
                                : StatusBadge.warning(
                                    finding.status.toUpperCase(),
                                  ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      finding.title,
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${finding.taskTitle != null && finding.taskTitle!.isNotEmpty ? 'Task: ${finding.taskTitle} • ' : ''}Reported by: ${finding.reportedByName ?? 'Mechanic'}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      finding.description,
                      style: AppTypography.bodyMedium(color: textColor),
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!isReviewed)
                          OutlinedButton.icon(
                            key: Key('btn_review_finding_${finding.id}'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(44, 44),
                            ),
                            onPressed:
                                isMutating ? null : () => onMarkReviewed(finding),
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('MARK REVIEWED'),
                          ),
                        ElevatedButton.icon(
                          key: Key('btn_open_finding_review_${finding.id}'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.info,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => onOpenReviewEstimate(finding),
                          icon: const Icon(Icons.fact_check_outlined, size: 16),
                          label: const Text('OPEN REVIEW / ESTIMATE'),
                        ),
                        OutlinedButton.icon(
                          key: Key('btn_dismiss_finding_${finding.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                          onPressed:
                              isMutating ? null : () => onDismiss(finding),
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('DISMISS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}

class _FloorPlatePill extends StatelessWidget {
  const _FloorPlatePill({required this.plate});

  final String plate;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.plateBackground,
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: AppColors.borderStrongDark),
      ),
      child: Text(
        plate,
        style: AppTypography.telemetrySmall(
          color: AppColors.plateText,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
