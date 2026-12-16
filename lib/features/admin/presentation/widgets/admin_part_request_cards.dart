import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Card displaying a mechanic part request with fulfill, custom quantity, or reject actions.
class AdminPartRequestCard extends StatelessWidget {
  const AdminPartRequestCard({
    super.key,
    required this.request,
    required this.isTerminal,
    required this.availableStock,
    required this.onReject,
    required this.onCustomQty,
    required this.onIssueFullRemaining,
  });

  final PartRequestModel request;
  final bool isTerminal;
  final int? availableStock;
  final VoidCallback onReject;
  final VoidCallback onCustomQty;
  final VoidCallback onIssueFullRemaining;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final badgeColor = request.isPending
        ? AppColors.warning
        : request.isFulfilled
            ? AppColors.success
            : (request.isRejected || request.status == 'unavailable')
                ? AppColors.danger
                : AppColors.info;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: PitCard(
        key: Key('part_request_card_${request.id}'),
        accentBorderLeft: badgeColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.handyman_outlined,
                      size: 20,
                      color: AppColors.accentRed,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      request.partSku ?? 'PART',
                      style: AppTypography.labelLarge(color: AppColors.accentRed)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                StatusBadge(
                  label: request.status.replaceAll('_', ' ').toUpperCase(),
                  color: badgeColor,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              request.partName ?? 'Requested Item',
              style: AppTypography.bodyMedium(color: textColor)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
            if ((request.orderNumber != null &&
                    request.orderNumber!.isNotEmpty) ||
                (request.vehiclePlate != null &&
                    request.vehiclePlate!.isNotEmpty) ||
                (request.taskTitle != null &&
                    request.taskTitle!.isNotEmpty)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (request.orderNumber != null &&
                      request.orderNumber!.isNotEmpty)
                    Text(
                      request.orderNumber!,
                      style: AppTypography.telemetrySmall(
                        color: AppColors.info,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (request.vehiclePlate != null &&
                      request.vehiclePlate!.isNotEmpty)
                    _PartPlatePill(plate: request.vehiclePlate!),
                  if (request.taskTitle != null &&
                      request.taskTitle!.isNotEmpty)
                    Text(
                      'Task: ${request.taskTitle!}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text(
                  'Requested: ${request.quantityRequested} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall(color: textColor),
                ),
                Text(
                  'Fulfilled: ${request.quantityFulfilled} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall(color: AppColors.success),
                ),
                Text(
                  'Remaining: ${request.remainingQuantity} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall().copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                  ),
                ),
                if (availableStock != null)
                  Text(
                    'In Stock: $availableStock ${request.partUnit ?? "pcs"}',
                    style: AppTypography.bodySmall(
                      color: availableStock! > 0
                          ? AppColors.info
                          : AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (request.notes != null && request.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Note: ${request.notes!}',
                style: AppTypography.bodySmall(color: subtextColor),
              ),
            ],
            const Divider(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Tech: ${request.requestedByName ?? "Assigned Tech"}',
                  style: AppTypography.bodySmall(color: subtextColor),
                ),
                if (!isTerminal &&
                    (request.isPending || request.isPartiallyFulfilled))
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        key: Key('btn_reject_part_${request.id}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.accentRed,
                        ),
                        onPressed: onReject,
                        child: const Text('REJECT'),
                      ),
                      OutlinedButton(
                        key: Key('btn_custom_qty_part_${request.id}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: onCustomQty,
                        child: const Text('CUSTOM QTY'),
                      ),
                      ElevatedButton(
                        key: Key('btn_issue_part_${request.id}'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: (availableStock != null &&
                                availableStock! < request.remainingQuantity)
                            ? null
                            : onIssueFullRemaining,
                        child: Text('ISSUE ${request.remainingQuantity}'),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Section showing workshop-wide part usage and floor return ledger entries.
class AdminPartConsumptionsSection extends StatelessWidget {
  const AdminPartConsumptionsSection({
    super.key,
    required this.consumptions,
  });

  final List<ServiceTaskPartConsumptionModel> consumptions;

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      key: const Key('section_part_consumptions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'RECORDED PART USAGE & RETURNS (${consumptions.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (consumptions.isNotEmpty)
              StatusBadge.info('${consumptions.length} ENTRIES'),
          ],
        ),
        const SizedBox(height: 10),
        if (consumptions.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No part usage or return entries recorded yet.',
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
          ...consumptions.map((entry) {
            final unit = entry.partUnit ?? 'pcs';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('consumption_card_${entry.id}'),
                accentBorderLeft: entry.quantityReturned > 0
                    ? AppColors.warning
                    : AppColors.success,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              entry.partName ?? entry.partSku ?? 'Part',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (entry.partSku != null &&
                                entry.partSku!.isNotEmpty)
                              StatusBadge.info(entry.partSku!),
                          ],
                        ),
                        Text(
                          _formatTimestamp(entry.createdAt),
                          style: AppTypography.telemetrySmall(
                            color: subtextColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.orderNumber != null &&
                            entry.orderNumber!.isNotEmpty)
                          Text(
                            entry.orderNumber!,
                            style: AppTypography.telemetrySmall(
                              color: AppColors.accentRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (entry.vehiclePlate != null &&
                            entry.vehiclePlate!.isNotEmpty)
                          _PartPlatePill(plate: entry.vehiclePlate!),
                        if (entry.taskTitle != null &&
                            entry.taskTitle!.isNotEmpty)
                          Text(
                            'Task: ${entry.taskTitle!}',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Issued: ${entry.quantityIssued} $unit',
                          style: AppTypography.bodySmall(color: subtextColor),
                        ),
                        Text(
                          'Consumed: ${entry.quantityConsumed} $unit',
                          style: AppTypography.bodySmall(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Returned: ${entry.quantityReturned} $unit',
                          style: AppTypography.bodySmall(
                            color: entry.quantityReturned > 0
                                ? AppColors.warning
                                : subtextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Recorded by: ${entry.recordedByName ?? "Mechanic"}',
                      style: AppTypography.bodySmall(color: subtextColor),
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

/// Dialog validating partial/custom part fulfillment quantity against stock limits.
class CustomFulfillPartDialog extends StatefulWidget {
  const CustomFulfillPartDialog({
    super.key,
    required this.request,
    required this.availableStock,
  });

  final PartRequestModel request;
  final int? availableStock;

  @override
  State<CustomFulfillPartDialog> createState() =>
      _CustomFulfillPartDialogState();
}

class _CustomFulfillPartDialogState extends State<CustomFulfillPartDialog> {
  late final TextEditingController _qtyController;

  int get _maxAllowed => widget.availableStock != null
      ? math.min(widget.request.remainingQuantity, widget.availableStock!)
      : widget.request.remainingQuantity;

  @override
  void initState() {
    super.initState();
    final initialQty =
        _maxAllowed > 0 ? _maxAllowed : widget.request.remainingQuantity;
    _qtyController = TextEditingController(text: initialQty.toString());
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  String? _validateQty(String raw) {
    final qty = int.tryParse(raw.trim());
    if (qty == null || qty < 1) {
      return 'Enter a quantity between 1 and ${widget.request.remainingQuantity}.';
    }
    if (qty > widget.request.remainingQuantity) {
      return 'Cannot exceed remaining requested quantity (${widget.request.remainingQuantity}).';
    }
    if (widget.availableStock != null && qty > widget.availableStock!) {
      return 'Cannot exceed available warehouse stock (${widget.availableStock}).';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errorText = _validateQty(_qtyController.text);
    final request = widget.request;
    final availableStock = widget.availableStock;

    return AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      title: Text(
        'FULFILL PART REQUEST',
        style:
            AppTypography.headlineSmall().copyWith(fontWeight: FontWeight.w700),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Part: ${request.partName ?? request.partSku ?? "Selected Item"}',
              style:
                  AppTypography.labelLarge().copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Requested by: ${request.requestedByName ?? "Mechanic"}',
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              availableStock != null
                  ? 'Allowed range: 1 to ${math.max(0, _maxAllowed)} (Remaining: ${request.remainingQuantity}, Available Stock: $availableStock)'
                  : 'Allowed range: 1 to ${request.remainingQuantity} ${request.partUnit ?? "pcs"}',
              style: AppTypography.bodySmall(
                color: (availableStock != null && availableStock <= 0)
                    ? AppColors.danger
                    : AppColors.info,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('input_custom_fulfill_qty'),
              controller: _qtyController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Quantity to Issue (${request.partUnit ?? "pcs"})',
                border: const OutlineInputBorder(),
                errorText: errorText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_custom_fulfill'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
          ),
          onPressed: errorText != null
              ? null
              : () {
                  final qty = int.tryParse(_qtyController.text.trim());
                  if (qty != null && _validateQty(_qtyController.text) == null) {
                    Navigator.pop(context, qty);
                  }
                },
          child: const Text('CONFIRM ISSUE'),
        ),
      ],
    );
  }
}

class _PartPlatePill extends StatelessWidget {
  const _PartPlatePill({required this.plate});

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
