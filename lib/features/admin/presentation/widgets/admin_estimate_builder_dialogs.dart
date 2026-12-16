import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Result returned when an Admin authorizes selected estimate lines at the counter.
class CounterAuthorizationResult {
  const CounterAuthorizationResult({
    required this.approvedIndices,
    required this.preferredPaymentMethod,
    required this.notes,
  });

  final Set<int> approvedIndices;
  final String preferredPaymentMethod;
  final String notes;
}

/// Modal dialog allowing Admin to record walk-in or in-person estimate authorization.
class AdminCounterAuthorizationDialog extends StatefulWidget {
  const AdminCounterAuthorizationDialog({
    super.key,
    required this.customerName,
    required this.isWalkInGuest,
    required this.items,
    required this.taxPercent,
    required this.discountCents,
  });

  final String customerName;
  final bool isWalkInGuest;
  final List<EstimateItemModel> items;
  final double taxPercent;
  final int discountCents;

  @override
  State<AdminCounterAuthorizationDialog> createState() =>
      _AdminCounterAuthorizationDialogState();
}

class _AdminCounterAuthorizationDialogState
    extends State<AdminCounterAuthorizationDialog> {
  static const List<(String value, String label)> _paymentOptions = [
    ('cash', 'Cash'),
    ('qris', 'QRIS'),
    ('card', 'Card'),
    ('bank_transfer', 'Bank Transfer'),
    ('pay_at_handover', 'Pay at Handover'),
  ];

  late Set<int> _selectedIndices;
  late String _preferredPaymentMethod;
  final _notesController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedIndices = {for (var i = 0; i < widget.items.length; i++) i};
    _preferredPaymentMethod =
        widget.isWalkInGuest ? 'cash' : 'pay_at_handover';
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  int get _approvedSubtotalCents {
    var total = 0;
    for (final idx in _selectedIndices) {
      if (idx >= 0 && idx < widget.items.length) {
        total += widget.items[idx].totalPriceCents;
      }
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;

    final subtotal = _approvedSubtotalCents;
    final appliedDiscount =
        subtotal > 0 ? widget.discountCents.clamp(0, subtotal) : 0;
    final taxCents = EstimateModel.calculateTax(
      subtotal,
      discountCents: appliedDiscount,
      taxPercent: widget.taxPercent,
    );
    final grandTotal =
        EstimateModel.calculateGrandTotal(subtotal, taxCents, appliedDiscount);

    return AlertDialog(
      title: Row(
        children: [
          const Icon(
            Icons.verified_outlined,
            color: AppColors.success,
            size: 24,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'APPROVE ESTIMATE AT COUNTER',
              style: AppTypography.headlineSmall(color: textColor),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    widget.customerName,
                    style: AppTypography.labelLarge(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  StatusBadge(
                    label: widget.isWalkInGuest
                        ? 'WALK-IN GUEST (NO APP)'
                        : 'REGISTERED (COUNTER)',
                    type: widget.isWalkInGuest
                        ? StatusBadgeType.warning
                        : StatusBadgeType.info,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                widget.isWalkInGuest
                    ? 'Confirm the items agreed verbally with the walk-in customer at the cashier desk.'
                    : 'Record in-person approval at the counter so workshop dispatch can begin immediately.',
                style: AppTypography.bodySmall(color: mutedColor),
              ),
              const SizedBox(height: 12),
              Text(
                'APPROVED LINE ITEMS (${_selectedIndices.length}/${widget.items.length})',
                style: AppTypography.labelSmall(
                  color: mutedColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                decoration: BoxDecoration(
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(widget.items.length, (index) {
                    final item = widget.items[index];
                    final checked = _selectedIndices.contains(index);
                    return CheckboxListTile(
                      key: Key('chk_counter_item_$index'),
                      value: checked,
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      onChanged: (val) {
                        setState(() {
                          if (val == true) {
                            _selectedIndices.add(index);
                          } else {
                            _selectedIndices.remove(index);
                          }
                        });
                      },
                      title: Text(
                        item.description,
                        style: AppTypography.bodyMedium(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${item.itemType.displayName} x${item.quantity}${item.isOptional ? ' (Optional)' : ''}',
                        style: AppTypography.bodySmall(color: mutedColor),
                      ),
                      secondary: Text(
                        EstimateModel.formatIdr(item.totalPriceCents),
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    );
                  }),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'PLANNED PAYMENT METHOD',
                style: AppTypography.labelSmall(
                  color: mutedColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _paymentOptions.map((option) {
                  final selected = _preferredPaymentMethod == option.$1;
                  return ChoiceChip(
                    key: Key('chip_counter_payment_${option.$1}'),
                    label: Text(option.$2),
                    selected: selected,
                    onSelected: (_) {
                      setState(() => _preferredPaymentMethod = option.$1);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('input_counter_auth_notes'),
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Counter Authorization Notes (Optional)',
                  hintText: 'Verbal approval at workshop counter',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: AppSpacing.p12,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.surfaceElevatedDark
                      : AppColors.surfaceElevatedLight,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _TotalRow(
                      label: 'Approved Subtotal',
                      value: EstimateModel.formatIdr(subtotal),
                      mutedColor: mutedColor,
                      textColor: textColor,
                    ),
                    if (appliedDiscount > 0) ...[
                      const SizedBox(height: 4),
                      _TotalRow(
                        label: 'Discount',
                        value: '-${EstimateModel.formatIdr(appliedDiscount)}',
                        mutedColor: mutedColor,
                        textColor: AppColors.success,
                      ),
                    ],
                    const SizedBox(height: 4),
                    _TotalRow(
                      label: 'PPN (${widget.taxPercent.toStringAsFixed(0)}%)',
                      value: EstimateModel.formatIdr(taxCents),
                      mutedColor: mutedColor,
                      textColor: textColor,
                    ),
                    const Divider(height: 14),
                    _TotalRow(
                      label: 'Authorized Total',
                      value: EstimateModel.formatIdr(grandTotal),
                      mutedColor: textColor,
                      textColor: AppColors.racingRed,
                      isStrong: true,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton.icon(
          key: const Key('btn_confirm_counter_approval'),
          onPressed: _selectedIndices.isEmpty
              ? null
              : () {
                  final rawNotes = _notesController.text.trim();
                  Navigator.of(context).pop(
                    CounterAuthorizationResult(
                      approvedIndices: Set<int>.from(_selectedIndices),
                      preferredPaymentMethod: _preferredPaymentMethod,
                      notes: rawNotes.isNotEmpty
                          ? rawNotes
                          : 'Approved at workshop counter',
                    ),
                  );
                },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          icon: const Icon(Icons.check_circle_outline, size: 18),
          label: Text('APPROVE (${_selectedIndices.length})'),
        ),
      ],
    );
  }
}

/// Modal dialog for recording a customer's decline of an estimate at the counter.
class AdminCounterDeclineDialog extends StatefulWidget {
  const AdminCounterDeclineDialog({
    super.key,
    required this.customerName,
  });

  final String customerName;

  @override
  State<AdminCounterDeclineDialog> createState() =>
      _AdminCounterDeclineDialogState();
}

class _AdminCounterDeclineDialogState extends State<AdminCounterDeclineDialog> {
  static const List<String> _presets = [
    'Price exceeds budget',
    'Customer postponed service',
    'Diagnostic inspection only',
  ];

  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.cancel_outlined, color: AppColors.danger, size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'RECORD COUNTER DECLINE',
              style: AppTypography.headlineSmall(color: textColor),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Record that ${widget.customerName} declined this estimate at the counter.',
                style: AppTypography.bodySmall(color: mutedColor),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  return ActionChip(
                    label: Text(preset),
                    onPressed: () {
                      setState(() => _reasonController.text = preset);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input_counter_decline_reason'),
                controller: _reasonController,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Decline Reason *',
                  hintText: 'Specify why the customer declined...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_counter_decline'),
          onPressed: _reasonController.text.trim().isEmpty
              ? null
              : () => Navigator.of(context).pop(_reasonController.text.trim()),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          child: const Text('CONFIRM DECLINE'),
        ),
      ],
    );
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow({
    required this.label,
    required this.value,
    required this.mutedColor,
    required this.textColor,
    this.isStrong = false,
  });

  final String label;
  final String value;
  final Color mutedColor;
  final Color textColor;
  final bool isStrong;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: isStrong
                ? AppTypography.labelLarge(
                    color: mutedColor,
                    fontWeight: FontWeight.w700,
                  )
                : AppTypography.bodySmall(color: mutedColor),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: isStrong
              ? AppTypography.headlineSmall(color: textColor)
              : AppTypography.telemetrySmall(
                  color: textColor,
                  fontWeight: FontWeight.w600,
                ),
        ),
      ],
    );
  }
}
