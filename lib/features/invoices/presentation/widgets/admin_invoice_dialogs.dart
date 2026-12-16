import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../data/models/invoice_export_payload.dart';
import '../../data/models/invoice_model.dart';

/// Dialog allowing Admin to configure global PPN tax rate and printable invoice workshop details.
class TaxAndWorkshopSettingsDialog extends StatefulWidget {
  const TaxAndWorkshopSettingsDialog({
    super.key,
    required this.initialSettings,
    required this.onSave,
  });

  final WorkshopSettingsModel initialSettings;
  final Future<String?> Function({
    required double taxPercent,
    required String workshopName,
    required String workshopAddress,
    required String workshopPhone,
    required String warrantyNotes,
    required String footerNote,
  }) onSave;

  @override
  State<TaxAndWorkshopSettingsDialog> createState() =>
      _TaxAndWorkshopSettingsDialogState();
}

class _TaxAndWorkshopSettingsDialogState
    extends State<TaxAndWorkshopSettingsDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _taxController;
  late TextEditingController _nameController;
  late TextEditingController _addressController;
  late TextEditingController _phoneController;
  late TextEditingController _warrantyController;
  late TextEditingController _footerController;

  bool _isSaving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _taxController = TextEditingController(
      text: formatTaxPercent(widget.initialSettings.taxPercent),
    );
    _nameController = TextEditingController(
      text: widget.initialSettings.workshopName,
    );
    _addressController = TextEditingController(
      text: widget.initialSettings.workshopAddress,
    );
    _phoneController = TextEditingController(
      text: widget.initialSettings.workshopPhone,
    );
    _warrantyController = TextEditingController(
      text: widget.initialSettings.warrantyNotes,
    );
    _footerController = TextEditingController(
      text: widget.initialSettings.footerNote,
    );
  }

  @override
  void dispose() {
    _taxController.dispose();
    _nameController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    _warrantyController.dispose();
    _footerController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final taxVal = double.tryParse(_taxController.text.trim());
    if (taxVal == null || taxVal < 0 || taxVal > 100) {
      setState(() {
        _submitError = 'Tax percent must be between 0 and 100.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _submitError = null;
    });

    final error = await widget.onSave(
      taxPercent: taxVal,
      workshopName: _nameController.text.trim(),
      workshopAddress: _addressController.text.trim(),
      workshopPhone: _phoneController.text.trim(),
      warrantyNotes: _warrantyController.text.trim(),
      footerNote: _footerController.text.trim(),
    );

    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _isSaving = false;
        _submitError = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space16),
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.tune, color: AppColors.accentRed),
                      const SizedBox(width: AppSpacing.space8),
                      Expanded(
                        child: Text(
                          'TAX & WORKSHOP SETTINGS',
                          style: AppTypography.headlineSmall(
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.graphitePrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed:
                            _isSaving ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const Divider(height: 20),
                  Text(
                    'DEFAULT PPN TAX RATE (%)',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_tax_percent'),
                    controller: _taxController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                    ],
                    decoration: InputDecoration(
                      suffixText: '%',
                      hintText: 'e.g. 11 or 12.5',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    validator: (val) {
                      final parsed = double.tryParse((val ?? '').trim());
                      if (parsed == null || parsed < 0 || parsed > 100) {
                        return 'Enter a tax rate between 0 and 100';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'WORKSHOP NAME',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_workshop_name'),
                    controller: _nameController,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Workshop name is required'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'WORKSHOP ADDRESS',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_workshop_address'),
                    controller: _addressController,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Workshop address is required'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'WORKSHOP PHONE',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_workshop_phone'),
                    controller: _phoneController,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? 'Workshop phone is required'
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'WARRANTY NOTES',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_warranty_notes'),
                    controller: _warrantyController,
                    maxLines: 3,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'INVOICE FOOTER NOTE',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextFormField(
                    key: const Key('input_settings_footer_note'),
                    controller: _footerController,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  if (_submitError != null) ...[
                    const SizedBox(height: AppSpacing.space12),
                    Text(
                      _submitError!,
                      style: AppTypography.bodySmall(color: AppColors.danger),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.space16),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(
                        onPressed:
                            _isSaving ? null : () => Navigator.pop(context),
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        child: const Text('CANCEL'),
                      ),
                      FilledButton.icon(
                        key: const Key('btn_save_workshop_settings'),
                        onPressed: _isSaving ? null : _submit,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.save, size: 18),
                        label: Text(_isSaving ? 'SAVING...' : 'SAVE SETTINGS'),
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
            ),
          ),
        ),
      ),
    );
  }
}

/// Modal dialog for recording invoice payment with multi-channel selection and cash change calculator.
class PaymentSettlementDialog extends StatefulWidget {
  const PaymentSettlementDialog({
    super.key,
    required this.invoice,
    required this.onPaymentRecorded,
  });

  final InvoiceModel invoice;
  final Function(
    int amountCents,
    PaymentMethod method,
    String? referenceNumber,
    int? cashTenderedCents,
    int changeCents,
  ) onPaymentRecorded;

  @override
  State<PaymentSettlementDialog> createState() =>
      _PaymentSettlementDialogState();
}

class _PaymentSettlementDialogState extends State<PaymentSettlementDialog> {
  PaymentMethod _selectedMethod = PaymentMethod.cash;
  late TextEditingController _amountController;
  late TextEditingController _cashTenderedController;
  late TextEditingController _refController;

  int _amountToPayCents = 0;
  int _cashTenderedCents = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _amountToPayCents = widget.invoice.outstandingBalanceCents > 0
        ? widget.invoice.outstandingBalanceCents
        : widget.invoice.totalAmountCents;

    _amountController = TextEditingController(
      text: CurrencyFormatter.centsToIdr(_amountToPayCents).toString(),
    );

    _cashTenderedCents = _amountToPayCents;
    _cashTenderedController = TextEditingController(
      text: CurrencyFormatter.centsToIdr(_cashTenderedCents).toString(),
    );

    _refController = TextEditingController(
      text:
          'SIM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
    );
  }

  @override
  void dispose() {
    _amountController.dispose();
    _cashTenderedController.dispose();
    _refController.dispose();
    super.dispose();
  }

  int get _calculatedChangeCents =>
      InvoiceModel.calculateCashChange(_cashTenderedCents, _amountToPayCents);

  void _onAmountChanged(String val) {
    final rupiah = int.tryParse(val.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    setState(() {
      _amountToPayCents = CurrencyFormatter.idrToCents(rupiah);
      _validate();
    });
  }

  void _onCashTenderedChanged(String val) {
    final rupiah = int.tryParse(val.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    setState(() {
      _cashTenderedCents = CurrencyFormatter.idrToCents(rupiah);
      _validate();
    });
  }

  void _validate() {
    if (_amountToPayCents <= 0) {
      _error = 'Payment amount must be greater than zero.';
    } else if (_amountToPayCents > widget.invoice.outstandingBalanceCents &&
        widget.invoice.outstandingBalanceCents > 0) {
      _error = 'Amount exceeds outstanding balance.';
    } else if (_selectedMethod == PaymentMethod.cash &&
        _cashTenderedCents < _amountToPayCents) {
      _error = 'Cash tendered is less than amount to pay.';
    } else {
      _error = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final primaryColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child:
                          const Icon(Icons.point_of_sale, color: AppColors.success),
                    ),
                    const SizedBox(width: AppSpacing.space8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'FINANCIAL SETTLEMENT',
                            style: AppTypography.labelSmall(
                              color: AppColors.success,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            widget.invoice.invoiceNumber,
                            style: AppTypography.headlineSmall(
                              color: primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.backgroundDark
                        : AppColors.backgroundLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Outstanding Due:',
                        style: AppTypography.bodySmall(color: labelColor),
                      ),
                      Text(
                        widget.invoice.formattedOutstanding,
                        style: AppTypography.telemetryMedium(
                          fontWeight: FontWeight.bold,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.space12),
                Text(
                  'SELECT SETTLEMENT METHOD',
                  style: AppTypography.labelSmall(color: labelColor),
                ),
                const SizedBox(height: AppSpacing.space4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: PaymentMethod.values.map((method) {
                    final isSelected = _selectedMethod == method;
                    return ChoiceChip(
                      key: Key('chip_payment_${method.name}'),
                      label: Text(method.displayName),
                      selected: isSelected,
                      selectedColor: AppColors.accentRed.withValues(alpha: 0.2),
                      side: BorderSide(
                        color: isSelected
                            ? AppColors.accentRed
                            : (isDark
                                ? AppColors.borderDark
                                : AppColors.borderLight),
                      ),
                      labelStyle: AppTypography.bodySmall(
                        fontWeight:
                            isSelected ? FontWeight.bold : FontWeight.normal,
                        color: isSelected ? AppColors.accentRed : primaryColor,
                      ),
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _selectedMethod = method;
                            _validate();
                          });
                        }
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.space12),
                Text(
                  'AMOUNT TO SETTLE (IDR)',
                  style: AppTypography.labelSmall(color: labelColor),
                ),
                const SizedBox(height: AppSpacing.space4),
                TextField(
                  key: const Key('input_payment_amount'),
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onAmountChanged,
                  style: AppTypography.telemetryMedium(color: primaryColor),
                  decoration: InputDecoration(
                    prefixText: 'Rp ',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.space12),
                if (_selectedMethod == PaymentMethod.cash) ...[
                  Text(
                    'CASH TENDERED (IDR)',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  TextField(
                    key: const Key('input_cash_tendered'),
                    controller: _cashTenderedController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: _onCashTenderedChanged,
                    style: AppTypography.telemetryMedium(color: primaryColor),
                    decoration: InputDecoration(
                      prefixText: 'Rp ',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  Wrap(
                    spacing: 6,
                    children: [
                      _buildQuickCashChip('Exact', _amountToPayCents),
                      _buildQuickCashChip(
                        '+50k',
                        _amountToPayCents + CurrencyFormatter.idrToCents(50000),
                      ),
                      _buildQuickCashChip(
                        '+100k',
                        _amountToPayCents + CurrencyFormatter.idrToCents(100000),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.space8),
                  Container(
                    key: const Key('card_cash_change'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _calculatedChangeCents >= 0
                          ? AppColors.success.withValues(alpha: 0.1)
                          : AppColors.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _calculatedChangeCents >= 0
                            ? AppColors.success
                            : AppColors.danger,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'CHANGE TO CUSTOMER:',
                          style: AppTypography.labelSmall(
                            fontWeight: FontWeight.bold,
                            color: _calculatedChangeCents >= 0
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                        Text(
                          CurrencyFormatter.formatIdr(_calculatedChangeCents),
                          style: AppTypography.telemetryMedium(
                            fontWeight: FontWeight.bold,
                            color: _calculatedChangeCents >= 0
                                ? AppColors.success
                                : AppColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  Text(
                    'PAYMENT REFERENCE / TRACE NO.',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  TextField(
                    key: const Key('input_payment_reference'),
                    controller: _refController,
                    style: AppTypography.telemetrySmall(color: primaryColor),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                      border:
                          Border.all(color: AppColors.info.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified,
                            color: AppColors.info, size: 18),
                        const SizedBox(width: AppSpacing.space8),
                        Expanded(
                          child: Text(
                            _selectedMethod == PaymentMethod.qris
                                ? 'Simulated dynamic QRIS code generated. Scan with customer mobile banking app.'
                                : 'Simulated EDC payment gateway approved transaction.',
                            style: AppTypography.bodySmall(
                              color: AppColors.info,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.space8),
                  Text(
                    _error!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ],
                const SizedBox(height: AppSpacing.space16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: const Text('CANCEL'),
                    ),
                    FilledButton.icon(
                      key: const Key('btn_confirm_payment_settlement'),
                      onPressed: _error == null && _amountToPayCents > 0
                          ? () {
                              widget.onPaymentRecorded(
                                _amountToPayCents,
                                _selectedMethod,
                                _refController.text.trim(),
                                _selectedMethod == PaymentMethod.cash
                                    ? _cashTenderedCents
                                    : null,
                                _selectedMethod == PaymentMethod.cash
                                    ? _calculatedChangeCents
                                    : 0,
                              );
                            }
                          : null,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('CONFIRM SETTLEMENT'),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQuickCashChip(String label, int cents) {
    return ActionChip(
      label: Text(
        '$label (${CurrencyFormatter.formatIdr(cents)})',
        style: const TextStyle(fontSize: 11),
      ),
      onPressed: () {
        setState(() {
          _cashTenderedCents = cents;
          _cashTenderedController.text =
              CurrencyFormatter.centsToIdr(cents).toString();
          _validate();
        });
      },
    );
  }
}

/// Dialog for generating a new service order invoice with editable PPN tax rate and live total preview.
class GenerateInvoiceDialog extends StatefulWidget {
  const GenerateInvoiceDialog({
    super.key,
    required this.eligibleOrders,
    this.initialTaxPercent = 11.0,
    required this.onGenerate,
  });

  final List<Map<String, dynamic>> eligibleOrders;
  final double initialTaxPercent;
  final Function(
    String serviceOrderId,
    double taxPercent,
    int discountCents,
    String? discountReason,
    int depositCents,
    int insuranceCents,
  ) onGenerate;

  @override
  State<GenerateInvoiceDialog> createState() => _GenerateInvoiceDialogState();
}

class _GenerateInvoiceDialogState extends State<GenerateInvoiceDialog> {
  String? _selectedOrderId;
  late double _taxPercent;
  bool _isTaxValid = true;
  late TextEditingController _taxPercentController;
  final TextEditingController _discountController =
      TextEditingController(text: '0');
  final TextEditingController _discountReasonController =
      TextEditingController();
  final TextEditingController _depositController =
      TextEditingController(text: '0');
  final TextEditingController _insuranceController =
      TextEditingController(text: '0');
  final TextEditingController _manualOrderIdController =
      TextEditingController();

  int _discountCents = 0;
  int _depositCents = 0;
  int _insuranceCents = 0;

  @override
  void initState() {
    super.initState();
    _taxPercent = widget.initialTaxPercent;
    _taxPercentController = TextEditingController(
      text: formatTaxPercent(widget.initialTaxPercent),
    );
    if (widget.eligibleOrders.isNotEmpty) {
      _selectedOrderId = widget.eligibleOrders.first['id'] as String?;
    }
  }

  @override
  void dispose() {
    _taxPercentController.dispose();
    _discountController.dispose();
    _discountReasonController.dispose();
    _depositController.dispose();
    _insuranceController.dispose();
    _manualOrderIdController.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _selectedOrder {
    if (_selectedOrderId == null) return null;
    for (final order in widget.eligibleOrders) {
      if (order['id'] == _selectedOrderId) return order;
    }
    return null;
  }

  ({int laborCents, int partsCents}) _computeOrderEstimatedSubtotals(
    Map<String, dynamic>? order,
  ) {
    if (order == null) return (laborCents: 0, partsCents: 0);

    if (order['subtotal_labor_cents'] != null ||
        order['subtotal_parts_cents'] != null) {
      return (
        laborCents: (order['subtotal_labor_cents'] as num?)?.toInt() ?? 0,
        partsCents: (order['subtotal_parts_cents'] as num?)?.toInt() ?? 0,
      );
    }

    int laborCents = 0;
    int partsCents = 0;
    bool hasApprovedEstimateItems = false;

    final estimates = (order['estimates'] as List?) ?? const [];
    for (final estRaw in estimates) {
      if (estRaw is! Map) continue;
      final status = estRaw['status'] as String?;
      if (status != 'approved' && status != 'partially_approved') continue;
      final items = (estRaw['estimate_items'] as List?) ?? const [];
      for (final itemRaw in items) {
        if (itemRaw is! Map) continue;
        if (itemRaw['authorization_status'] != 'approved') continue;
        hasApprovedEstimateItems = true;
        final total = (itemRaw['total_price_cents'] as num?)?.toInt() ?? 0;
        final type = itemRaw['item_type'] as String?;
        if (type == 'part') {
          partsCents += total;
        } else if (type == 'labor' || type == 'package' || type == 'fee') {
          laborCents += total;
        }
      }
    }

    if (!hasApprovedEstimateItems) {
      final tasks = (order['service_order_tasks'] as List?) ?? const [];
      for (final taskRaw in tasks) {
        if (taskRaw is! Map) continue;
        final minutes =
            (taskRaw['estimated_duration_minutes'] as num?)?.toInt() ?? 60;
        final computed = minutes * 15000;
        laborCents += computed > 500000 ? computed : 500000;
      }

      final consumptions =
          (order['service_task_part_consumptions'] as List?) ?? const [];
      for (final consRaw in consumptions) {
        if (consRaw is! Map) continue;
        final qty = (consRaw['quantity_consumed'] as num?)?.toInt() ?? 0;
        if (qty <= 0) continue;
        final part = consRaw['parts'];
        final selling =
            part is Map ? ((part['selling_price_cents'] as num?)?.toInt() ?? 0) : 0;
        partsCents += qty * selling;
      }
    }

    return (laborCents: laborCents, partsCents: partsCents);
  }

  void _onTaxChanged(String val) {
    final parsed = double.tryParse(val.trim());
    setState(() {
      if (parsed != null && parsed >= 0 && parsed <= 100) {
        _taxPercent = parsed;
        _isTaxValid = true;
      } else {
        _isTaxValid = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final labelColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final primaryColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final subtotals = _computeOrderEstimatedSubtotals(_selectedOrder);
    final taxableCents = InvoiceModel.calculateTaxableSubtotal(
      subtotals.laborCents,
      subtotals.partsCents,
      _discountCents,
    );
    final estimatedTaxCents = _isTaxValid
        ? InvoiceModel.calculateTax(taxableCents, _taxPercent)
        : 0;
    final estimatedGrandTotalCents = _isTaxValid
        ? InvoiceModel.calculateGrandTotal(
            subtotalLaborCents: subtotals.laborCents,
            subtotalPartsCents: subtotals.partsCents,
            discountCents: _discountCents,
            insuranceCoverageCents: _insuranceCents,
            taxPercent: _taxPercent,
          )
        : 0;
    final estimatedRemainingCents = InvoiceModel.calculateOutstandingBalance(
      estimatedGrandTotalCents,
      _depositCents,
    );
    final taxLabel = _isTaxValid ? formatTaxPercent(_taxPercent) : '-';

    final taxFieldColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PPN TAX (%)',
          style: AppTypography.labelSmall(color: labelColor),
        ),
        const SizedBox(height: 4),
        TextFormField(
          key: const Key('input_invoice_tax_percent'),
          controller: _taxPercentController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
          ],
          onChanged: _onTaxChanged,
          style: AppTypography.telemetryMedium(
            fontWeight: FontWeight.bold,
            color: primaryColor,
          ),
          decoration: InputDecoration(
            suffixText: '%',
            errorText: _isTaxValid ? null : '0 - 100',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ],
    );

    final discountFieldColumn = _IdrNumberFieldColumn(
      fieldKey: const Key('input_invoice_discount'),
      label: 'DISCOUNT (IDR)',
      controller: _discountController,
      labelColor: labelColor,
      onCentsChanged: (cents) => setState(() => _discountCents = cents),
    );

    final depositFieldColumn = _IdrNumberFieldColumn(
      fieldKey: const Key('input_invoice_deposit'),
      label: 'DEPOSIT CREDITED (IDR)',
      controller: _depositController,
      labelColor: labelColor,
      onCentsChanged: (cents) => setState(() => _depositCents = cents),
    );

    final insuranceFieldColumn = _IdrNumberFieldColumn(
      fieldKey: const Key('input_invoice_insurance'),
      label: 'INSURANCE (IDR)',
      controller: _insuranceController,
      labelColor: labelColor,
      onCentsChanged: (cents) => setState(() => _insuranceCents = cents),
    );

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space16),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(Icons.receipt, color: AppColors.accentRed),
                    const SizedBox(width: AppSpacing.space8),
                    Expanded(
                      child: Text(
                        'GENERATE SERVICE INVOICE',
                        style: AppTypography.headlineSmall(color: primaryColor),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 24),
                Text(
                  'SELECT SERVICE ORDER',
                  style: AppTypography.labelSmall(color: labelColor),
                ),
                const SizedBox(height: AppSpacing.space4),
                if (widget.eligibleOrders.isNotEmpty) ...[
                  DropdownButtonFormField<String>(
                    key: const Key('dropdown_service_order'),
                    initialValue: _selectedOrderId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    items: widget.eligibleOrders.map((order) {
                      final orderNum =
                          order['order_number'] as String? ?? 'SO-UNKNOWN';
                      final customer =
                          (order['customers'] as Map?)?['full_name'] as String? ??
                              'Customer';
                      final plate =
                          (order['vehicles'] as Map?)?['license_plate'] as String? ??
                              '';
                      return DropdownMenuItem<String>(
                        value: order['id'] as String,
                        child: Text(
                          '$orderNum • $customer ($plate)',
                          style: AppTypography.bodySmall(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: (val) => setState(() => _selectedOrderId = val),
                  ),
                ] else ...[
                  TextField(
                    key: const Key('input_manual_service_order_id'),
                    controller: _manualOrderIdController,
                    decoration: InputDecoration(
                      hintText: 'Enter Service Order UUID',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.space12),
                _ResponsiveFieldPair(
                  first: taxFieldColumn,
                  second: discountFieldColumn,
                ),
                const SizedBox(height: AppSpacing.space12),
                if (_discountCents > 0) ...[
                  Text(
                    'DISCOUNT REASON (AUDIT)',
                    style: AppTypography.labelSmall(color: labelColor),
                  ),
                  const SizedBox(height: 4),
                  TextField(
                    key: const Key('input_invoice_discount_reason'),
                    controller: _discountReasonController,
                    decoration: InputDecoration(
                      hintText: 'Reason for promotional or loyalty discount',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space12),
                ],
                _ResponsiveFieldPair(
                  first: depositFieldColumn,
                  second: insuranceFieldColumn,
                ),
                const SizedBox(height: AppSpacing.space12),
                Container(
                  key: const Key('card_generate_invoice_preview'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.backgroundDark
                        : AppColors.backgroundLight,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color:
                          isDark ? AppColors.borderDark : AppColors.borderLight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'LIVE TAX & TOTAL ESTIMATE',
                        style: AppTypography.labelSmall(
                          fontWeight: FontWeight.bold,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _EstimatePreviewRow(
                        label: 'Labor & Parts Subtotal',
                        value: CurrencyFormatter.formatIdr(
                            subtotals.laborCents + subtotals.partsCents),
                        isDark: isDark,
                      ),
                      if (_discountCents > 0)
                        _EstimatePreviewRow(
                          label: 'Discount',
                          value: '-${CurrencyFormatter.formatIdr(_discountCents)}',
                          isDark: isDark,
                        ),
                      _EstimatePreviewRow(
                        label: 'Taxable Subtotal',
                        value: CurrencyFormatter.formatIdr(taxableCents),
                        isDark: isDark,
                      ),
                      _EstimatePreviewRow(
                        label: 'PPN ($taxLabel%)',
                        value: CurrencyFormatter.formatIdr(estimatedTaxCents),
                        isDark: isDark,
                      ),
                      if (_insuranceCents > 0)
                        _EstimatePreviewRow(
                          label: 'Insurance Deduction',
                          value: '-${CurrencyFormatter.formatIdr(_insuranceCents)}',
                          isDark: isDark,
                        ),
                      const Divider(height: 14),
                      _EstimatePreviewRow(
                        label: 'Estimated Grand Total',
                        value: CurrencyFormatter.formatIdr(
                            estimatedGrandTotalCents),
                        isDark: isDark,
                        isBold: true,
                      ),
                      if (_depositCents > 0)
                        _EstimatePreviewRow(
                          label: 'Balance After Deposit',
                          value: CurrencyFormatter.formatIdr(
                              estimatedRemainingCents),
                          isDark: isDark,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.space16),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      child: const Text('CANCEL'),
                    ),
                    FilledButton.icon(
                      key: const Key('btn_confirm_generate_invoice'),
                      onPressed: _isTaxValid
                          ? () {
                              final orderId = _selectedOrderId ??
                                  _manualOrderIdController.text.trim();
                              if (orderId.isNotEmpty) {
                                final reason =
                                    _discountReasonController.text.trim();
                                widget.onGenerate(
                                  orderId,
                                  _taxPercent,
                                  _discountCents,
                                  reason.isEmpty ? null : reason,
                                  _depositCents,
                                  _insuranceCents,
                                );
                              }
                            }
                          : null,
                      icon: const Icon(Icons.create, size: 18),
                      label: const Text('CREATE INVOICE'),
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
          ),
        ),
      ),
    );
  }
}

class _IdrNumberFieldColumn extends StatelessWidget {
  const _IdrNumberFieldColumn({
    required this.fieldKey,
    required this.label,
    required this.controller,
    required this.labelColor,
    required this.onCentsChanged,
  });

  final Key fieldKey;
  final String label;
  final TextEditingController controller;
  final Color labelColor;
  final ValueChanged<int> onCentsChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.labelSmall(color: labelColor),
        ),
        const SizedBox(height: 4),
        TextField(
          key: fieldKey,
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (val) {
            final idr = int.tryParse(val) ?? 0;
            onCentsChanged(CurrencyFormatter.idrToCents(idr));
          },
          decoration: InputDecoration(
            prefixText: 'Rp ',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ],
    );
  }
}

class _ResponsiveFieldPair extends StatelessWidget {
  const _ResponsiveFieldPair({
    required this.first,
    required this.second,
  });

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 400) {
          return Column(
            children: [
              first,
              const SizedBox(height: AppSpacing.space12),
              second,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: first),
            const SizedBox(width: AppSpacing.space12),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

class _EstimatePreviewRow extends StatelessWidget {
  const _EstimatePreviewRow({
    required this.label,
    required this.value,
    required this.isDark,
    this.isBold = false,
  });

  final String label;
  final String value;
  final bool isDark;
  final bool isBold;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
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
            value,
            style: AppTypography.telemetrySmall(
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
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
