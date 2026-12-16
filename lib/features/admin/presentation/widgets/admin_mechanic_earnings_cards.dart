import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Four-metric compensation summary strip for payroll administration.
class AdminCompensationMetricsRow extends StatelessWidget {
  const AdminCompensationMetricsRow({
    super.key,
    required this.totalBaseSalaryCents,
    required this.totalOperationIncentivesCents,
    required this.totalAdjustmentsCents,
    required this.activeMechanicsCount,
    required this.isNarrow,
  });

  final int totalBaseSalaryCents;
  final int totalOperationIncentivesCents;
  final int totalAdjustmentsCents;
  final int activeMechanicsCount;
  final bool isNarrow;

  @override
  Widget build(BuildContext context) {
    Widget metricCard(String label, String value, Color accent) {
      return SizedBox(
        width: isNarrow ? double.infinity : 280,
        child: PitCard(
          accentBorderLeft: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTypography.telemetrySmall(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ).copyWith(fontSize: 11),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: AppTypography.headlineSmall()
                    .copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      );
    }

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        metricCard(
          'TOTAL BASE PAYROLL',
          CurrencyFormatter.formatIdr(totalBaseSalaryCents),
          AppColors.info,
        ),
        metricCard(
          'OPERATION INCENTIVES',
          CurrencyFormatter.formatIdr(totalOperationIncentivesCents),
          AppColors.warning,
        ),
        metricCard(
          'NET ADJUSTMENTS',
          CurrencyFormatter.formatIdr(totalAdjustmentsCents),
          totalAdjustmentsCents >= 0 ? AppColors.success : AppColors.accentRed,
        ),
        metricCard(
          'ACTIVE MECHANICS',
          '$activeMechanicsCount',
          AppColors.accentRed,
        ),
      ],
    );
  }
}

/// Card displaying a mechanic's base salary, incentive % and default lead split.
class AdminMechanicProfileCard extends StatelessWidget {
  const AdminMechanicProfileCard({
    super.key,
    required this.profile,
    required this.onConfigure,
    required this.onAdjust,
  });

  final MechanicCompensationProfile profile;
  final VoidCallback onConfigure;
  final VoidCallback onAdjust;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final shortId = profile.mechanicId.length > 8
        ? profile.mechanicId.substring(0, 8)
        : profile.mechanicId;

    Widget detailCell(String label, String value) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              letterSpacing: 0.8,
              color: subtextColor,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: AppTypography.telemetrySmall(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }

    return PitCard(
      accentBorderLeft: profile.isConfigured ? null : AppColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          profile.mechanicName ?? 'Technician $shortId',
                          style: AppTypography.headlineSmall(color: textColor)
                              .copyWith(fontWeight: FontWeight.w700),
                        ),
                        if (!profile.isConfigured)
                          const StatusBadge(
                            label: 'NOT CONFIGURED',
                            type: StatusBadgeType.warning,
                          ),
                      ],
                    ),
                    Text(
                      profile.mechanicEmail ?? 'Active Mechanic',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: Key('btn_configure_comp_${profile.mechanicId}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.settings, size: 14),
                      label: Text(
                        profile.isConfigured ? 'EDIT COMP' : 'CONFIGURE',
                        style: const TextStyle(fontSize: 12),
                      ),
                      onPressed: onConfigure,
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.add_circle_outline, size: 14),
                      label: const Text(
                        'ADJUST',
                        style: TextStyle(fontSize: 12),
                      ),
                      onPressed: onAdjust,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              detailCell(
                'BASE SALARY',
                CurrencyFormatter.formatIdr(profile.baseSalaryCents),
              ),
              detailCell(
                'INCENTIVE RATE',
                '${profile.incentivePercentage}% of labor',
              ),
              detailCell(
                'LEAD SPLIT',
                '${profile.defaultLeadSharePercentage}% default',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Card displaying an accrued or approved mechanic operation incentive with payout trigger.
class AdminEarningAllocationCard extends StatelessWidget {
  const AdminEarningAllocationCard({
    super.key,
    required this.allocation,
    required this.isPaying,
    required this.onMarkPaid,
  });

  final MechanicEarningAllocation allocation;
  final bool isPaying;
  final VoidCallback onMarkPaid;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final rawStatus = (allocation.earningStatus ?? 'accrued').trim();
    final normalizedStatus = rawStatus.toLowerCase();
    final isPaid = normalizedStatus == 'paid';
    final isApproved = normalizedStatus == 'approved';

    final StatusBadgeType badgeType;
    final Color accentColor;
    if (isPaid) {
      badgeType = StatusBadgeType.success;
      accentColor = AppColors.success;
    } else if (isApproved) {
      badgeType = StatusBadgeType.info;
      accentColor = AppColors.info;
    } else {
      badgeType = StatusBadgeType.warning;
      accentColor = AppColors.warning;
    }

    final roleLabel = allocation.isLead
        ? 'LEAD (${allocation.sharePercentage.toStringAsFixed(0)}%)'
        : 'HELPER (${allocation.sharePercentage.toStringAsFixed(0)}%)';

    return PitCard(
      accentBorderLeft: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          allocation.orderNumber ?? 'Service Order',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.accentRed,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        StatusBadge(
                          label: rawStatus.toUpperCase(),
                          type: badgeType,
                        ),
                        StatusBadge(
                          label: roleLabel,
                          type: StatusBadgeType.neutral,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      allocation.taskTitle ?? 'Operation Incentive',
                      style: AppTypography.bodyLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Technician: ${allocation.mechanicName ?? allocation.mechanicId}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      CurrencyFormatter.formatIdr(allocation.allocatedCents),
                      style: AppTypography.telemetryMedium(
                        color: accentColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isPaid)
                      ElevatedButton.icon(
                        key: Key(
                          'btn_mark_earning_paid_${allocation.earningId}',
                        ),
                        onPressed: isPaying ? null : onMarkPaid,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 44),
                        ),
                        icon: isPaying
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline, size: 16),
                        label: const Text(
                          'MARK PAID',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Card displaying an audited bonus, deduction, or payroll adjustment ledger entry.
class AdminPayrollAdjustmentCard extends StatelessWidget {
  const AdminPayrollAdjustmentCard({
    super.key,
    required this.adjustment,
  });

  final MechanicPayrollAdjustment adjustment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final accent =
        adjustment.isDeduction ? AppColors.accentRed : AppColors.success;

    return PitCard(
      accentBorderLeft: accent,
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: 12,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      adjustment.mechanicName ?? 'Technician',
                      style: AppTypography.labelMedium(color: textColor)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    StatusBadge(
                      label: adjustment.adjustmentType.toUpperCase(),
                      color: accent,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Reason: ${adjustment.reason}',
                  style: AppTypography.bodySmall(color: subtextColor),
                ),
              ],
            ),
            Text(
              '${adjustment.isDeduction ? "-" : "+"}${CurrencyFormatter.formatIdr(adjustment.amountCents)}',
              style: AppTypography.telemetryMedium(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens dialog to update a mechanic's base salary, incentive %, and default lead share.
Future<void> showEditCompensationProfileDialog({
  required BuildContext context,
  required MechanicCompensationProfile profile,
  required MechanicCompensationRepository repository,
  required Future<void> Function() onSaved,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final salaryController = TextEditingController(
    text: (profile.baseSalaryCents ~/ 100).toString(),
  );
  final incentiveController = TextEditingController(
    text: profile.incentivePercentage.toStringAsFixed(1),
  );
  final splitController = TextEditingController(
    text: profile.defaultLeadSharePercentage.toStringAsFixed(1),
  );

  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: Text(
          'CONFIGURE COMPENSATION',
          style: AppTypography.headlineSmall(
            color:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Mechanic: ${profile.mechanicName ?? profile.mechanicId}'),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input_base_salary'),
                controller: salaryController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Base Salary (Rp)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input_incentive_percentage'),
                controller: incentiveController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Standard Incentive (% of Labor)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input_lead_split_percentage'),
                controller: splitController,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Default Lead Split (%)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_save_compensation_profile'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 44),
            ),
            onPressed: () async {
              final salary = int.tryParse(salaryController.text.trim()) ?? -1;
              final incentive =
                  double.tryParse(incentiveController.text.trim()) ?? -1;
              final split =
                  double.tryParse(splitController.text.trim()) ?? -1;

              if (salary < 0 || incentive < 0 || split < 0 || split > 100) {
                showPitErrorDialog(
                  ctx,
                  title: 'INVALID INPUT',
                  message:
                      'Values must be non-negative, and split must be between 0% and 100%.',
                );
                return;
              }

              Navigator.pop(ctx);
              try {
                await repository.updateProfile(
                  mechanicId: profile.mechanicId,
                  baseSalaryCents: salary * 100,
                  incentivePercentage: incentive,
                  defaultLeadSharePercentage: split,
                );
                await onSaved();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Compensation profile updated successfully.',
                      ),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  showPitErrorDialog(
                    context,
                    title: 'UPDATE FAILED',
                    message: e.toString().replaceAll('Exception: ', ''),
                  );
                }
              }
            },
            child: const Text('SAVE SETTINGS'),
          ),
        ],
      ),
    );
  } finally {
    salaryController.dispose();
    incentiveController.dispose();
    splitController.dispose();
  }
}

/// Opens dialog to record an audited bonus, deduction, or payroll adjustment.
Future<void> showPayrollAdjustmentDialog({
  required BuildContext context,
  required String mechanicId,
  required String mechanicName,
  required MechanicCompensationRepository repository,
  required Future<void> Function() onRecorded,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  String selectedType = 'bonus';
  final amountController = TextEditingController();
  final reasonController = TextEditingController();

  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          backgroundColor:
              isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          title: Text(
            'RECORD PAYROLL ADJUSTMENT',
            style: AppTypography.headlineSmall(
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.graphitePrimary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mechanic: $mechanicName'),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  dropdownColor:
                      isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                  decoration: const InputDecoration(
                    labelText: 'Adjustment Type',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'bonus',
                      child: Text('Performance Bonus (+)'),
                    ),
                    DropdownMenuItem(
                      value: 'deduction',
                      child: Text('Deduction / Tool Charge (-)'),
                    ),
                    DropdownMenuItem(
                      value: 'adjustment',
                      child: Text('Correction / Audit Adjustment'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedType = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_adjustment_amount'),
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Adjustment Amount (Rp)',
                    hintText: '250000',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_adjustment_reason'),
                  controller: reasonController,
                  decoration: const InputDecoration(
                    labelText: 'Mandatory Audit Reason',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_adjustment'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                minimumSize: const Size(44, 44),
              ),
              onPressed: () async {
                final amount = int.tryParse(amountController.text.trim()) ?? 0;
                final reason = reasonController.text.trim();

                if (amount <= 0 || reason.isEmpty) {
                  showPitErrorDialog(
                    ctx,
                    title: 'VALIDATION ERROR',
                    message:
                        'Amount must be positive and audit reason is strictly required.',
                  );
                  return;
                }

                Navigator.pop(ctx);
                try {
                  await repository.adjustCompensation(
                    mechanicId: mechanicId,
                    amountCents: amount * 100,
                    type: selectedType,
                    reason: reason,
                  );
                  await onRecorded();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Payroll adjustment recorded and audited.'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    showPitErrorDialog(
                      context,
                      title: 'ADJUSTMENT FAILED',
                      message: e.toString().replaceAll('Exception: ', ''),
                    );
                  }
                }
              },
              child: const Text('RECORD ADJUSTMENT'),
            ),
          ],
        ),
      ),
    );
  } finally {
    amountController.dispose();
    reasonController.dispose();
  }
}
