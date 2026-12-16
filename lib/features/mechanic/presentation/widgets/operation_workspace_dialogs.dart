import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';

/// Prompts the mechanic for a pause reason, returning the trimmed reason or null if cancelled.
Future<String?> showPauseOperationDialog(BuildContext context) async {
  String pauseReason = '';
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      title: const Text('PAUSE OPERATION'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Enter explicit reason for pausing active execution:'),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('input_pause_reason'),
            initialValue: pauseReason,
            onChanged: (v) => pauseReason = v,
            decoration: const InputDecoration(
              labelText: 'Pause Reason',
              hintText: 'Waiting for parts inspection',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_pause_dialog'),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('CONFIRM PAUSE'),
        ),
      ],
    ),
  );

  if (confirmed != true) return null;
  return pauseReason.trim().isEmpty ? 'Paused by technician' : pauseReason.trim();
}

/// Prompts the mechanic for assistance details, returning the reason or null if cancelled.
Future<String?> showRequestAssistanceDialog(BuildContext context) async {
  String assistReason = '';
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      title: const Text('REQUEST ASSISTANCE'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Notify lead technician or dispatch for physical assistance:'),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('input_assistance_reason'),
            initialValue: assistReason,
            onChanged: (v) => assistReason = v,
            decoration: const InputDecoration(
              labelText: 'Assistance Details',
              hintText: 'Need two-person procedure assistance',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_submit_assistance_dialog'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('DISPATCH REQUEST'),
        ),
      ],
    ),
  );

  if (confirmed != true) return null;
  return assistReason.trim().isEmpty
      ? 'Two-person procedure assistance requested'
      : assistReason.trim();
}

/// Payload returned by [showAdditionalFindingDialog].
class AdditionalFindingInput {
  const AdditionalFindingInput({
    required this.title,
    required this.description,
    required this.severity,
  });

  final String title;
  final String description;
  final String severity;
}

/// Prompts the mechanic to report an unexpected defect discovered mid-repair.
Future<AdditionalFindingInput?> showAdditionalFindingDialog(BuildContext context) async {
  String findingTitle = '';
  String findingDesc = '';
  String selectedSeverity = 'medium';
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialogState) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: const Text('REPORT ADDITIONAL FINDING'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('input_finding_title'),
                initialValue: findingTitle,
                onChanged: (v) => findingTitle = v,
                decoration: const InputDecoration(
                  labelText: 'Finding Title (e.g. Micro-cracks on rotor surface)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selectedSeverity,
                decoration: const InputDecoration(
                  labelText: 'Severity Level',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: 'low', child: Text('LOW')),
                  DropdownMenuItem(value: 'medium', child: Text('MEDIUM')),
                  DropdownMenuItem(value: 'urgent', child: Text('URGENT')),
                ],
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedSeverity = val);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('input_finding_description'),
                initialValue: findingDesc,
                onChanged: (v) => findingDesc = v,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Observations & Safety Impact',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_submit_finding_dialog'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('SUBMIT FINDING'),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true || findingTitle.trim().isEmpty) return null;
  return AdditionalFindingInput(
    title: findingTitle.trim(),
    description: findingDesc.trim(),
    severity: selectedSeverity,
  );
}

/// Payload returned by [showRequestPartDialog].
class PartRequestInput {
  const PartRequestInput({required this.partId, required this.quantity, this.notes});

  final String partId;
  final int quantity;
  final String? notes;
}

/// Prompts the mechanic to pick a warehouse part and requested quantity.
Future<PartRequestInput?> showRequestPartDialog(
  BuildContext context,
  List<Map<String, dynamic>> catalog,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  String selectedPartId = catalog.first['id'] as String;
  String qtyText = '1';
  String notesText = '';
  PartRequestInput? result;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialogState) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: Text(
          'REQUEST FLOOR PART',
          style: AppTypography.headlineSmall(
            color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Part from Warehouse Catalog:',
                style: AppTypography.bodySmall(
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: selectedPartId,
                dropdownColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                isExpanded: true,
                items: catalog.map((p) {
                  final sku = p['sku'] ?? '';
                  final name = p['name'] ?? '';
                  final unit = p['unit_of_measurement'] ?? 'pcs';
                  final avail = _readAvailableStock(p['inventory_balances']);
                  return DropdownMenuItem<String>(
                    value: p['id'] as String,
                    child: Text(
                      '[$sku] $name (Avail: $avail $unit)',
                      style: const TextStyle(fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setDialogState(() => selectedPartId = val);
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const Key('input_request_part_qty'),
                initialValue: qtyText,
                onChanged: (v) => qtyText = v,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quantity Required',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('input_request_part_notes'),
                initialValue: notesText,
                onChanged: (v) => notesText = v,
                decoration: const InputDecoration(
                  labelText: 'Reason / Specifics (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_submit_part_request'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              final qty = int.tryParse(qtyText.trim()) ?? 0;
              if (qty <= 0) {
                showPitErrorDialog(
                  ctx,
                  title: 'INVALID QUANTITY',
                  message: 'Quantity must be at least 1 unit.',
                );
                return;
              }
              result = PartRequestInput(
                partId: selectedPartId,
                quantity: qty,
                notes: notesText.trim().isEmpty ? null : notesText.trim(),
              );
              Navigator.pop(ctx);
            },
            child: const Text('SUBMIT REQUEST'),
          ),
        ],
      ),
    ),
  );

  return result;
}

int _readAvailableStock(dynamic balances) {
  if (balances is List && balances.isNotEmpty) {
    return (balances.first['quantity_available'] as num?)?.toInt() ?? 0;
  }
  if (balances is Map) {
    return (balances['quantity_available'] as num?)?.toInt() ?? 0;
  }
  return 0;
}

/// Payload returned by [showRecordConsumptionDialog].
class PartConsumptionInput {
  const PartConsumptionInput({
    required this.partId,
    required this.consumedQty,
    required this.returnedQty,
  });

  final String partId;
  final int consumedQty;
  final int returnedQty;
}

/// Prompts the mechanic to record consumed vs returned quantities for issued parts.
Future<PartConsumptionInput?> showRecordConsumptionDialog(
  BuildContext context,
  List<Map<String, dynamic>> eligibleParts,
) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  String? selectedPartId =
      eligibleParts.isNotEmpty ? eligibleParts.first['id'] as String : null;
  String consumedText = eligibleParts.isNotEmpty ? '1' : '0';
  String returnedText = '0';
  String? validationError;
  PartConsumptionInput? result;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (_, setDialogState) {
        final selectedPart = eligibleParts.isEmpty
            ? null
            : eligibleParts.firstWhere(
                (p) => p['id'] == selectedPartId,
                orElse: () => eligibleParts.first,
              );
        final remaining = (selectedPart?['remaining'] as int?) ?? 0;
        final unit = (selectedPart?['unit'] as String?) ?? 'pcs';

        return AlertDialog(
          backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          title: Text(
            'RECORD CONSUMPTION & RETURN',
            style: AppTypography.headlineSmall(
              color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: eligibleParts.isEmpty
                ? Container(
                    key: const Key('notice_no_unrecorded_parts'),
                    padding: AppSpacing.p12,
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline, color: AppColors.warning, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No unrecorded issued parts available for this task. Request and wait for Admin issuance first.',
                            style: AppTypography.bodyMedium(
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.graphitePrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Part:',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String>(
                        key: const Key('dropdown_consume_part'),
                        initialValue: selectedPartId,
                        dropdownColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                        isExpanded: true,
                        items: eligibleParts.map((p) {
                          final sku = p['sku'] ?? '';
                          final name = p['name'] ?? '';
                          final pUnit = p['unit'] ?? 'pcs';
                          final pRemaining = p['remaining'] as int;
                          return DropdownMenuItem<String>(
                            value: p['id'] as String,
                            child: Text(
                              '[$sku] $name ($pRemaining $pUnit)',
                              style: const TextStyle(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              selectedPartId = val;
                              validationError = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.info.withValues(alpha: 0.12),
                          borderRadius: AppSpacing.roundedSmall,
                          border: Border.all(color: AppColors.info.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Remaining issued: $remaining',
                              key: const Key('text_remaining_issued'),
                              style: AppTypography.telemetrySmall(
                                color: isDark ? AppColors.infoDark : AppColors.info,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              unit,
                              style: AppTypography.bodySmall(
                                color: isDark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        key: const Key('input_consumed_qty'),
                        initialValue: consumedText,
                        onChanged: (v) {
                          consumedText = v;
                          if (validationError != null) {
                            setDialogState(() => validationError = null);
                          }
                        },
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Units Consumed / Installed',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('input_returned_qty'),
                        initialValue: returnedText,
                        onChanged: (v) {
                          returnedText = v;
                          if (validationError != null) {
                            setDialogState(() => validationError = null);
                          }
                        },
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Units Unused / Returned to Stock',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (validationError != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          key: const Key('text_consumption_validation_error'),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.12),
                            borderRadius: AppSpacing.roundedSmall,
                            border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            validationError!,
                            style: AppTypography.bodySmall(
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_submit_part_consumption'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
              ),
              onPressed: eligibleParts.isEmpty || selectedPartId == null
                  ? null
                  : () {
                      final consumed = int.tryParse(consumedText.trim()) ?? -1;
                      final returned = int.tryParse(returnedText.trim()) ?? -1;
                      if (consumed < 0 || returned < 0 || (consumed + returned) <= 0) {
                        setDialogState(() {
                          validationError =
                              'Consumed and returned must be non-negative with at least 1 unit recorded.';
                        });
                        return;
                      }
                      if ((consumed + returned) > remaining) {
                        setDialogState(() {
                          validationError =
                              'Total recorded (${consumed + returned}) exceeds remaining issued ($remaining).';
                        });
                        return;
                      }
                      result = PartConsumptionInput(
                        partId: selectedPartId!,
                        consumedQty: consumed,
                        returnedQty: returned,
                      );
                      Navigator.pop(ctx);
                    },
              child: const Text('CONFIRM USAGE'),
            ),
          ],
        );
      },
    ),
  );

  return result;
}
