import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';

/// Bottom sheet allowing the customer to choose QRIS, Card, or Bank Transfer and pay.
class CustomerPaymentSheet extends StatefulWidget {
  const CustomerPaymentSheet({
    super.key,
    required this.invoice,
    required this.onPayConfirmed,
  });

  final InvoiceModel invoice;
  final void Function(PaymentMethod method, String refNumber) onPayConfirmed;

  @override
  State<CustomerPaymentSheet> createState() => _CustomerPaymentSheetState();
}

class _CustomerPaymentSheetState extends State<CustomerPaymentSheet> {
  PaymentMethod _channel = PaymentMethod.qris;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.lock, size: 20, color: AppColors.success),
                const SizedBox(width: AppSpacing.space8),
                Expanded(
                  child: Text(
                    'SECURE 1-CLICK SETTLEMENT',
                    style: AppTypography.labelSmall(
                      fontWeight: FontWeight.bold,
                      color: AppColors.success,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.space8),
            Text(
              'Pay ${widget.invoice.formattedOutstanding}',
              style: AppTypography.headlineMedium(
                color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
              ),
            ),
            Text(
              'Invoice: ${widget.invoice.invoiceNumber}',
              style: AppTypography.telemetrySmall(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const Divider(height: 24),
            Text(
              'SELECT PAYMENT CHANNEL',
              style: AppTypography.labelSmall(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: AppSpacing.space8),
            _buildChannelTile(
              PaymentMethod.qris,
              'QRIS Instant Payment',
              'Scan with GoPay, OVO, BCA, Mandiri, or any mobile banking app',
              Icons.qr_code_2,
              isDark,
            ),
            const SizedBox(height: 8),
            _buildChannelTile(
              PaymentMethod.card,
              'Saved Debit / Credit Card',
              'Visa / Mastercard (**** 4242)',
              Icons.credit_card,
              isDark,
            ),
            const SizedBox(height: 8),
            _buildChannelTile(
              PaymentMethod.bankTransfer,
              'Bank Transfer / VA',
              'BCA / Mandiri / BNI Virtual Account (Instant verification)',
              Icons.account_balance,
              isDark,
            ),
            const SizedBox(height: AppSpacing.space16),
            if (_channel == PaymentMethod.qris)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.qr_code_scanner,
                      size: 80,
                      color: AppColors.graphitePrimary,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Scan dynamic QR with your e-wallet or banking app',
                      style: AppTypography.bodySmall(
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.space16),
            FilledButton.icon(
              key: const Key('btn_confirm_customer_settlement'),
              onPressed: () {
                final refNum =
                    'SIM-CUST-${DateTime.now().millisecondsSinceEpoch.toString().substring(6)}';
                widget.onPayConfirmed(_channel, refNum);
              },
              icon: const Icon(Icons.check, size: 18),
              label: Text('CONFIRM PAYMENT (${widget.invoice.formattedOutstanding})'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 48),
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelTile(
    PaymentMethod method,
    String title,
    String subtitle,
    IconData icon,
    bool isDark,
  ) {
    final isSelected = _channel == method;

    return InkWell(
      key: Key('channel_tile_${method.name}'),
      onTap: () => setState(() => _channel = method),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.accentRed.withValues(alpha: 0.1)
              : (isDark ? AppColors.backgroundDark : AppColors.backgroundLight),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? AppColors.accentRed
                : (isDark ? AppColors.borderDark : AppColors.borderLight),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              color: isSelected
                  ? AppColors.accentRed
                  : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
            ),
            const SizedBox(width: AppSpacing.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTypography.bodySmall(
                      fontWeight: FontWeight.bold,
                      color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.telemetrySmall(
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle : Icons.radio_button_unchecked,
              color: isSelected
                  ? AppColors.accentRed
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
