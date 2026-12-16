import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Dropdown card allowing selection among service orders eligible for a new estimate.
class EstimateOrderSelectorCard extends StatelessWidget {
  const EstimateOrderSelectorCard({
    super.key,
    required this.eligibleOrders,
    required this.selectedOrderId,
    required this.onSelectOrder,
  });

  final List<Map<String, dynamic>> eligibleOrders;
  final String? selectedOrderId;
  final ValueChanged<String> onSelectOrder;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final validValue = eligibleOrders.any((o) => o['id'] == selectedOrderId)
        ? selectedOrderId
        : null;

    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.assignment_outlined, size: 18, color: mutedColor),
          const SizedBox(width: 10),
          Text(
            'SERVICE ORDER',
            style: AppTypography.labelSmall(
              color: mutedColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('dropdown_estimate_order_selector'),
                value: validValue,
                isExpanded: true,
                items: eligibleOrders.map((o) {
                  final id = o['id'] as String;
                  final num = o['order_number'] as String? ?? id;
                  final custMap = o['customers'] as Map?;
                  final cust = custMap?['full_name'] as String? ?? '';
                  final isGuest = custMap?['is_guest'] == true;
                  final channelTag = isGuest ? ' (Walk-in)' : '';
                  final plate =
                      (o['vehicles'] as Map?)?['license_plate'] as String? ??
                          '';
                  final status = o['status'] as String? ?? '';
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(
                      '$num • $cust$channelTag ($plate) [$status]',
                      style: AppTypography.bodyMedium(color: textColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) onSelectOrder(val);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Queue card showing published (`sent`) estimates awaiting customer app or counter authorization.
class EstimatePendingApprovalsCard extends StatelessWidget {
  const EstimatePendingApprovalsCard({
    super.key,
    required this.pendingEstimates,
    required this.selectedEstimateId,
    required this.onSelectEstimate,
  });

  final List<Map<String, dynamic>> pendingEstimates;
  final String? selectedEstimateId;
  final ValueChanged<String> onSelectEstimate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      key: const Key('card_pending_counter_approvals'),
      padding: AppSpacing.p16,
      accentBorderLeft: AppColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.pending_actions_outlined,
                    size: 18,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'AWAITING AUTHORIZATION (APP OR COUNTER)',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label: '${pendingEstimates.length} PENDING',
                type: StatusBadgeType.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: pendingEstimates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final row = pendingEstimates[index];
              final estId = row['id'] as String? ?? '';
              final totalCents = (row['total_cents'] as num?)?.toInt() ?? 0;
              final rev = (row['revision_number'] as num?)?.toInt() ?? 1;
              final isSupplementary = row['is_supplementary'] == true;
              final order = row['service_orders'] as Map<String, dynamic>?;
              final cust = order?['customers'] as Map<String, dynamic>?;
              final veh = order?['vehicles'] as Map<String, dynamic>?;
              final orderNum = order?['order_number'] as String? ?? 'Order';
              final custName = cust?['full_name'] as String? ?? 'Customer';
              final isGuest = cust?['is_guest'] == true;
              final plate = veh?['license_plate'] as String? ?? '-';
              final isCurrent = estId.isNotEmpty && estId == selectedEstimateId;

              return Container(
                padding: AppSpacing.p12,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceElevatedDark
                      : AppColors.surfaceElevatedLight,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: isCurrent ? AppColors.racingRed : borderColor,
                    width: isCurrent ? 1.5 : 1.0,
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '$orderNum ($plate)',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            StatusBadge(
                              label: isGuest
                                  ? 'WALK-IN (NO APP)'
                                  : 'REGISTERED (APP / COUNTER)',
                              type: isGuest
                                  ? StatusBadgeType.warning
                                  : StatusBadgeType.info,
                            ),
                            if (isSupplementary)
                              const StatusBadge(
                                label: 'SUPPLEMENTARY',
                                type: StatusBadgeType.neutral,
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$custName • Rev $rev • ${EstimateModel.formatIdr(totalCents)}',
                          style: AppTypography.bodySmall(color: mutedColor),
                        ),
                      ],
                    ),
                    OutlinedButton.icon(
                      key: Key('btn_open_pending_est_$estId'),
                      onPressed: isCurrent || estId.isEmpty
                          ? null
                          : () => onSelectEstimate(estId),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(120, 44),
                      ),
                      icon: const Icon(Icons.fact_check_outlined, size: 16),
                      label: Text(isCurrent ? 'OPEN NOW' : 'Review & Approve'),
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

/// Top header card showing estimate revision, status badge, and save/publish/counter actions.
class EstimateHeaderBanner extends StatelessWidget {
  const EstimateHeaderBanner({
    super.key,
    required this.estimate,
    required this.isEditable,
    required this.isLoading,
    required this.onSaveDraft,
    required this.onPublishEstimate,
    this.onApproveAtCounter,
    this.onDeclineAtCounter,
    this.isWalkInGuest = false,
  });

  final EstimateModel estimate;
  final bool isEditable;
  final bool isLoading;
  final VoidCallback onSaveDraft;
  final VoidCallback onPublishEstimate;
  final VoidCallback? onApproveAtCounter;
  final VoidCallback? onDeclineAtCounter;
  final bool isWalkInGuest;

  StatusBadgeType _getStatusBadgeType(EstimateStatus status) {
    switch (status) {
      case EstimateStatus.draft:
        return StatusBadgeType.neutral;
      case EstimateStatus.sent:
        return StatusBadgeType.warning;
      case EstimateStatus.approved:
        return StatusBadgeType.success;
      case EstimateStatus.partiallyApproved:
        return StatusBadgeType.info;
      case EstimateStatus.rejected:
        return StatusBadgeType.danger;
      case EstimateStatus.superseded:
        return StatusBadgeType.neutral;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: AppSpacing.p16,
      accentBorderLeft: AppColors.racingRed,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'ESTIMATE BUILDER',
                style: AppTypography.headlineMedium(color: textColor),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.racingRed.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: AppColors.racingRed.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  estimate.revisionLabel.toUpperCase(),
                  style: AppTypography.telemetrySmall(
                    color: AppColors.racingRed,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusBadge(
                label: estimate.status.displayName,
                type: _getStatusBadgeType(estimate.status),
              ),
              if (!isEditable)
                const StatusBadge(
                  label: 'READ ONLY',
                  type: StatusBadgeType.neutral,
                  icon: Icons.lock_outline,
                ),
            ],
          ),
          if (isEditable)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('btn_save_draft'),
                  onPressed: isLoading ? null : onSaveDraft,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Save Draft'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(120, 48),
                  ),
                ),
                ElevatedButton.icon(
                  key: const Key('btn_publish_estimate'),
                  onPressed: isLoading ? null : onPublishEstimate,
                  icon: const Icon(Icons.send_rounded, size: 18),
                  label: const Text('Publish to Customer'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(180, 48),
                    backgroundColor: AppColors.racingRed,
                    foregroundColor: Colors.white,
                  ),
                ),
                if (onApproveAtCounter != null)
                  ElevatedButton.icon(
                    key: const Key('btn_approve_at_counter'),
                    onPressed: isLoading ? null : onApproveAtCounter,
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: Text(
                      isWalkInGuest
                          ? 'Approve at Counter (Walk-in)'
                          : 'Approve at Counter',
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(180, 48),
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                    ),
                  ),
              ],
            )
          else if (estimate.status == EstimateStatus.sent &&
              (onApproveAtCounter != null || onDeclineAtCounter != null))
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (onDeclineAtCounter != null)
                  OutlinedButton.icon(
                    key: const Key('btn_header_decline_sent'),
                    onPressed: isLoading ? null : onDeclineAtCounter,
                    icon: const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Decline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      minimumSize: const Size(110, 48),
                    ),
                  ),
                if (onApproveAtCounter != null)
                  ElevatedButton.icon(
                    key: const Key('btn_header_approve_sent'),
                    onPressed: isLoading ? null : onApproveAtCounter,
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: Text(
                      isWalkInGuest
                          ? 'Approve at Counter (Walk-in)'
                          : 'Approve at Counter',
                    ),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(190, 48),
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Lock notice explaining why a non-draft estimate cannot be modified, with counter controls when pending.
class EstimateReadOnlyBanner extends StatelessWidget {
  const EstimateReadOnlyBanner({
    super.key,
    required this.status,
    required this.onOpenWorkshopFloor,
    required this.onOpenInspectionReview,
    this.authorizationChannel,
    this.preferredPaymentMethod,
    this.isWalkInGuest = false,
    this.isLoading = false,
    this.onApproveAtCounter,
    this.onDeclineAtCounter,
  });

  final EstimateStatus status;
  final VoidCallback onOpenWorkshopFloor;
  final VoidCallback onOpenInspectionReview;
  final String? authorizationChannel;
  final String? preferredPaymentMethod;
  final bool isWalkInGuest;
  final bool isLoading;
  final VoidCallback? onApproveAtCounter;
  final VoidCallback? onDeclineAtCounter;

  String _formatMethodLabel(String method) {
    switch (method.toLowerCase()) {
      case 'cash':
        return 'Cash';
      case 'qris':
        return 'QRIS';
      case 'card':
        return 'Card';
      case 'bank_transfer':
        return 'Bank Transfer';
      case 'pay_at_handover':
        return 'Pay at Handover';
      default:
        return method.toUpperCase();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final Color accentColor;
    final String headline;
    final String description;
    final String ctaLabel;
    final IconData ctaIcon;
    final VoidCallback onCtaTap;

    switch (status) {
      case EstimateStatus.approved:
        accentColor = AppColors.success;
        headline = 'Approved by Customer - Ready for Workshop Dispatch';
        description =
            'This estimate is approved and locked against edits. Open Workshop Floor to dispatch repair operations.';
        ctaLabel = 'OPEN WORKSHOP FLOOR';
        ctaIcon = Icons.warehouse_outlined;
        onCtaTap = onOpenWorkshopFloor;
      case EstimateStatus.partiallyApproved:
        accentColor = AppColors.info;
        headline = 'Partially Approved by Customer - Ready for Workshop Dispatch';
        description =
            'Customer authorized selected items on this estimate. Editing is locked; open Workshop Floor to dispatch approved items.';
        ctaLabel = 'OPEN WORKSHOP FLOOR';
        ctaIcon = Icons.warehouse_outlined;
        onCtaTap = onOpenWorkshopFloor;
      case EstimateStatus.rejected:
        accentColor = AppColors.danger;
        headline = 'Declined by Customer - Estimate Closed';
        description =
            'Customer declined this estimate revision. Editing is locked; review inspection findings before issuing a new revision.';
        ctaLabel = 'VIEW CUSTOMER ORDER';
        ctaIcon = Icons.fact_check_outlined;
        onCtaTap = onOpenInspectionReview;
      case EstimateStatus.superseded:
        accentColor = AppColors.textSecondaryLight;
        headline = 'Superseded Revision - Read Only';
        description =
            'A newer estimate revision replaced this record. Editing is disabled.';
        ctaLabel = 'VIEW CUSTOMER ORDER';
        ctaIcon = Icons.fact_check_outlined;
        onCtaTap = onOpenInspectionReview;
      case EstimateStatus.sent:
      case EstimateStatus.draft:
        accentColor = AppColors.warning;
        headline = 'Sent to Customer - Awaiting Authorization';
        description = isWalkInGuest
            ? 'Walk-in guest has no app account. Confirm estimate pricing with the customer and authorize directly at the Admin Counter.'
            : 'Published to the customer app. Customer can approve on their phone or Admin can authorize in person at the counter.';
        ctaLabel = 'VIEW CUSTOMER ORDER';
        ctaIcon = Icons.fact_check_outlined;
        onCtaTap = onOpenInspectionReview;
    }

    return PitCard(
      key: const Key('banner_estimate_readonly'),
      padding: AppSpacing.p16,
      accentBorderLeft: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lock_outline, size: 20, color: accentColor),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      headline,
                      style: AppTypography.labelLarge(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (authorizationChannel != null &&
                  authorizationChannel!.isNotEmpty)
                StatusBadge(
                  key: const Key('badge_authorization_channel'),
                  label: authorizationChannel == 'admin_counter'
                      ? 'AUTHORIZED AT ADMIN COUNTER'
                      : 'AUTHORIZED VIA CUSTOMER APP',
                  type: authorizationChannel == 'admin_counter'
                      ? StatusBadgeType.info
                      : StatusBadgeType.success,
                ),
              if (preferredPaymentMethod != null &&
                  preferredPaymentMethod!.isNotEmpty)
                StatusBadge(
                  label:
                      'PLANNED: ${_formatMethodLabel(preferredPaymentMethod!).toUpperCase()}',
                  type: StatusBadgeType.neutral,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(description, style: AppTypography.bodySmall(color: mutedColor)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (status == EstimateStatus.sent && onApproveAtCounter != null)
                ElevatedButton.icon(
                  key: const Key('btn_counter_approve_sent'),
                  onPressed: isLoading ? null : onApproveAtCounter,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(44, 44),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.verified_outlined, size: 18),
                  label: const Text('APPROVE AT COUNTER'),
                ),
              if (status == EstimateStatus.sent && onDeclineAtCounter != null)
                OutlinedButton.icon(
                  key: const Key('btn_counter_decline_sent'),
                  onPressed: isLoading ? null : onDeclineAtCounter,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 18),
                  label: const Text('DECLINE AT COUNTER'),
                ),
              ElevatedButton.icon(
                key: const Key('btn_readonly_next_step'),
                onPressed: onCtaTap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                  elevation: 0,
                ),
                icon: Icon(ctaIcon, size: 18),
                label: Text(ctaLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Service order, vehicle, odometer, bay, and complaint summary card.
class EstimateOrderTelemetryCard extends StatelessWidget {
  const EstimateOrderTelemetryCard({
    super.key,
    required this.orderNumber,
    required this.customerName,
    required this.customerPhone,
    required this.vehicleDisplay,
    required this.licensePlate,
    required this.odometerKm,
    required this.assignedBay,
    required this.complaint,
    required this.linkedTemplate,
    this.isWalkInGuest,
    this.hasAppAccount,
  });

  final String orderNumber;
  final String customerName;
  final String customerPhone;
  final String vehicleDisplay;
  final String licensePlate;
  final int odometerKm;
  final String assignedBay;
  final String complaint;
  final ServiceTemplateModel? linkedTemplate;
  final bool? isWalkInGuest;
  final bool? hasAppAccount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.speed, size: 18, color: AppColors.racingRed),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'SERVICE ORDER TELEMETRY',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (isWalkInGuest != null)
                    StatusBadge(
                      key: const Key('badge_estimate_customer_channel'),
                      label: isWalkInGuest!
                          ? 'WALK-IN GUEST (NO APP)'
                          : (hasAppAccount == true
                              ? 'REGISTERED APP CUSTOMER'
                              : 'REGISTERED (COUNTER)'),
                      type: isWalkInGuest!
                          ? StatusBadgeType.warning
                          : (hasAppAccount == true
                              ? StatusBadgeType.success
                              : StatusBadgeType.info),
                    ),
                  if (linkedTemplate != null)
                    KeyedSubtree(
                      key: const Key('badge_estimate_linked_template'),
                      child: StatusBadge.info(
                        linkedTemplate!.name,
                        icon: Icons.layers_outlined,
                      ),
                    ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceElevatedDark
                          : AppColors.surfaceElevatedLight,
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(color: borderColor),
                    ),
                    child: Text(
                      orderNumber,
                      style: AppTypography.telemetryMedium(
                        color: AppColors.racingRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 24),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _TelemetryField(
                label: 'CUSTOMER',
                value: customerName,
                icon: Icons.person_outline,
                mutedColor: mutedColor,
                textColor: textColor,
              ),
              _TelemetryField(
                label: 'PHONE',
                value: customerPhone,
                icon: Icons.phone_outlined,
                mutedColor: mutedColor,
                textColor: textColor,
              ),
              _TelemetryField(
                label: 'VEHICLE',
                value: vehicleDisplay,
                icon: Icons.directions_car_outlined,
                mutedColor: mutedColor,
                textColor: textColor,
              ),
              _TelemetryField(
                label: 'PLATE',
                value: licensePlate,
                icon: Icons.badge_outlined,
                mutedColor: mutedColor,
                textColor: textColor,
                isMono: true,
              ),
              _TelemetryField(
                label: 'ODOMETER',
                value: '$odometerKm KM',
                icon: Icons.timeline,
                mutedColor: mutedColor,
                textColor: textColor,
                isMono: true,
              ),
              _TelemetryField(
                label: 'BAY',
                value: assignedBay,
                icon: Icons.warehouse_outlined,
                mutedColor: mutedColor,
                textColor: textColor,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: AppSpacing.p12,
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceElevatedDark
                  : AppColors.surfaceElevatedLight,
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: borderColor),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.report_problem_outlined,
                  size: 16,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      text: 'Customer Complaint: ',
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                      children: [
                        TextSpan(
                          text: complaint,
                          style: AppTypography.bodySmall(color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TelemetryField extends StatelessWidget {
  const _TelemetryField({
    required this.label,
    required this.value,
    required this.icon,
    required this.mutedColor,
    required this.textColor,
    this.isMono = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color mutedColor;
  final Color textColor;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: mutedColor),
            const SizedBox(width: 4),
            Text(label, style: AppTypography.labelSmall(color: mutedColor)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: isMono
              ? AppTypography.telemetryMedium(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                )
              : AppTypography.bodyMedium(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
        ),
      ],
    );
  }
}

/// Card listing recorded diagnostic findings with quick "Add Line" shortcuts.
class EstimateFindingsImportCard extends StatelessWidget {
  const EstimateFindingsImportCard({
    super.key,
    required this.findings,
    required this.isEditable,
    required this.onAddFromFinding,
  });

  final List<Map<String, dynamic>> findings;
  final bool isEditable;
  final void Function(Map<String, dynamic> finding) onAddFromFinding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.health_and_safety_outlined,
                    size: 18,
                    color: AppColors.info,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'DIAGNOSTIC FINDINGS & INSPECTION SUMMARY',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${findings.length} FINDINGS RECORDED',
                style: AppTypography.telemetrySmall(color: mutedColor),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (findings.isEmpty)
            Text(
              'No inspection findings imported for this order yet. Add parts or labor lines directly below.',
              style: AppTypography.bodySmall(color: mutedColor),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: findings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final finding = findings[index];
                final severity = finding['severity'] as String? ?? 'low';
                final badgeType = severity == 'urgent'
                    ? StatusBadgeType.danger
                    : (severity == 'medium'
                        ? StatusBadgeType.warning
                        : StatusBadgeType.info);

                return Container(
                  padding: AppSpacing.p12,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      StatusBadge(
                        label: severity.toUpperCase(),
                        type: badgeType,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              finding['item_name'] as String,
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              finding['notes'] as String,
                              style: AppTypography.bodySmall(color: mutedColor),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Action: ${finding['recommended_action']}',
                              style: AppTypography.bodySmall(
                                color: AppColors.racingRed,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: Key('btn_add_finding_line_$index'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(110, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                        ),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add Line'),
                        onPressed:
                            isEditable ? () => onAddFromFinding(finding) : null,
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

/// Interactive line-item editor card supporting parts, labor, packages, and templates.
class EstimateItemizedLinesCard extends StatelessWidget {
  const EstimateItemizedLinesCard({
    super.key,
    required this.items,
    required this.isEditable,
    required this.linkedTemplate,
    required this.onAddItem,
    required this.onApplyTemplateLines,
    required this.onChangeType,
    required this.onChangeDescription,
    required this.onRemoveItem,
    required this.onChangeQuantity,
    required this.onChangeUnitPrice,
    required this.onToggleOptional,
  });

  final List<EstimateItemModel> items;
  final bool isEditable;
  final ServiceTemplateModel? linkedTemplate;
  final ValueChanged<EstimateItemType> onAddItem;
  final VoidCallback onApplyTemplateLines;
  final void Function(int index, EstimateItemType type) onChangeType;
  final void Function(int index, String description) onChangeDescription;
  final ValueChanged<int> onRemoveItem;
  final void Function(int index, int delta) onChangeQuantity;
  final void Function(int index, int unitPriceIdr) onChangeUnitPrice;
  final void Function(int index, bool isOptional) onToggleOptional;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.list_alt,
                    size: 18,
                    color: AppColors.racingRed,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'ITEMIZED LINES EDITOR',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_add_part'),
                    onPressed:
                        isEditable ? () => onAddItem(EstimateItemType.part) : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+ Part'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 48),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_add_labor'),
                    onPressed: isEditable
                        ? () => onAddItem(EstimateItemType.labor)
                        : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+ Labor'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 48),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_add_package'),
                    onPressed: isEditable
                        ? () => onAddItem(EstimateItemType.package)
                        : null,
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('+ Package'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 48),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 24),
          if (isEditable &&
              linkedTemplate != null &&
              linkedTemplate!.defaultEstimateItems.isNotEmpty) ...[
            Container(
              key: const Key('banner_apply_template_lines'),
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: AppColors.info.withValues(alpha: 0.10),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(
                  color: AppColors.info.withValues(alpha: 0.35),
                ),
              ),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.layers_outlined,
                        size: 18,
                        color: AppColors.info,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${linkedTemplate!.name}: ${linkedTemplate!.defaultEstimateItems.length} standard line(s) available',
                          style: AppTypography.bodySmall(
                            color: textColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_apply_template_lines'),
                    onPressed: onApplyTemplateLines,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.info,
                      side: const BorderSide(color: AppColors.info),
                    ),
                    icon: const Icon(Icons.playlist_add, size: 18),
                    label: const Text('Apply Template Lines'),
                  ),
                ],
              ),
            ),
          ],
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No line items added yet. Click "+ Part" or "+ Labor" to create estimate lines.',
                  style: AppTypography.bodyMedium(color: mutedColor),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final item = items[index];
                return Container(
                  key: Key('estimate_item_row_$index'),
                  padding: AppSpacing.p12,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(
                      color: item.isOptional
                          ? AppColors.warning.withValues(alpha: 0.5)
                          : borderColor,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          DropdownButton<EstimateItemType>(
                            key: Key('item_type_dropdown_$index'),
                            value: item.itemType,
                            underline: const SizedBox(),
                            items: EstimateItemType.values.map((t) {
                              return DropdownMenuItem(
                                value: t,
                                child: Text(
                                  t.displayName.toUpperCase(),
                                  style: AppTypography.labelMedium(
                                    color: textColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              );
                            }).toList(),
                            onChanged: isEditable
                                ? (newType) {
                                    if (newType != null) {
                                      onChangeType(index, newType);
                                    }
                                  }
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              key: Key('item_desc_field_$index'),
                              initialValue: item.description,
                              enabled: isEditable,
                              readOnly: !isEditable,
                              decoration: InputDecoration(
                                hintText: 'Item description or part SKU',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: AppSpacing.roundedSmall,
                                ),
                              ),
                              style: AppTypography.bodyMedium(color: textColor),
                              onChanged: (val) =>
                                  onChangeDescription(index, val),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            key: Key('btn_delete_item_$index'),
                            icon: Icon(
                              Icons.delete_outline,
                              size: 20,
                              color:
                                  isEditable ? AppColors.danger : mutedColor,
                            ),
                            tooltip: 'Delete Line',
                            onPressed:
                                isEditable ? () => onRemoveItem(index) : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  key: Key('btn_decrement_qty_$index'),
                                  icon: const Icon(Icons.remove, size: 16),
                                  tooltip: 'Decrease Quantity',
                                  onPressed: isEditable
                                      ? () => onChangeQuantity(index, -1)
                                      : null,
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 8),
                                  child: Text(
                                    '${item.quantity}',
                                    key: Key('item_qty_text_$index'),
                                    style: AppTypography.telemetryMedium(
                                      color: textColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  key: Key('btn_increment_qty_$index'),
                                  icon: const Icon(Icons.add, size: 16),
                                  tooltip: 'Increase Quantity',
                                  onPressed: isEditable
                                      ? () => onChangeQuantity(index, 1)
                                      : null,
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 170,
                            child: TextFormField(
                              key: Key('item_unit_price_field_$index'),
                              initialValue:
                                  EstimateModel.centsToIdr(item.unitPriceCents)
                                      .toString(),
                              enabled: isEditable,
                              readOnly: !isEditable,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: InputDecoration(
                                prefixText: 'Rp ',
                                labelText: 'Unit Price (IDR)',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: AppSpacing.roundedSmall,
                                ),
                              ),
                              style:
                                  AppTypography.telemetryMedium(color: textColor),
                              onChanged: (val) {
                                final price = int.tryParse(val) ?? 0;
                                onChangeUnitPrice(index, price);
                              },
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'LINE TOTAL',
                                style: AppTypography.labelSmall(color: mutedColor),
                              ),
                              Text(
                                item.formattedTotalPrice,
                                key: Key('item_total_price_text_$index'),
                                style: AppTypography.telemetryMedium(
                                  color: AppColors.racingRed,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Tooltip(
                            message: 'Mark as optional customer recommendation',
                            child: FilterChip(
                              key: Key('item_optional_chip_$index'),
                              label: const Text('OPTIONAL'),
                              selected: item.isOptional,
                              onSelected: isEditable
                                  ? (val) => onToggleOptional(index, val)
                                  : null,
                              selectedColor:
                                  AppColors.warning.withValues(alpha: 0.25),
                              checkmarkColor: AppColors.warning,
                              labelStyle: AppTypography.telemetrySmall(
                                color: item.isOptional
                                    ? AppColors.warning
                                    : mutedColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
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

/// Customer notes input card + totals summary card (subtotal, discount, PPN, grand total).
class EstimateFinancialSummarySection extends StatelessWidget {
  const EstimateFinancialSummarySection({
    super.key,
    required this.estimate,
    required this.taxPercent,
    required this.isEditable,
    required this.notesController,
    required this.discountController,
    required this.onNotesChanged,
    required this.onDiscountChanged,
  });

  final EstimateModel estimate;
  final double taxPercent;
  final bool isEditable;
  final TextEditingController notesController;
  final TextEditingController discountController;
  final ValueChanged<String> onNotesChanged;
  final VoidCallback onDiscountChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final taxLabel = taxPercent == taxPercent.roundToDouble()
        ? taxPercent.toStringAsFixed(0)
        : taxPercent.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PitCard(
          padding: AppSpacing.p16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'WORKSHOP NOTES FOR CUSTOMER',
                style: AppTypography.labelLarge(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('field_estimate_notes'),
                controller: notesController,
                enabled: isEditable,
                readOnly: !isEditable,
                maxLines: 4,
                decoration: InputDecoration(
                  hintText:
                      'Include warranties, turnaround timeframe, or technician recommendations...',
                  border: OutlineInputBorder(
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                ),
                style: AppTypography.bodyMedium(color: textColor),
                onChanged: onNotesChanged,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PitCard(
          padding: AppSpacing.p16,
          accentBorderLeft: AppColors.racingRed,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FINANCIAL SUMMARY',
                style: AppTypography.labelLarge(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Divider(height: 20),
              _SummaryRow(
                label: 'SUBTOTAL (EXCL. TAX)',
                value: estimate.formattedSubtotal,
                color: textColor,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'DISCOUNT (IDR)',
                      style: AppTypography.bodyMedium(color: mutedColor),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 140,
                    child: TextFormField(
                      key: const Key('field_discount_input'),
                      controller: discountController,
                      enabled: isEditable,
                      readOnly: !isEditable,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        prefixText: 'Rp ',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: AppSpacing.roundedSmall,
                        ),
                      ),
                      style: AppTypography.telemetryMedium(color: textColor),
                      onChanged: (_) => onDiscountChanged(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _SummaryRow(
                label: 'PPN ($taxLabel% TAX AFTER DISCOUNT)',
                value: estimate.formattedTax,
                color: isDark ? AppColors.infoDark : AppColors.info,
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'GRAND TOTAL',
                      style: AppTypography.headlineSmall(
                        color: textColor,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    estimate.formattedTotal,
                    key: const Key('text_grand_total'),
                    style: AppTypography.telemetryLarge(
                      color: AppColors.racingRed,
                      fontWeight: FontWeight.w700,
                    ).copyWith(fontSize: 22),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(label, style: AppTypography.bodyMedium(color: color)),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: AppTypography.telemetryMedium(
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
