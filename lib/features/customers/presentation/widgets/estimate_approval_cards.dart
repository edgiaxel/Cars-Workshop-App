import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/estimates/data/models/estimate_authorization_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top estimate summary card showing vehicle, license plate, service order, and status.
class EstimateHeaderCard extends StatelessWidget {
  const EstimateHeaderCard({
    super.key,
    required this.estimate,
    required this.vehicleName,
    required this.licensePlate,
    required this.orderNumber,
    required this.workshopName,
  });

  final EstimateModel estimate;
  final String vehicleName;
  final String licensePlate;
  final String orderNumber;
  final String workshopName;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return PitCard(
      padding: AppSpacing.p16,
      accentBorderLeft: AppColors.racingRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ESTIMATE FOR SERVICE',
                      style: AppTypography.labelSmall(
                        color: AppColors.racingRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vehicleName.isNotEmpty ? vehicleName : 'Service Vehicle',
                      style: AppTypography.headlineMedium(color: textColor),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: estimate.status.displayName,
                type: estimate.status == EstimateStatus.approved ||
                        estimate.status == EstimateStatus.partiallyApproved
                    ? StatusBadgeType.success
                    : (estimate.status == EstimateStatus.rejected
                        ? StatusBadgeType.danger
                        : StatusBadgeType.warning),
              ),
            ],
          ),
          const Divider(height: 20),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              _HeaderField(
                label: 'LICENSE PLATE',
                value: licensePlate.isNotEmpty ? licensePlate : '-',
                textColor: textColor,
                isMono: true,
              ),
              _HeaderField(
                label: 'SERVICE ORDER',
                value: orderNumber.isNotEmpty ? orderNumber : estimate.serviceOrderId,
                textColor: textColor,
                isMono: true,
              ),
              _HeaderField(
                label: 'REVISION',
                value: estimate.revisionLabel,
                textColor: textColor,
              ),
              _HeaderField(
                label: 'WORKSHOP',
                value: workshopName,
                textColor: textColor,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderField extends StatelessWidget {
  const _HeaderField({
    required this.label,
    required this.value,
    required this.textColor,
    this.isMono = false,
  });

  final String label;
  final String value;
  final Color textColor;
  final bool isMono;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTypography.labelSmall(color: AppColors.textSecondaryLight)),
        const SizedBox(height: 2),
        Text(
          value,
          style: isMono
              ? AppTypography.telemetryMedium(color: textColor, fontWeight: FontWeight.w600)
              : AppTypography.bodyMedium(color: textColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

/// Renders status-specific banners (draft, approved, rejected, or superseded) below the header.
class EstimateStatusBanners extends StatelessWidget {
  const EstimateStatusBanners({
    super.key,
    required this.estimate,
    required this.authorizations,
  });

  final EstimateModel estimate;
  final List<EstimateAuthorizationModel> authorizations;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    if (estimate.status == EstimateStatus.draft) {
      final warningColor = isDark ? AppColors.warningDark : AppColors.warning;
      return Column(
        children: [
          PitCard(
            key: const Key('banner_estimate_draft'),
            accentBorderLeft: warningColor,
            color: warningColor.withValues(alpha: 0.12),
            borderColor: warningColor.withValues(alpha: 0.4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.hourglass_top, color: warningColor, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ESTIMATE BEING PREPARED',
                        style: AppTypography.labelLarge(
                          color: warningColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Your workshop advisor is still finalizing this estimate. Approval controls will become available once it is sent to you.',
                        style: AppTypography.bodySmall(color: textColor),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
      );
    }

    if (estimate.status == EstimateStatus.approved ||
        estimate.status == EstimateStatus.partiallyApproved) {
      return Column(
        children: [
          _buildDecidedBanner(context, isDark, textColor, estimate),
          const SizedBox(height: 12),
          _buildApprovalSuccessCard(),
          const SizedBox(height: 16),
        ],
      );
    }

    if (estimate.status == EstimateStatus.rejected) {
      return Column(
        children: [
          _buildDecidedBanner(context, isDark, textColor, estimate),
          const SizedBox(height: 12),
          _buildRejectionBanner(),
          const SizedBox(height: 16),
        ],
      );
    }

    if (estimate.status == EstimateStatus.superseded) {
      return Column(
        children: [
          _buildDecidedBanner(context, isDark, textColor, estimate),
          const SizedBox(height: 16),
        ],
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildDecidedBanner(
    BuildContext context,
    bool isDark,
    Color textColor,
    EstimateModel est,
  ) {
    final isApproved = est.status == EstimateStatus.approved ||
        est.status == EstimateStatus.partiallyApproved;
    final isRejected = est.status == EstimateStatus.rejected;
    final accentColor = isApproved
        ? (isDark ? AppColors.successDark : AppColors.success)
        : (isRejected
            ? (isDark ? AppColors.dangerDark : AppColors.danger)
            : (isDark ? AppColors.infoDark : AppColors.info));

    return PitCard(
      key: const Key('banner_estimate_decided'),
      accentBorderLeft: accentColor,
      color: accentColor.withValues(alpha: 0.1),
      borderColor: accentColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isApproved
                    ? Icons.verified_outlined
                    : (isRejected ? Icons.cancel_outlined : Icons.history_toggle_off),
                color: accentColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ESTIMATE DECISION RECORDED',
                  style: AppTypography.labelLarge(
                    color: accentColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          StatusBadge(label: est.status.displayName.toUpperCase(), color: accentColor),
          const SizedBox(height: 6),
          Text(
            'This estimate is finalized (${est.status.displayName}). Authorization choices and optional item toggles are locked.',
            style: AppTypography.bodySmall(color: textColor),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_back_to_repair_tracker'),
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.customerTracking),
            icon: const Icon(Icons.timeline, size: 18),
            label: const Text('BACK TO REPAIR TRACKER'),
          ),
        ],
      ),
    );
  }

  Widget _buildApprovalSuccessCard() {
    final latestAuth = authorizations.isNotEmpty ? authorizations.first : null;
    return Container(
      key: const Key('card_approval_confirmation'),
      padding: AppSpacing.p16,
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedCard,
        border: Border.all(color: AppColors.success.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.check_circle, color: AppColors.success, size: 24),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ESTIMATE AUTHORIZED & WORK APPROVED',
                  style: AppTypography.labelLarge(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Your repair authorization has been recorded. PitMate technicians have queued your vehicle for service.',
            style: AppTypography.bodyMedium(),
          ),
          if (latestAuth?.signatureToken != null) ...[
            const SizedBox(height: 8),
            Text(
              'Authorization Ref: ${latestAuth!.signatureToken}',
              style: AppTypography.telemetrySmall(
                color: AppColors.success,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRejectionBanner() {
    return Container(
      key: const Key('card_rejection_banner'),
      padding: AppSpacing.p16,
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedCard,
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cancel, color: AppColors.danger, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'WORK ESTIMATE DECLINED',
                  style: AppTypography.labelLarge(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'You declined this estimate. A workshop service advisor will contact you to discuss alternative options.',
                  style: AppTypography.bodySmall(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Summary row showing Parts, Labor, and optional Package totals side by side.
class EstimateCostBreakdownRow extends StatelessWidget {
  const EstimateCostBreakdownRow({
    super.key,
    required this.partsTotalCents,
    required this.laborTotalCents,
    required this.packagesTotalCents,
  });

  final int partsTotalCents;
  final int laborTotalCents;
  final int packagesTotalCents;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final cards = <Widget>[
      _BreakdownCard(
        icon: Icons.build_circle_outlined,
        iconColor: AppColors.racingRed,
        title: 'PARTS CHARGES',
        amount: EstimateModel.formatIdr(partsTotalCents),
        amountKey: const Key('text_parts_breakdown_total'),
        textColor: textColor,
        mutedColor: mutedColor,
      ),
      _BreakdownCard(
        icon: Icons.engineering_outlined,
        iconColor: AppColors.info,
        title: 'LABOR CHARGES',
        amount: EstimateModel.formatIdr(laborTotalCents),
        amountKey: const Key('text_labor_breakdown_total'),
        textColor: textColor,
        mutedColor: mutedColor,
      ),
      if (packagesTotalCents > 0)
        _BreakdownCard(
          icon: Icons.inventory_2_outlined,
          iconColor: AppColors.warning,
          title: 'PACKAGES',
          amount: EstimateModel.formatIdr(packagesTotalCents),
          textColor: textColor,
          mutedColor: mutedColor,
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i < cards.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              Expanded(child: cards[i]),
              if (i < cards.length - 1) const SizedBox(width: 12),
            ],
          ],
        );
      },
    );
  }
}

class _BreakdownCard extends StatelessWidget {
  const _BreakdownCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.amount,
    required this.textColor,
    required this.mutedColor,
    this.amountKey,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String amount;
  final Color textColor;
  final Color mutedColor;
  final Key? amountKey;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: AppSpacing.p12,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  title,
                  style: AppTypography.labelSmall(color: mutedColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            key: amountKey,
            style: AppTypography.telemetryLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Card listing every part, labor operation, and optional recommendation in the estimate.
class EstimateItemizedTableCard extends StatelessWidget {
  const EstimateItemizedTableCard({
    super.key,
    required this.items,
    required this.selectedOptionalIds,
    required this.canAuthorize,
    required this.onToggleOptional,
  });

  final List<EstimateItemModel> items;
  final Set<String> selectedOptionalIds;
  final bool canAuthorize;
  final void Function(String itemId, bool selected) onToggleOptional;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long, size: 18, color: AppColors.racingRed),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ITEMIZED REPAIR BREAKDOWN',
                  style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Text('${items.length} ITEMS', style: AppTypography.telemetrySmall(color: mutedColor)),
            ],
          ),
          const Divider(height: 24),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const Divider(height: 16),
            itemBuilder: (_, index) {
              final item = items[index];
              final isPart = item.itemType == EstimateItemType.part;
              final typeColor = isPart ? AppColors.racingRed : AppColors.info;

              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item.isOptional)
                    Checkbox(
                      key: Key('chk_optional_item_${item.id}'),
                      value: selectedOptionalIds.contains(item.id),
                      activeColor: AppColors.accentRed,
                      onChanged: canAuthorize
                          ? (val) => onToggleOptional(item.id, val == true)
                          : null,
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: typeColor.withValues(alpha: 0.12),
                                borderRadius: AppSpacing.roundedSmall,
                                border: Border.all(color: typeColor.withValues(alpha: 0.35)),
                              ),
                              child: Text(
                                item.itemType.displayName.toUpperCase(),
                                style: AppTypography.telemetrySmall(
                                  color: typeColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (item.isOptional)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.warning.withValues(alpha: 0.15),
                                  borderRadius: AppSpacing.roundedSmall,
                                ),
                                child: Text(
                                  'OPTIONAL RECOMMENDATION',
                                  style: AppTypography.telemetrySmall(
                                    color: AppColors.warning,
                                    fontWeight: FontWeight.w700,
                                  ).copyWith(fontSize: 9),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.description,
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${item.quantity} × ${item.formattedUnitPrice}',
                          style: AppTypography.telemetrySmall(color: mutedColor),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    item.formattedTotalPrice,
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
      ),
    );
  }
}

/// Bottom totals card showing subtotal, discount, PPN tax, and grand total.
class EstimateGrandTotalCard extends StatelessWidget {
  const EstimateGrandTotalCard({
    super.key,
    required this.estimate,
    required this.taxPercentLabel,
  });

  final EstimateModel estimate;
  final String taxPercentLabel;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      padding: const EdgeInsets.all(20),
      accentBorderTop: AppColors.racingRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _summaryLine('SUBTOTAL (PARTS + LABOR)', estimate.formattedSubtotal, mutedColor, textColor),
          if (estimate.discountCents > 0) ...[
            const SizedBox(height: 8),
            _summaryLine(
              'WORKSHOP DISCOUNT',
              '-${estimate.formattedDiscount}',
              mutedColor,
              AppColors.success,
            ),
          ],
          const SizedBox(height: 8),
          _summaryLine(
            'PPN ($taxPercentLabel% TAX)',
            estimate.formattedTax,
            mutedColor,
            isDark ? AppColors.infoDark : AppColors.info,
          ),
          const Divider(height: 24),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'TOTAL ESTIMATE',
                    style: AppTypography.headlineSmall(color: textColor)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Includes all itemized parts, labor, and PPN',
                    style: AppTypography.bodySmall(color: mutedColor),
                  ),
                ],
              ),
              Text(
                estimate.formattedTotal,
                key: const Key('customer_grand_total_text'),
                style: AppTypography.telemetryLarge(
                  color: AppColors.racingRed,
                  fontWeight: FontWeight.w700,
                ).copyWith(fontSize: 26),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryLine(String label, String value, Color labelColor, Color valueColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(child: Text(label, style: AppTypography.bodyMedium(color: labelColor))),
        const SizedBox(width: 8),
        Text(value, style: AppTypography.telemetryMedium(color: valueColor, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Approve and Decline action bar shown while an estimate is awaiting customer decision.
class EstimateDecisionBar extends StatelessWidget {
  const EstimateDecisionBar({
    super.key,
    required this.isBusy,
    required this.onApprove,
    required this.onReject,
  });

  final bool isBusy;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final rejectBtn = OutlinedButton.icon(
      key: const Key('btn_customer_reject_work'),
      onPressed: isBusy ? null : onReject,
      icon: const Icon(Icons.close, size: 20, color: AppColors.danger),
      label: const Text('Decline Work'),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(120, 52),
        foregroundColor: AppColors.danger,
        side: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    );

    final approveBtn = ElevatedButton.icon(
      key: const Key('btn_customer_approve_work'),
      onPressed: isBusy ? null : onApprove,
      icon: const Icon(Icons.check_circle_outline, size: 22),
      label: const Text('Authorize & Approve Estimate'),
      style: ElevatedButton.styleFrom(
        minimumSize: const Size(180, 52),
        backgroundColor: AppColors.success,
        foregroundColor: Colors.white,
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              approveBtn,
              const SizedBox(height: 12),
              rejectBtn,
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 1, child: rejectBtn),
            const SizedBox(width: 16),
            Expanded(flex: 2, child: approveBtn),
          ],
        );
      },
    );
  }
}
