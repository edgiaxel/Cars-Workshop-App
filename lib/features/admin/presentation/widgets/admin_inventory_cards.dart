import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inventory/data/models/part_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Four-metric KPI telemetry strip for warehouse parts inventory.
class AdminInventoryMetricsBar extends StatelessWidget {
  const AdminInventoryMetricsBar({
    super.key,
    required this.totalParts,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.totalValuationCents,
    required this.isNarrow,
  });

  final int totalParts;
  final int lowStockCount;
  final int outOfStockCount;
  final int totalValuationCents;
  final bool isNarrow;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _InventoryMetricTile(
        label: 'TOTAL PARTS',
        value: '$totalParts',
        icon: Icons.category_outlined,
        color: AppColors.info,
      ),
      _InventoryMetricTile(
        label: 'LOW STOCK',
        value: '$lowStockCount',
        icon: Icons.warning_amber_outlined,
        color: AppColors.warning,
      ),
      _InventoryMetricTile(
        label: 'OUT OF STOCK',
        value: '$outOfStockCount',
        icon: Icons.error_outline,
        color: AppColors.accentRed,
      ),
      _InventoryMetricTile(
        label: 'TOTAL VALUATION',
        value: CurrencyFormatter.formatIdr(totalValuationCents),
        icon: Icons.account_balance_wallet_outlined,
        color: AppColors.success,
      ),
    ];

    if (isNarrow) {
      return Column(
        children: cards
            .map(
              (c) => Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: c,
              ),
            )
            .toList(),
      );
    }

    return Row(
      children: cards
          .map(
            (c) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: c,
              ),
            ),
          )
          .toList(),
    );
  }
}

class _InventoryMetricTile extends StatelessWidget {
  const _InventoryMetricTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PitCard(
      accentBorderLeft: color,
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: AppTypography.headlineMedium()
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Search field, category dropdown, and New Part button for inventory filtering.
class AdminInventoryFilterBar extends StatelessWidget {
  const AdminInventoryFilterBar({
    super.key,
    required this.searchController,
    required this.selectedCategory,
    required this.isNarrow,
    required this.onSearchChanged,
    required this.onCategoryChanged,
    required this.onNewPart,
  });

  final TextEditingController searchController;
  final String selectedCategory;
  final bool isNarrow;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onCategoryChanged;
  final VoidCallback onNewPart;

  static const List<String> _categories = [
    'all',
    'lubricants',
    'filters',
    'brakes',
    'fluids',
    'ignition',
  ];

  @override
  Widget build(BuildContext context) {
    final searchField = TextField(
      controller: searchController,
      decoration: InputDecoration(
        hintText: 'Search SKU or part name...',
        prefixIcon: const Icon(Icons.search, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
      onChanged: onSearchChanged,
    );

    final categoryDropdown = DropdownButton<String>(
      value: selectedCategory,
      items: _categories
          .map(
            (c) => DropdownMenuItem(
              value: c,
              child: Text(c.toUpperCase(), style: AppTypography.labelLarge()),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) onCategoryChanged(val);
      },
    );

    final newPartBtn = ElevatedButton.icon(
      key: const Key('btn_new_part'),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.accentRed,
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      icon: const Icon(Icons.add, size: 18),
      label: Text(isNarrow ? 'NEW' : 'NEW PART'),
      onPressed: onNewPart,
    );

    if (isNarrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          searchField,
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [categoryDropdown, newPartBtn],
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(child: searchField),
        const SizedBox(width: 10),
        categoryDropdown,
        const SizedBox(width: 10),
        newPartBtn,
      ],
    );
  }
}

/// Wide-screen data table listing parts, stock quantities, and ledger actions.
class AdminInventoryDesktopTable extends StatelessWidget {
  const AdminInventoryDesktopTable({
    super.key,
    required this.parts,
    required this.onReceiveStock,
    required this.onAdjustStock,
    required this.onViewHistory,
    required this.onEditPart,
  });

  final List<PartModel> parts;
  final ValueChanged<PartModel> onReceiveStock;
  final ValueChanged<PartModel> onAdjustStock;
  final ValueChanged<PartModel> onViewHistory;
  final ValueChanged<PartModel> onEditPart;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return PitCard(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          columnSpacing: 14,
          horizontalMargin: 12,
          columns: const [
            DataColumn(label: Text('SKU / PART')),
            DataColumn(label: Text('CATEGORY')),
            DataColumn(label: Text('ON HAND')),
            DataColumn(label: Text('RESERVED')),
            DataColumn(label: Text('AVAILABLE')),
            DataColumn(label: Text('UNIT COST')),
            DataColumn(label: Text('RETAIL PRICE')),
            DataColumn(label: Text('STATUS')),
            DataColumn(label: Text('ACTIONS')),
          ],
          rows: parts.map((p) {
            return DataRow(
              cells: [
                DataCell(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        p.sku,
                        style: AppTypography.labelLarge(
                          color: AppColors.accentRed,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        p.name,
                        style: AppTypography.bodySmall(color: subtextColor),
                      ),
                    ],
                  ),
                ),
                DataCell(
                  Text(p.category.toUpperCase(), style: AppTypography.bodySmall()),
                ),
                DataCell(
                  Text(
                    '${p.quantityOnHand} ${p.unitOfMeasurement}',
                    style: AppTypography.bodyMedium()
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  Text(
                    '${p.quantityReserved} ${p.unitOfMeasurement}',
                    style: AppTypography.bodyMedium(color: AppColors.warning),
                  ),
                ),
                DataCell(
                  Text(
                    '${p.quantityAvailable} ${p.unitOfMeasurement}',
                    style: AppTypography.bodyMedium(
                      color: p.quantityAvailable <= 0
                          ? AppColors.accentRed
                          : AppColors.success,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                DataCell(
                  Text(
                    CurrencyFormatter.formatIdr(p.purchaseCostCents),
                    style: AppTypography.bodySmall(),
                  ),
                ),
                DataCell(
                  Text(
                    CurrencyFormatter.formatIdr(p.sellingPriceCents),
                    style: AppTypography.bodySmall()
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
                DataCell(
                  p.isOutOfStock
                      ? const StatusBadge(
                          label: 'OUT OF STOCK',
                          color: AppColors.accentRed,
                        )
                      : p.isLowStock
                          ? const StatusBadge(
                              label: 'LOW STOCK',
                              color: AppColors.warning,
                            )
                          : const StatusBadge(
                              label: 'HEALTHY',
                              color: AppColors.success,
                            ),
                ),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.add_shopping_cart,
                          size: 18,
                          color: AppColors.success,
                        ),
                        tooltip: 'Receive Stock',
                        onPressed: () => onReceiveStock(p),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.tune,
                          size: 18,
                          color: AppColors.warning,
                        ),
                        tooltip: 'Adjust Stock',
                        onPressed: () => onAdjustStock(p),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.history,
                          size: 18,
                          color: AppColors.info,
                        ),
                        tooltip: 'Ledger History',
                        onPressed: () => onViewHistory(p),
                      ),
                      IconButton(
                        key: Key('btn_edit_part_${p.id}'),
                        icon: const Icon(Icons.edit, size: 18),
                        tooltip: 'Edit Part',
                        onPressed: () => onEditPart(p),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

/// Mobile card list for parts inventory when viewport width is narrow.
class AdminInventoryMobileList extends StatelessWidget {
  const AdminInventoryMobileList({
    super.key,
    required this.parts,
    required this.onReceiveStock,
    required this.onAdjustStock,
    required this.onViewHistory,
    required this.onEditPart,
  });

  final List<PartModel> parts;
  final ValueChanged<PartModel> onReceiveStock;
  final ValueChanged<PartModel> onAdjustStock;
  final ValueChanged<PartModel> onViewHistory;
  final ValueChanged<PartModel> onEditPart;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      children: parts.map((p) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: PitCard(
            accentBorderLeft: p.isOutOfStock
                ? AppColors.accentRed
                : p.isLowStock
                    ? AppColors.warning
                    : AppColors.success,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        p.sku,
                        style: AppTypography.labelLarge(
                          color: AppColors.accentRed,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (p.isOutOfStock)
                        const StatusBadge(
                          label: 'OUT OF STOCK',
                          color: AppColors.accentRed,
                        )
                      else if (p.isLowStock)
                        const StatusBadge(
                          label: 'LOW STOCK',
                          color: AppColors.warning,
                        )
                      else
                        const StatusBadge(
                          label: 'HEALTHY',
                          color: AppColors.success,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  p.name,
                  style: AppTypography.bodyMedium()
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        'On Hand: ${p.quantityOnHand}',
                        style: AppTypography.bodySmall(),
                      ),
                      Text(
                        'Reserved: ${p.quantityReserved}',
                        style: AppTypography.bodySmall(color: AppColors.warning),
                      ),
                      Text(
                        'Available: ${p.quantityAvailable}',
                        style: AppTypography.bodySmall(
                          color: p.quantityAvailable <= 0
                              ? AppColors.accentRed
                              : AppColors.success,
                        ).copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      Text(
                        'Avg Cost: ${CurrencyFormatter.formatIdr(p.purchaseCostCents)}',
                        style: AppTypography.bodySmall(color: mutedColor),
                      ),
                      Text(
                        'Retail: ${CurrencyFormatter.formatIdr(p.sellingPriceCents)}',
                        style: AppTypography.bodySmall()
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 16),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(
                        Icons.add_shopping_cart,
                        size: 16,
                        color: AppColors.success,
                      ),
                      label: const Text(
                        'RECEIVE',
                        style: TextStyle(color: AppColors.success),
                      ),
                      onPressed: () => onReceiveStock(p),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(
                        Icons.tune,
                        size: 16,
                        color: AppColors.warning,
                      ),
                      label: const Text(
                        'ADJUST',
                        style: TextStyle(color: AppColors.warning),
                      ),
                      onPressed: () => onAdjustStock(p),
                    ),
                    TextButton.icon(
                      key: Key('btn_edit_part_${p.id}'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('EDIT'),
                      onPressed: () => onEditPart(p),
                    ),
                    IconButton(
                      icon: const Icon(Icons.history, size: 18),
                      tooltip: 'History',
                      onPressed: () => onViewHistory(p),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
