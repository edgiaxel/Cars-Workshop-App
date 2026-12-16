import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../data/models/invoice_export_payload.dart';
import '../../data/models/invoice_model.dart';

/// Top header banner for [AdminInvoicesScreen] with tax rate indicator and action triggers.
///
/// Add new screen-level actions in the button [Wrap] below.
class AdminInvoicesHeaderCard extends StatelessWidget {
  const AdminInvoicesHeaderCard({
    super.key,
    required this.taxPercent,
    required this.onOpenSettings,
    required this.onOpenGenerate,
  });

  final double taxPercent;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenGenerate;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taxLabel = formatTaxPercent(taxPercent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border:
                    Border.all(color: AppColors.accentRed.withValues(alpha: 0.4)),
              ),
              child: Text(
                'FINANCIAL SETTLEMENT',
                style: AppTypography.labelSmall(
                  color: AppColors.accentRed,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              'TAX RATE: $taxLabel% PPN STANDARD',
              style: AppTypography.telemetrySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space8),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INVOICES & SETTLEMENT',
                  style: AppTypography.headlineMedium(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
                const SizedBox(height: AppSpacing.space4),
                Text(
                  'Manage workshop service billing, multi-channel payment settlement, and printable invoice exports.',
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('btn_tax_settings'),
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('TAX & WORKSHOP SETTINGS'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
                FilledButton.icon(
                  key: const Key('btn_open_generate_invoice'),
                  onPressed: onOpenGenerate,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('GENERATE INVOICE'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.accentRed,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Summary KPI strip displaying settled revenue, outstanding balance, tax withheld, and invoice count.
///
/// Add or remove metric tiles in the `cards` list below.
class AdminInvoicesMetricsOverview extends StatelessWidget {
  const AdminInvoicesMetricsOverview({
    super.key,
    required this.settledRevenueCents,
    required this.outstandingCents,
    required this.taxCollectedCents,
    required this.totalInvoices,
    required this.paidInvoicesCount,
    required this.unpaidInvoicesCount,
    required this.taxPercent,
  });

  final int settledRevenueCents;
  final int outstandingCents;
  final int taxCollectedCents;
  final int totalInvoices;
  final int paidInvoicesCount;
  final int unpaidInvoicesCount;
  final double taxPercent;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taxLabel = formatTaxPercent(taxPercent);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;
        final cards = [
          _InvoiceMetricCard(
            title: 'SETTLED REVENUE',
            value: CurrencyFormatter.formatIdr(settledRevenueCents),
            subtitle: 'Realized workshop turnover',
            icon: Icons.payments,
            accentColor: AppColors.success,
            isDark: isDark,
          ),
          _InvoiceMetricCard(
            title: 'OUTSTANDING BALANCE',
            value: CurrencyFormatter.formatIdr(outstandingCents),
            subtitle: '$unpaidInvoicesCount pending settlement',
            icon: Icons.pending_actions,
            accentColor: AppColors.warning,
            isDark: isDark,
          ),
          _InvoiceMetricCard(
            title: '$taxLabel% PPN TAX COLLECTED',
            value: CurrencyFormatter.formatIdr(taxCollectedCents),
            subtitle: 'Compliant tax withholdings',
            icon: Icons.account_balance,
            accentColor: AppColors.info,
            isDark: isDark,
          ),
          _InvoiceMetricCard(
            title: 'TOTAL INVOICES',
            value: '$totalInvoices',
            subtitle: '$paidInvoicesCount settled / $totalInvoices',
            icon: Icons.receipt_long,
            accentColor:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
            isDark: isDark,
          ),
        ];

        if (isMobile) {
          return Column(
            children: cards
                .map((child) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.space8),
                      child: child,
                    ))
                .toList(),
          );
        }

        return Row(
          children: cards
              .map((card) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: card,
                    ),
                  ))
              .toList(),
        );
      },
    );
  }
}

class _InvoiceMetricCard extends StatelessWidget {
  const _InvoiceMetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.isDark,
  });

  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return PitCard(
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: AppTypography.labelSmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, size: 18, color: accentColor),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            value,
            style: AppTypography.telemetryLarge(
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.graphitePrimary,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: AppSpacing.space4),
          Text(
            subtitle,
            style: AppTypography.bodySmall(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}

/// Combined status tab bar and search box for filtering workshop invoices.
class AdminInvoicesFilterCard extends StatelessWidget {
  const AdminInvoicesFilterCard({
    super.key,
    required this.tabController,
    required this.totalCount,
    required this.unpaidCount,
    required this.paidCount,
    required this.onSearchChanged,
  });

  final TabController tabController;
  final int totalCount;
  final int unpaidCount;
  final int paidCount;
  final ValueChanged<String> onSearchChanged;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final tabBar = TabBar(
      controller: tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      indicatorColor: AppColors.accentRed,
      labelColor: AppColors.accentRed,
      unselectedLabelColor:
          isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
      labelStyle: AppTypography.labelMedium(fontWeight: FontWeight.bold),
      tabs: [
        Tab(text: 'ALL INVOICES ($totalCount)'),
        Tab(text: 'ISSUED & UNPAID ($unpaidCount)'),
        Tab(text: 'PAID & SETTLED ($paidCount)'),
      ],
    );

    final searchField = SizedBox(
      height: 44,
      child: TextField(
        key: const Key('input_search_invoices'),
        onChanged: onSearchChanged,
        style: AppTypography.bodySmall(
          color:
              isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
        ),
        decoration: InputDecoration(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          hintText: 'Search invoice, customer, plate...',
          hintStyle: AppTypography.bodySmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
          prefixIcon: const Icon(Icons.search, size: 18),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(6),
            borderSide: BorderSide(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
        ),
      ),
    );

    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                tabBar,
                const SizedBox(height: AppSpacing.space12),
                searchField,
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 2, child: tabBar),
              const SizedBox(width: AppSpacing.space12),
              Expanded(flex: 1, child: searchField),
            ],
          );
        },
      ),
    );
  }
}

/// Dismissible feedback banner for invoice screen errors or confirmation notices.
class AdminInvoicesFeedbackBanner extends StatelessWidget {
  const AdminInvoicesFeedbackBanner({
    super.key,
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? AppColors.danger : AppColors.success;
    final icon = isError ? Icons.error_outline : Icons.check_circle_outline;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.15),
        border: Border.all(color: accent),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Text(
              message,
              style: AppTypography.bodySmall(color: accent),
            ),
          ),
          IconButton(
            icon: Icon(Icons.close, size: 16, color: accent),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// Empty state card shown when no invoices match the active tab or search query.
class AdminInvoicesEmptyCard extends StatelessWidget {
  const AdminInvoicesEmptyCard({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PitCard(
      padding: const EdgeInsets.all(48),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
          const SizedBox(height: AppSpacing.space12),
          Text(
            'NO INVOICES MATCHING CURRENT FILTER',
            style: AppTypography.headlineSmall(
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.graphitePrimary,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.space4),
          Text(
            'Generate a new service order invoice or adjust your search filter criteria.',
            style: AppTypography.bodySmall(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

/// Invoice summary card showing customer/vehicle info, labor/parts/PPN pills, and settlement actions.
///
/// Add new per-invoice action buttons inside the bottom [Wrap].
class AdminInvoiceCard extends StatelessWidget {
  const AdminInvoiceCard({
    super.key,
    required this.invoice,
    required this.onOpenBreakdown,
    required this.onOpenExport,
    required this.onOpenPayment,
  });

  final InvoiceModel invoice;
  final VoidCallback onOpenBreakdown;
  final VoidCallback onOpenExport;
  final VoidCallback onOpenPayment;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final statusBadge = _buildStatusBadge(invoice.status);
    final orderDisplay = invoice.orderNumber ??
        (invoice.serviceOrderId.length > 8
            ? invoice.serviceOrderId.substring(0, 8)
            : invoice.serviceOrderId);
    final taxLabel = '${formatTaxPercent(invoice.taxPercent)}% PPN';

    return PitCard(
      key: Key('invoice_card_${invoice.invoiceNumber}'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.start,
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
                        invoice.invoiceNumber,
                        style: AppTypography.telemetryMedium(
                          fontWeight: FontWeight.bold,
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.graphitePrimary,
                        ),
                      ),
                      statusBadge,
                      if (invoice.channelLabel != null)
                        StatusBadge(
                          label: invoice.channelLabel!.toUpperCase(),
                          type: invoice.customerIsGuest == true
                              ? StatusBadgeType.warning
                              : (invoice.channelLabel == 'Registered (App)'
                                  ? StatusBadgeType.success
                                  : StatusBadgeType.info),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Order: $orderDisplay • '
                    'Date: ${invoice.createdAt.year}-${invoice.createdAt.month.toString().padLeft(2, '0')}-${invoice.createdAt.day.toString().padLeft(2, '0')}',
                    style: AppTypography.telemetrySmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'TOTAL AMOUNT',
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  Text(
                    invoice.formattedTotal,
                    style: AppTypography.telemetryLarge(
                      fontWeight: FontWeight.bold,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
                  ),
                  if (invoice.outstandingBalanceCents > 0)
                    Text(
                      'Balance: ${invoice.formattedOutstanding}',
                      style: AppTypography.telemetrySmall(
                        color: AppColors.danger,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
            ],
          ),
          const Divider(height: 24),
          LayoutBuilder(
            builder: (context, cardConstraints) {
              final isNarrow = cardConstraints.maxWidth < 650;
              final custInfo = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CUSTOMER & VEHICLE',
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${invoice.customerName ?? 'Walk-in Customer'} • ${invoice.customerPhone ?? 'No phone'}',
                    style: AppTypography.bodySmall(
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
                  ),
                  Text(
                    '${invoice.vehiclePlate ?? 'NO PLATE'} • ${invoice.vehicleModel ?? 'Vehicle'}',
                    style: AppTypography.telemetrySmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              );

              final pills = Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _InvoiceFinancialPill(
                    label: 'LABOR',
                    value: invoice.formattedLabor,
                    isDark: isDark,
                  ),
                  _InvoiceFinancialPill(
                    label: 'PARTS',
                    value: invoice.formattedParts,
                    isDark: isDark,
                  ),
                  _InvoiceFinancialPill(
                    label: taxLabel,
                    value: invoice.formattedTax,
                    isDark: isDark,
                  ),
                  if (invoice.discountCents > 0)
                    _InvoiceFinancialPill(
                      label: 'DISCOUNT',
                      value: '-${invoice.formattedDiscount}',
                      isDark: isDark,
                      textColor: AppColors.success,
                    ),
                  if (invoice.depositAppliedCents > 0)
                    _InvoiceFinancialPill(
                      label: 'DEPOSIT',
                      value: '-${invoice.formattedDeposit}',
                      isDark: isDark,
                    ),
                ],
              );

              if (isNarrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    custInfo,
                    const SizedBox(height: AppSpacing.space12),
                    pills,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: custInfo),
                  const SizedBox(width: AppSpacing.space12),
                  pills,
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.space12),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: Key('btn_breakdown_${invoice.invoiceNumber}'),
                  onPressed: onOpenBreakdown,
                  icon: const Icon(Icons.receipt, size: 16),
                  label: const Text('ITEMS & BREAKDOWN'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
                if (invoice.status != InvoiceStatus.cancelled)
                  OutlinedButton.icon(
                    key: Key('btn_view_export_invoice_${invoice.id}'),
                    onPressed: onOpenExport,
                    icon: const Icon(Icons.print_outlined, size: 16),
                    label: const Text('VIEW / EXPORT'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.info,
                    ),
                  ),
                if (invoice.outstandingBalanceCents > 0 &&
                    invoice.status != InvoiceStatus.cancelled)
                  FilledButton.icon(
                    key: Key('btn_record_payment_${invoice.invoiceNumber}'),
                    onPressed: onOpenPayment,
                    icon: const Icon(Icons.payment, size: 16),
                    label: const Text('RECORD PAYMENT'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(InvoiceStatus status) {
    switch (status) {
      case InvoiceStatus.paid:
        return StatusBadge.success(status.displayName, icon: Icons.check_circle);
      case InvoiceStatus.partiallyPaid:
        return StatusBadge.warning(status.displayName, icon: Icons.pie_chart);
      case InvoiceStatus.issued:
        return StatusBadge.info(status.displayName, icon: Icons.outbox);
      case InvoiceStatus.draft:
        return StatusBadge(
          label: status.displayName,
          type: StatusBadgeType.neutral,
        );
      case InvoiceStatus.cancelled:
        return StatusBadge.danger(status.displayName, icon: Icons.cancel);
    }
  }
}

class _InvoiceFinancialPill extends StatelessWidget {
  const _InvoiceFinancialPill({
    required this.label,
    required this.value,
    required this.isDark,
    this.textColor,
  });

  final String label;
  final String value;
  final bool isDark;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTypography.labelSmall(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
          Text(
            value,
            style: AppTypography.telemetrySmall(
              fontWeight: FontWeight.bold,
              color: textColor ??
                  (isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.graphitePrimary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the itemized labor/parts breakdown bottom sheet for [invoice].
void showInvoiceBreakdownSheet({
  required BuildContext context,
  required InvoiceModel invoice,
  required List<InvoiceItemModel> items,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final taxLabel = formatTaxPercent(invoice.taxPercent);

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
    ),
    builder: (ctx) {
      return DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) {
          return Padding(
            padding: const EdgeInsets.all(AppSpacing.space16),
            child: ListView(
              controller: scrollController,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'INVOICE ITEMIZED BREAKDOWN',
                        style: AppTypography.headlineSmall(
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.graphitePrimary,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                Text(
                  '${invoice.invoiceNumber} • ${invoice.customerName ?? 'Customer'}',
                  style: AppTypography.telemetrySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const Divider(height: 24),
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Center(
                      child: Text(
                        'No line items found for this invoice.',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ),
                  )
                else
                  ...items.map((item) => _BreakdownLineTile(
                        item: item,
                        isDark: isDark,
                      )),
                const SizedBox(height: AppSpacing.space12),
                PitCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _InvoiceRecapRow(
                        title: 'Labor Subtotal',
                        amount: invoice.formattedLabor,
                        isDark: isDark,
                      ),
                      _InvoiceRecapRow(
                        title: 'Parts Subtotal',
                        amount: invoice.formattedParts,
                        isDark: isDark,
                      ),
                      if (invoice.discountCents > 0)
                        _InvoiceRecapRow(
                          title: 'Discount Applied',
                          amount: '-${invoice.formattedDiscount}',
                          isDark: isDark,
                          textColor: AppColors.success,
                        ),
                      _InvoiceRecapRow(
                        title: 'Taxable Subtotal',
                        amount: invoice.formattedTaxableSubtotal,
                        isDark: isDark,
                      ),
                      _InvoiceRecapRow(
                        title: 'PPN ($taxLabel%)',
                        amount: invoice.formattedTax,
                        isDark: isDark,
                      ),
                      if (invoice.depositAppliedCents > 0)
                        _InvoiceRecapRow(
                          title: 'Deposit Credited',
                          amount: '-${invoice.formattedDeposit}',
                          isDark: isDark,
                        ),
                      if (invoice.insuranceCoverageCents > 0)
                        _InvoiceRecapRow(
                          title: 'Insurance Coverage',
                          amount: '-${invoice.formattedInsurance}',
                          isDark: isDark,
                        ),
                      const Divider(),
                      _InvoiceRecapRow(
                        title: 'Total Invoice',
                        amount: invoice.formattedTotal,
                        isDark: isDark,
                        isBold: true,
                      ),
                      _InvoiceRecapRow(
                        title: 'Total Paid',
                        amount: invoice.formattedAmountPaid,
                        isDark: isDark,
                        textColor: AppColors.success,
                      ),
                      _InvoiceRecapRow(
                        title: 'Outstanding Balance',
                        amount: invoice.formattedOutstanding,
                        isDark: isDark,
                        textColor: invoice.outstandingBalanceCents > 0
                            ? AppColors.danger
                            : AppColors.success,
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}

class _BreakdownLineTile extends StatelessWidget {
  const _BreakdownLineTile({
    required this.item,
    required this.isDark,
  });

  final InvoiceItemModel item;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final isLabor = item.itemType == InvoiceItemType.labor;
    final tagColor = isLabor ? AppColors.info : AppColors.accentRed;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: tagColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              item.itemType.displayName.toUpperCase(),
              style: AppTypography.labelSmall(
                fontWeight: FontWeight.bold,
                color: tagColor,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.description,
                  style: AppTypography.bodySmall(
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
                Text(
                  '${item.quantity} x ${CurrencyFormatter.formatIdr(item.unitPriceCents)}',
                  style: AppTypography.telemetrySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          Text(
            CurrencyFormatter.formatIdr(item.totalPriceCents),
            style: AppTypography.telemetrySmall(
              fontWeight: FontWeight.bold,
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.graphitePrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceRecapRow extends StatelessWidget {
  const _InvoiceRecapRow({
    required this.title,
    required this.amount,
    required this.isDark,
    this.isBold = false,
    this.textColor,
  });

  final String title;
  final String amount;
  final bool isDark;
  final bool isBold;
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: isBold
                ? AppTypography.bodySmall(
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  )
                : AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
          ),
          Text(
            amount,
            style: AppTypography.telemetrySmall(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
              color: textColor ??
                  (isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.graphitePrimary),
            ),
          ),
        ],
      ),
    );
  }
}
