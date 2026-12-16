import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Top header block showing billing badge, PPN tax rate, title, and subtitle.
class CustomerInvoicesHeader extends StatelessWidget {
  const CustomerInvoicesHeader({super.key, required this.taxPercent});

  final double taxPercent;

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
                color: AppColors.success.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
              ),
              child: Text(
                'CUSTOMER BILLING & SETTLEMENT',
                style: AppTypography.labelSmall(
                  color: AppColors.success,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            Text(
              'TAX INVOICE $taxLabel% PPN',
              style: AppTypography.telemetrySmall(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          'INVOICES & PAYMENTS',
          style: AppTypography.headlineMedium(
            color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          'View itemized repair bills, complete instant online settlements, and export official invoices.',
          style: AppTypography.bodySmall(
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }
}

/// Summary banner displaying total outstanding balance and quick PAY ONLINE button.
class CustomerOutstandingDueBanner extends StatelessWidget {
  const CustomerOutstandingDueBanner({
    super.key,
    required this.totalOutstandingDueCents,
    required this.dueCount,
    this.onPayOnline,
  });

  final int totalOutstandingDueCents;
  final int dueCount;
  final VoidCallback? onPayOnline;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasDue = totalOutstandingDueCents > 0;

    return PitCard(
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 540;
          final summaryRow = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (hasDue ? AppColors.danger : AppColors.success).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  hasDue ? Icons.error_outline : Icons.check_circle_outline,
                  color: hasDue ? AppColors.danger : AppColors.success,
                  size: 28,
                ),
              ),
              const SizedBox(width: AppSpacing.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasDue ? 'TOTAL OUTSTANDING BALANCE DUE' : 'ALL INVOICES SETTLED',
                      style: AppTypography.labelSmall(
                        fontWeight: FontWeight.bold,
                        color: hasDue ? AppColors.danger : AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasDue ? CurrencyFormatter.formatIdr(totalOutstandingDueCents) : 'Rp 0',
                      style: AppTypography.telemetryLarge(
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
                      ),
                    ),
                    Text(
                      hasDue
                          ? '$dueCount invoice(s) awaiting payment before vehicle handover.'
                          : 'No pending invoices. Your account is fully settled.',
                      style: AppTypography.bodySmall(
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final payButton = (hasDue && onPayOnline != null)
              ? FilledButton.icon(
                  key: const Key('btn_pay_all_or_first_due'),
                  onPressed: onPayOnline,
                  icon: const Icon(Icons.flash_on, size: 16),
                  label: const Text('PAY ONLINE'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                  ),
                )
              : null;

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summaryRow,
                if (payButton != null) ...[
                  const SizedBox(height: AppSpacing.space12),
                  Align(alignment: Alignment.centerRight, child: payButton),
                ],
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: summaryRow),
              if (payButton != null) ...[
                const SizedBox(width: AppSpacing.space12),
                payButton,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Card displaying one customer invoice with cost tags, export button, and payment CTA.
class CustomerInvoiceCard extends StatelessWidget {
  const CustomerInvoiceCard({
    super.key,
    required this.invoice,
    this.templateName,
    required this.onExport,
    required this.onPayOnline,
  });

  final InvoiceModel invoice;
  final String? templateName;
  final VoidCallback onExport;
  final VoidCallback onPayOnline;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final taxLabel = '${formatTaxPercent(invoice.taxPercent)}% PPN';
    final issuedDate =
        '${invoice.createdAt.year}-${invoice.createdAt.month.toString().padLeft(2, '0')}-${invoice.createdAt.day.toString().padLeft(2, '0')}';

    return PitCard(
      key: Key('customer_invoice_card_${invoice.invoiceNumber}'),
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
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
                          color: textColor,
                        ),
                      ),
                      invoice.isPaid
                          ? StatusBadge.success('PAID', icon: Icons.check_circle)
                          : StatusBadge.warning('PAYMENT DUE', icon: Icons.schedule),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${invoice.vehiclePlate ?? 'Plate'} • ${invoice.vehicleModel ?? 'Vehicle'}',
                    style: AppTypography.bodySmall(
                      fontWeight: FontWeight.w600,
                      color: textColor,
                    ),
                  ),
                  if (templateName != null && templateName!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    _buildTemplateChip(isDark, templateName!.trim()),
                  ],
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('TOTAL AMOUNT', style: AppTypography.labelSmall(color: secondaryColor)),
                  Text(
                    invoice.formattedTotal,
                    style: AppTypography.telemetryLarge(
                      fontWeight: FontWeight.bold,
                      color: textColor,
                    ),
                  ),
                  if (invoice.outstandingBalanceCents > 0)
                    Text(
                      'Due: ${invoice.formattedOutstanding}',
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
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _costTag('Labor', invoice.formattedLabor, isDark, textColor),
                  _costTag('Parts', invoice.formattedParts, isDark, textColor),
                  _costTag(taxLabel, invoice.formattedTax, isDark, textColor),
                  if (invoice.discountCents > 0)
                    _costTag(
                      'Discount',
                      '-${invoice.formattedDiscount}',
                      isDark,
                      textColor,
                      color: AppColors.success,
                    ),
                ],
              ),
              Text(
                'Issued: $issuedDate',
                style: AppTypography.telemetrySmall(color: secondaryColor),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (invoice.status != InvoiceStatus.cancelled)
                  OutlinedButton.icon(
                    key: Key('btn_customer_view_receipt_${invoice.invoiceNumber}'),
                    onPressed: onExport,
                    icon: const Icon(Icons.receipt_long, size: 16),
                    label: Text(invoice.isPaid ? 'RECEIPT / EXPORT' : 'VIEW / EXPORT'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: textColor,
                    ),
                  ),
                if (invoice.outstandingBalanceCents > 0 &&
                    invoice.status != InvoiceStatus.cancelled)
                  FilledButton.icon(
                    key: Key('btn_customer_pay_now_${invoice.invoiceNumber}'),
                    onPressed: onPayOnline,
                    icon: const Icon(Icons.credit_card, size: 16),
                    label: Text('PAY ONLINE (${invoice.formattedOutstanding})'),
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

  Widget _buildTemplateChip(bool isDark, String label) {
    final infoColor = isDark ? AppColors.infoDark : AppColors.info;
    return Container(
      key: Key('badge_invoice_template_${invoice.invoiceNumber}'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: infoColor.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: infoColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_outlined, size: 14, color: infoColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: AppTypography.labelSmall(color: infoColor, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _costTag(String label, String value, bool isDark, Color textColor, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
      ),
      child: Text(
        '$label: $value',
        style: AppTypography.telemetrySmall(
          fontWeight: FontWeight.w600,
          color: color ?? textColor,
        ),
      ),
    );
  }
}
