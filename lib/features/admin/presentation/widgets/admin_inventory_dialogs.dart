import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inventory/data/models/inventory_transaction_model.dart';
import 'package:pitmate/features/inventory/data/models/part_model.dart';
import 'package:pitmate/features/inventory/data/repositories/inventory_repository.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';

/// Shows dialog for creating a new catalog part or updating an existing part.
Future<void> showCreateOrEditPartDialog({
  required BuildContext context,
  required InventoryRepository repository,
  required VoidCallback onSaved,
  PartModel? existing,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final skuController = TextEditingController(text: existing?.sku ?? '');
  final nameController = TextEditingController(text: existing?.name ?? '');
  final catController = TextEditingController(
    text: existing?.category ?? 'lubricants',
  );
  final uomController = TextEditingController(
    text: existing?.unitOfMeasurement ?? 'pcs',
  );
  final costController = TextEditingController(
    text: existing != null ? (existing.purchaseCostCents ~/ 100).toString() : '0',
  );
  final priceController = TextEditingController(
    text: existing != null ? (existing.sellingPriceCents ~/ 100).toString() : '0',
  );
  final minStockController = TextEditingController(
    text: existing != null ? existing.minimumStock.toString() : '5',
  );

  String? validationError;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: Text(
          existing == null ? 'NEW CATALOG PART' : 'EDIT PART: ${existing.sku}',
          style: AppTypography.headlineSmall(
            color:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (validationError != null)
                  PitValidationBanner(
                    message: validationError!,
                    onDismiss: () =>
                        setDialogState(() => validationError = null),
                  ),
                TextField(
                  key: const Key('part_sku_field'),
                  controller: skuController,
                  enabled: existing == null,
                  decoration: const InputDecoration(
                    labelText: 'SKU / Part Code *',
                    hintText: 'e.g. OIL-5W30-SYN',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('part_name_field'),
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Part Name *',
                    hintText: 'e.g. Synthetic Engine Oil 5W-30',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('part_category_field'),
                        controller: catController,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          hintText: 'lubricants, brakes, filters',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('part_uom_field'),
                        controller: uomController,
                        decoration: const InputDecoration(
                          labelText: 'Unit of Measure',
                          hintText: 'pcs, liter, set',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('part_cost_field'),
                        controller: costController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Purchase Cost (Rp)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        key: const Key('part_price_field'),
                        controller: priceController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Selling Price (Rp) *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('part_min_stock_field'),
                  controller: minStockController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Minimum Safety Stock',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_save_part'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentRed),
            onPressed: () async {
              if (skuController.text.trim().isEmpty ||
                  nameController.text.trim().isEmpty ||
                  priceController.text.trim().isEmpty) {
                setDialogState(() {
                  validationError = 'SKU, Name, and Selling Price are required.';
                });
                return;
              }

              final costRp = int.tryParse(costController.text.trim()) ?? 0;
              final priceRp = int.tryParse(priceController.text.trim()) ?? -1;
              final minStock =
                  int.tryParse(minStockController.text.trim()) ?? 0;

              if (costRp < 0 || priceRp < 0 || minStock < 0) {
                setDialogState(() {
                  validationError =
                      'Cost, selling price, and minimum stock must be non-negative.';
                });
                return;
              }

              final costCents = costRp * 100;
              final priceCents = priceRp * 100;

              try {
                if (existing == null) {
                  await repository.createPart(
                    sku: skuController.text.trim(),
                    name: nameController.text.trim(),
                    category: catController.text.trim(),
                    unitOfMeasurement: uomController.text.trim(),
                    purchaseCostCents: costCents,
                    sellingPriceCents: priceCents,
                    minimumStock: minStock,
                  );
                } else {
                  await repository.updatePart(
                    id: existing.id,
                    sku: skuController.text.trim(),
                    name: nameController.text.trim(),
                    category: catController.text.trim(),
                    unitOfMeasurement: uomController.text.trim(),
                    purchaseCostCents: costCents,
                    sellingPriceCents: priceCents,
                    minimumStock: minStock,
                  );
                }
                if (ctx.mounted) Navigator.pop(ctx);
                onSaved();
              } catch (e) {
                setDialogState(() {
                  validationError = e.toString().replaceAll('Exception: ', '');
                });
              }
            },
            child: Text(existing == null ? 'SAVE PART' : 'UPDATE PART'),
          ),
        ],
      ),
    ),
  );
}

/// Shows dialog for receiving supplier shipment and recalculating weighted-average cost.
Future<void> showReceiveStockDialog({
  required BuildContext context,
  required PartModel part,
  required InventoryRepository repository,
  required VoidCallback onReceived,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final qtyController = TextEditingController(text: '10');
  final costController = TextEditingController(
    text: (part.purchaseCostCents ~/ 100).toString(),
  );
  final refController = TextEditingController(
    text: 'PO-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
  );
  final notesController = TextEditingController(text: 'Supplier intake');

  int previewNewAvgCents = part.purchaseCostCents;
  String? validationError;

  void updatePreview(void Function(void Function()) setDialogState) {
    final qty = int.tryParse(qtyController.text.trim()) ?? 0;
    final unitCost = (int.tryParse(costController.text.trim()) ?? 0) * 100;
    if (qty > 0) {
      final totalUnits = part.quantityOnHand + qty;
      final totalVal =
          (part.quantityOnHand * part.purchaseCostCents) + (qty * unitCost);
      setDialogState(() {
        previewNewAvgCents = (totalVal / totalUnits).round();
      });
    }
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: Text(
          'RECEIVE STOCK: ${part.sku}',
          style: AppTypography.headlineSmall(
            color:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (validationError != null)
                  PitValidationBanner(
                    message: validationError!,
                    onDismiss: () =>
                        setDialogState(() => validationError = null),
                  ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        part.name,
                        style: AppTypography.labelLarge()
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Current On-Hand: ${part.quantityOnHand} ${part.unitOfMeasurement}  |  Current Cost: ${CurrencyFormatter.formatIdr(part.purchaseCostCents)}',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: qtyController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Quantity (${part.unitOfMeasurement}) *',
                          border: const OutlineInputBorder(),
                        ),
                        onChanged: (_) => updatePreview(setDialogState),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: costController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Unit Cost (Rp) *',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) => updatePreview(setDialogState),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: AppColors.info.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Projected New Avg Cost:',
                        style: AppTypography.bodySmall()
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        CurrencyFormatter.formatIdr(previewNewAvgCents),
                        style: AppTypography.labelLarge(color: AppColors.info)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: refController,
                  decoration: const InputDecoration(
                    labelText: 'Supplier PO Reference',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notesController,
                  decoration: const InputDecoration(
                    labelText: 'Intake Notes',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: () async {
              final qty = int.tryParse(qtyController.text.trim()) ?? 0;
              final unitCost =
                  (int.tryParse(costController.text.trim()) ?? 0) * 100;

              if (qty <= 0) {
                setDialogState(
                  () => validationError = 'Quantity must be greater than zero.',
                );
                return;
              }

              try {
                await repository.receiveStock(
                  partId: part.id,
                  quantity: qty,
                  unitCostCents: unitCost,
                  supplierRef: refController.text.trim(),
                  notes: notesController.text.trim(),
                );
                if (ctx.mounted) Navigator.pop(ctx);
                onReceived();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Received $qty units of ${part.sku}. Weighted-average cost updated.',
                      ),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                setDialogState(() {
                  validationError = e.toString().replaceAll('Exception: ', '');
                });
              }
            },
            child: const Text('RECEIVE STOCK'),
          ),
        ],
      ),
    ),
  );
}

/// Shows dialog for audited manual stock adjustments while guarding reserved quantities.
Future<void> showAdjustStockDialog({
  required BuildContext context,
  required PartModel part,
  required InventoryRepository repository,
  required VoidCallback onAdjusted,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final qtyController = TextEditingController();
  final reasonController = TextEditingController();
  String? validationError;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        title: Text(
          'ADJUST STOCK: ${part.sku}',
          style: AppTypography.headlineSmall(
            color:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (validationError != null)
                  PitValidationBanner(
                    message: validationError!,
                    onDismiss: () =>
                        setDialogState(() => validationError = null),
                  ),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        part.name,
                        style: AppTypography.labelLarge()
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'On-Hand: ${part.quantityOnHand} | Reserved: ${part.quantityReserved} | Available: ${part.quantityAvailable}',
                        style: AppTypography.bodySmall(
                          color: part.quantityAvailable <= 0
                              ? AppColors.accentRed
                              : (isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight),
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: qtyController,
                  keyboardType:
                      const TextInputType.numberWithOptions(signed: true),
                  decoration: InputDecoration(
                    labelText: 'Quantity Change (+ or -) *',
                    hintText: 'e.g. -2 for damage or 5 for found stock',
                    border: const OutlineInputBorder(),
                    suffixText: part.unitOfMeasurement,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Mandatory Audit Reason *',
                    hintText:
                        'e.g. Handling damage in Bay 02 or quarterly count correction',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.accentRed),
            onPressed: () async {
              final change = int.tryParse(qtyController.text.trim()) ?? 0;
              final reason = reasonController.text.trim();

              if (change == 0) {
                setDialogState(
                  () => validationError = 'Quantity change cannot be zero.',
                );
                return;
              }
              if (reason.isEmpty) {
                setDialogState(
                  () => validationError =
                      'Audit reason is mandatory for all manual adjustments.',
                );
                return;
              }

              if (part.quantityOnHand + change < part.quantityReserved) {
                setDialogState(() {
                  validationError =
                      'Adjustment of $change would result in negative available stock (${part.quantityReserved} reserved).';
                });
                return;
              }

              try {
                await repository.adjustStock(
                  partId: part.id,
                  quantityChange: change,
                  reason: reason,
                );
                if (ctx.mounted) Navigator.pop(ctx);
                onAdjusted();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Stock adjusted for ${part.sku}. Ledger recorded.',
                      ),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                if (ctx.mounted) Navigator.pop(ctx);
                if (!context.mounted) return;
                showPitErrorDialog(
                  context,
                  title: 'STOCK ADJUSTMENT REJECTED',
                  message: e.toString().replaceAll('Exception: ', ''),
                  hint:
                      'Ensure that adjusted on-hand inventory never falls below reserved job quantities.',
                );
              }
            },
            child: const Text('CONFIRM ADJUSTMENT'),
          ),
        ],
      ),
    ),
  );
}

/// Shows ledger movement history dialog for a given inventory part.
Future<void> showPartHistoryDialog({
  required BuildContext context,
  required PartModel part,
  required InventoryRepository repository,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      title: Text(
        'LEDGER HISTORY: ${part.sku}',
        style:
            AppTypography.headlineSmall().copyWith(fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 600,
        height: 400,
        child: FutureBuilder<List<InventoryTransactionModel>>(
          future: repository.fetchTransactionHistory(part.id),
          builder: (ctx, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final txs = snapshot.data ?? [];
            if (txs.isEmpty) {
              return Center(
                child: Text(
                  'No ledger history recorded for this part yet.',
                  style: AppTypography.bodyMedium(),
                ),
              );
            }
            return ListView.separated(
              itemCount: txs.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final tx = txs[idx];
                final isPositive = tx.quantityChange > 0;
                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: isPositive
                        ? AppColors.success.withValues(alpha: 0.15)
                        : AppColors.accentRed.withValues(alpha: 0.15),
                    child: Icon(
                      isPositive ? Icons.add : Icons.remove,
                      color:
                          isPositive ? AppColors.success : AppColors.accentRed,
                      size: 18,
                    ),
                  ),
                  title: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tx.typeLabel,
                        style: AppTypography.labelLarge()
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${isPositive ? '+' : ''}${tx.quantityChange} ${part.unitOfMeasurement}',
                        style: AppTypography.labelLarge(
                          color: isPositive
                              ? AppColors.success
                              : AppColors.accentRed,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (tx.reason != null)
                        Text(
                          'Reason: ${tx.reason!}',
                          style: AppTypography.bodySmall(),
                        ),
                      Text(
                        'Balance after: ${tx.balanceAfterOnHand} | Unit Cost: ${CurrencyFormatter.formatIdr(tx.unitCostCents)} | ${tx.createdAt.toLocal().toString().substring(0, 16)}',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('CLOSE'),
        ),
      ],
    ),
  );
}
