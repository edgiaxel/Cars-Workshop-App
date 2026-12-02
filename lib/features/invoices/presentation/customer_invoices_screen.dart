import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../../../../app/router/route_paths.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../shared/navigation/role_navigation.dart';
import '../../../../shared/widgets/pit_card.dart';
import '../../../../shared/widgets/responsive_role_scaffold.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../data/models/invoice_export_payload.dart';
import '../data/models/invoice_model.dart';
import '../data/repositories/invoice_repository.dart';
import 'widgets/invoice_export_preview_dialog.dart';

/// Customer Invoices & Payment Portal Screen (F-015).
/// Features:
/// - Connected to live Supabase backend.
/// - Outstanding balance banner with instant online payment trigger.
/// - Tabbed view: Pending Settlement vs Settled History.
/// - Online payment settlement via QRIS, Bank Transfer / VA, and Debit/Credit Card.
/// - Printable PNG/JPG/PDF invoice export on both pending and settled invoices.
class CustomerInvoicesScreen extends ConsumerStatefulWidget {
  const CustomerInvoicesScreen({
    super.key,
    this.initialInvoices,
    this.repository,
    this.customerId,
    this.initialWorkshopSettings,
  });

  final List<InvoiceModel>? initialInvoices;
  final IInvoiceRepository? repository;
  final String? customerId;
  final WorkshopSettingsModel? initialWorkshopSettings;

  @override
  ConsumerState<CustomerInvoicesScreen> createState() =>
      _CustomerInvoicesScreenState();
}

class _CustomerInvoicesScreenState extends ConsumerState<CustomerInvoicesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  List<InvoiceModel> _invoices = [];
  WorkshopSettingsModel _workshopSettings = const WorkshopSettingsModel();
  String? _customerRecordId;
  String? _customerName;

  IInvoiceRepository get _repo =>
      widget.repository ?? ref.read(invoiceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    if (widget.initialWorkshopSettings != null) {
      _workshopSettings = widget.initialWorkshopSettings!;
    } else if (widget.repository != null || widget.initialInvoices == null) {
      _loadWorkshopSettings();
    }

    _customerRecordId = widget.customerId;
    if (widget.initialInvoices != null && widget.initialInvoices!.isNotEmpty) {
      _invoices = List.from(widget.initialInvoices!);
    } else {
      _loadCustomerInvoices();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadWorkshopSettings() async {
    final result = await _repo.fetchWorkshopSettings();
    if (!mounted) return;
    result.when(
      success: (settings) {
        setState(() {
          _workshopSettings = settings;
        });
      },
      failure: (_) {},
    );
  }

  Future<void> _loadCustomerInvoices() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (_customerRecordId == null) {
        final user = sb.Supabase.instance.client.auth.currentUser;
        if (user != null) {
          final custData = await sb.Supabase.instance.client
              .from('customers')
              .select('id, full_name')
              .eq('profile_id', user.id)
              .maybeSingle();
          if (custData != null) {
            _customerRecordId = custData['id'] as String?;
            if (custData['full_name'] != null) {
              _customerName = custData['full_name'] as String;
            }
          }
        }
      }
    } catch (_) {
      // Supabase uninitialized or offline
    }

    final result = await _repo.fetchInvoices(customerId: _customerRecordId);
    if (!mounted) return;

    result.when(
      success: (data) {
        setState(() {
          _invoices = data;
          _isLoading = false;
        });
      },
      failure: (exception) {
        setState(() {
          if (widget.initialInvoices != null) {
            _invoices = List.from(widget.initialInvoices!);
          } else {
            _errorMessage = exception.message;
          }
          _isLoading = false;
        });
      },
    );
  }

  List<InvoiceModel> get _dueInvoices => _invoices
      .where((inv) => !inv.isPaid && inv.status != InvoiceStatus.cancelled)
      .toList();

  List<InvoiceModel> get _paidInvoices =>
      _invoices.where((inv) => inv.isPaid).toList();

  int get _totalOutstandingDueCents =>
      _dueInvoices.fold(0, (sum, inv) => sum + inv.outstandingBalanceCents);

  double get _headerTaxPercent {
    if (_invoices.isNotEmpty) {
      return _invoices.first.taxPercent;
    }
    return _workshopSettings.taxPercent;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated
        ? auth.userProfile.fullName
        : (_customerName ?? 'User');

    return ResponsiveRoleScaffold(
      roleTitle: 'Customer Portal',
      userName: userName,
      userSubtitle: 'Vehicle Owner Member',
      currentIndex: 4,
      navItems: RoleNavigation.customerNavItems,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        index,
        currentIndex: 4,
      ),
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh Invoices',
          onPressed: () async {
            await _loadWorkshopSettings();
            await _loadCustomerInvoices();
          },
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildScreenHeader(isDark),
            const SizedBox(height: AppSpacing.space24),
            _buildOutstandingDueBanner(isDark),
            const SizedBox(height: AppSpacing.space24),
            if (_errorMessage != null) ...[
              _buildErrorBanner(isDark),
              const SizedBox(height: AppSpacing.space12),
            ],
            if (_successMessage != null) ...[
              _buildSuccessBanner(isDark),
              const SizedBox(height: AppSpacing.space12),
            ],
            _buildTabBar(isDark),
            const SizedBox(height: AppSpacing.space12),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: AppColors.accentRed),
                ),
              )
            else
              _buildInvoicesList(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenHeader(bool isDark) {
    final taxLabel = formatTaxPercent(_headerTaxPercent);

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
                border:
                    Border.all(color: AppColors.success.withValues(alpha: 0.4)),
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
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          'INVOICES & PAYMENTS',
          style: AppTypography.headlineMedium(
            color: isDark
                ? AppColors.textPrimaryDark
                : AppColors.graphitePrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.space4),
        Text(
          'View itemized repair bills, complete instant online settlements, and export official invoices.',
          style: AppTypography.bodySmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
      ],
    );
  }

  Widget _buildOutstandingDueBanner(bool isDark) {
    final hasDue = _totalOutstandingDueCents > 0;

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
                  color: (hasDue ? AppColors.danger : AppColors.success)
                      .withValues(alpha: 0.15),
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
                      hasDue
                          ? 'TOTAL OUTSTANDING BALANCE DUE'
                          : 'ALL INVOICES SETTLED',
                      style: AppTypography.labelSmall(
                        fontWeight: FontWeight.bold,
                        color: hasDue ? AppColors.danger : AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      hasDue
                          ? CurrencyFormatter.formatIdr(
                              _totalOutstandingDueCents)
                          : 'Rp 0',
                      style: AppTypography.telemetryLarge(
                        fontWeight: FontWeight.bold,
                        color: isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.graphitePrimary,
                      ),
                    ),
                    Text(
                      hasDue
                          ? '${_dueInvoices.length} invoice(s) awaiting payment before vehicle handover.'
                          : 'No pending invoices. Your account is fully settled.',
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final payButton = (hasDue && _dueInvoices.isNotEmpty)
              ? FilledButton.icon(
                  key: const Key('btn_pay_all_or_first_due'),
                  onPressed: () => _openCustomerPaymentSheet(_dueInvoices.first),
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
                  Align(
                    alignment: Alignment.centerRight,
                    child: payButton,
                  ),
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

  Widget _buildTabBar(bool isDark) {
    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: TabBar(
        controller: _tabController,
        indicatorColor: AppColors.accentRed,
        labelColor: AppColors.accentRed,
        unselectedLabelColor:
            isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
        labelStyle: AppTypography.labelMedium(fontWeight: FontWeight.bold),
        tabs: [
          Tab(
            key: const Key('tab_customer_due'),
            text: 'PENDING SETTLEMENT (${_dueInvoices.length})',
          ),
          Tab(
            key: const Key('tab_customer_paid'),
            text: 'SETTLED HISTORY (${_paidInvoices.length})',
          ),
        ],
      ),
    );
  }

  Widget _buildInvoicesList(bool isDark) {
    final list = _tabController.index == 0 ? _dueInvoices : _paidInvoices;

    if (list.isEmpty) {
      return PitCard(
        padding: const EdgeInsets.all(40),
        child: Column(
          children: [
            Icon(
              _tabController.index == 0 ? Icons.task_alt : Icons.history,
              size: 48,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
            const SizedBox(height: AppSpacing.space12),
            Text(
              _tabController.index == 0
                  ? 'NO PENDING INVOICES'
                  : 'NO SETTLED INVOICES YET',
              style: AppTypography.headlineSmall(
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space4),
            Text(
              _tabController.index == 0
                  ? 'All services have been paid and settled. Thank you for choosing PitMate!'
                  : 'Completed tax invoices will appear here once service orders are finalized.',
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

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.space12),
      itemBuilder: (context, index) {
        final invoice = list[index];
        return _buildCustomerInvoiceCard(invoice, isDark);
      },
    );
  }

  Widget _buildCustomerInvoiceCard(InvoiceModel invoice, bool isDark) {
    final taxLabel = '${formatTaxPercent(invoice.taxPercent)}% PPN';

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
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.graphitePrimary,
                        ),
                      ),
                      invoice.isPaid
                          ? StatusBadge.success('PAID', icon: Icons.check_circle)
                          : StatusBadge.warning('PAYMENT DUE',
                              icon: Icons.schedule),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${invoice.vehiclePlate ?? 'Plate'} • ${invoice.vehicleModel ?? 'Vehicle'}',
                    style: AppTypography.bodySmall(
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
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
                  _buildCostTag('Labor', invoice.formattedLabor, isDark),
                  _buildCostTag('Parts', invoice.formattedParts, isDark),
                  _buildCostTag(taxLabel, invoice.formattedTax, isDark),
                  if (invoice.discountCents > 0)
                    _buildCostTag(
                      'Discount',
                      '-${invoice.formattedDiscount}',
                      isDark,
                      color: AppColors.success,
                    ),
                ],
              ),
              Text(
                'Issued: ${invoice.createdAt.year}-${invoice.createdAt.month.toString().padLeft(2, '0')}-${invoice.createdAt.day.toString().padLeft(2, '0')}',
                style: AppTypography.telemetrySmall(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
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
                    onPressed: () => _openInvoiceExportDialog(invoice),
                    icon: const Icon(Icons.receipt_long, size: 16),
                    label: Text(
                        invoice.isPaid ? 'RECEIPT / EXPORT' : 'VIEW / EXPORT'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
                  ),
                if (invoice.outstandingBalanceCents > 0 &&
                    invoice.status != InvoiceStatus.cancelled)
                  FilledButton.icon(
                    key: Key('btn_customer_pay_now_${invoice.invoiceNumber}'),
                    onPressed: () => _openCustomerPaymentSheet(invoice),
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

  Widget _buildCostTag(String label, String value, bool isDark,
      {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Text(
        '$label: $value',
        style: AppTypography.telemetrySmall(
          fontWeight: FontWeight.w600,
          color: color ??
              (isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.15),
        border: Border.all(color: AppColors.danger),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger, size: 20),
          const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Text(
              _errorMessage!,
              style: AppTypography.bodySmall(color: AppColors.danger),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: AppColors.danger),
            onPressed: () => setState(() => _errorMessage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.15),
        border: Border.all(color: AppColors.success),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline,
              color: AppColors.success, size: 20),
          const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Text(
              _successMessage!,
              style: AppTypography.bodySmall(color: AppColors.success),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: AppColors.success),
            onPressed: () => setState(() => _successMessage = null),
          ),
        ],
      ),
    );
  }

  void _openCustomerPaymentSheet(InvoiceModel invoice) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return _CustomerPaymentSheet(
          invoice: invoice,
          onPayConfirmed: (method, refNumber) async {
            Navigator.pop(ctx);
            setState(() => _isLoading = true);

            final result = await _repo.recordPayment(
              invoiceId: invoice.id,
              amountCents: invoice.outstandingBalanceCents,
              paymentMethod: method,
              referenceNumber: refNumber,
            );

            if (!mounted) return;
            result.when(
              success: (paymentId) async {
                setState(() {
                  _successMessage =
                      'Payment completed! Invoice is settled in full.';
                });
                await _loadCustomerInvoices();
                if (!mounted) return;

                final updated = _invoices.firstWhere(
                  (inv) => inv.id == invoice.id,
                  orElse: () => invoice.copyWith(
                    status: InvoiceStatus.paid,
                    amountPaidCents: invoice.totalAmountCents,
                    outstandingBalanceCents: 0,
                  ),
                );
                if (updated.isPaid) {
                  _tabController.animateTo(1);
                }
                _openInvoiceExportDialog(updated);
              },
              failure: (exception) {
                setState(() {
                  _errorMessage = exception.message;
                  _isLoading = false;
                });
              },
            );
          },
        );
      },
    );
  }

  void _openInvoiceExportDialog(InvoiceModel invoice) {
    InvoiceExportPreviewDialog.show(
      context,
      invoiceId: invoice.id,
      invoiceNumber: invoice.invoiceNumber,
      repository: widget.repository,
    );
  }
}

/// Bottom sheet for instant online payment settlement from the customer side.
class _CustomerPaymentSheet extends StatefulWidget {
  const _CustomerPaymentSheet({
    required this.invoice,
    required this.onPayConfirmed,
  });

  final InvoiceModel invoice;
  final Function(PaymentMethod method, String refNumber) onPayConfirmed;

  @override
  State<_CustomerPaymentSheet> createState() => _CustomerPaymentSheetState();
}

class _CustomerPaymentSheetState extends State<_CustomerPaymentSheet> {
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
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ),
            ),
            Text(
              'Invoice: ${widget.invoice.invoiceNumber}',
              style: AppTypography.telemetrySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const Divider(height: 24),
            Text(
              'SELECT PAYMENT CHANNEL',
              style: AppTypography.labelSmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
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
                  color: isDark
                      ? AppColors.backgroundDark
                      : AppColors.backgroundLight,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color:
                        isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.qr_code_scanner,
                        size: 80, color: AppColors.graphitePrimary),
                    const SizedBox(height: 8),
                    Text(
                      'Scan dynamic QR with your e-wallet or banking app',
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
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
              label: Text(
                  'CONFIRM PAYMENT (${widget.invoice.formattedOutstanding})'),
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
                  : (isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight),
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
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTypography.telemetrySmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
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
