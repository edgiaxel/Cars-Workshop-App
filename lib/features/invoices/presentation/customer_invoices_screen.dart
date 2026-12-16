import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/customers/data/customer_portal_repository.dart';
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';
import 'package:pitmate/features/invoices/data/repositories/invoice_repository.dart';
import 'package:pitmate/features/invoices/presentation/widgets/customer_invoice_cards.dart';
import 'package:pitmate/features/invoices/presentation/widgets/customer_payment_sheet.dart';
import 'package:pitmate/features/invoices/presentation/widgets/invoice_export_preview_dialog.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Customer Invoices & Payment Portal screen (Route: [RoutePaths.customerInvoices]).
///
/// Loads invoices via [IInvoiceRepository], displays [CustomerOutstandingDueBanner]
/// and [CustomerInvoiceCard] tabs, and opens [CustomerPaymentSheet] or [InvoiceExportPreviewDialog].
class CustomerInvoicesScreen extends ConsumerStatefulWidget {
  const CustomerInvoicesScreen({
    super.key,
    this.initialInvoices,
    this.repository,
    this.customerId,
    this.initialWorkshopSettings,
    this.initialTemplateNamesByOrderId,
  });

  final List<InvoiceModel>? initialInvoices;
  final IInvoiceRepository? repository;
  final String? customerId;
  final WorkshopSettingsModel? initialWorkshopSettings;
  final Map<String, String>? initialTemplateNamesByOrderId;

  @override
  ConsumerState<CustomerInvoicesScreen> createState() => _CustomerInvoicesScreenState();
}

class _CustomerInvoicesScreenState extends ConsumerState<CustomerInvoicesScreen>
    with SingleTickerProviderStateMixin {
  final _portalRepo = const CustomerPortalRepository();
  late TabController _tabController;

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  List<InvoiceModel> _invoices = [];
  Map<String, String> _templateNamesByOrderId = {};
  WorkshopSettingsModel _workshopSettings = const WorkshopSettingsModel();
  String? _customerRecordId;
  String? _customerName;

  IInvoiceRepository get _repo => widget.repository ?? ref.read(invoiceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    _templateNamesByOrderId = Map<String, String>.from(
      widget.initialTemplateNamesByOrderId ?? const {},
    );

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
      success: (settings) => setState(() => _workshopSettings = settings),
      failure: (_) {},
    );
  }

  Future<void> _loadCustomerInvoices({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final client = CustomerPortalRepository.tryGetClient();
    try {
      if (_customerRecordId == null && client != null) {
        final identity = await _portalRepo.resolveCurrentCustomer(client, ensureRecord: false);
        if (identity != null) {
          _customerRecordId = identity.id;
          _customerName = identity.fullName ?? _customerName;
        }
      }
    } catch (_) {}

    final result = await _repo.fetchInvoices(customerId: _customerRecordId);
    if (!mounted) return;

    final loaded = result.dataOrNull;
    final templateLookup = Map<String, String>.from(
      widget.initialTemplateNamesByOrderId ?? const {},
    );
    if (loaded != null && client != null && loaded.isNotEmpty) {
      final orderIds = loaded
          .map((inv) => inv.serviceOrderId)
          .where((id) => id.isNotEmpty && !templateLookup.containsKey(id))
          .toSet()
          .toList();
      final fetchedNames = await _portalRepo.fetchTemplateNamesByOrderIds(client, orderIds);
      templateLookup.addAll(fetchedNames);
    }

    if (!mounted) return;
    result.when(
      success: (data) {
        setState(() {
          _invoices = data;
          _templateNamesByOrderId = templateLookup;
          _isLoading = false;
        });
      },
      failure: (exception) {
        if (silent) return;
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

  List<InvoiceModel> get _dueInvoices =>
      _invoices.where((inv) => !inv.isPaid && inv.status != InvoiceStatus.cancelled).toList();

  List<InvoiceModel> get _paidInvoices => _invoices.where((inv) => inv.isPaid).toList();

  int get _totalOutstandingDueCents =>
      _dueInvoices.fold(0, (sum, inv) => sum + inv.outstandingBalanceCents);

  double get _headerTaxPercent =>
      _invoices.isNotEmpty ? _invoices.first.taxPercent : _workshopSettings.taxPercent;

  @override
  Widget build(BuildContext context) {
    // Auto-refresh quietly when a realtime workshop billing event arrives.
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) {
          _loadWorkshopSettings();
          _loadCustomerInvoices(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : (_customerName ?? 'User');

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
            CustomerInvoicesHeader(taxPercent: _headerTaxPercent),
            const SizedBox(height: AppSpacing.space24),
            CustomerOutstandingDueBanner(
              totalOutstandingDueCents: _totalOutstandingDueCents,
              dueCount: _dueInvoices.length,
              onPayOnline: _dueInvoices.isNotEmpty
                  ? () => _openCustomerPaymentSheet(_dueInvoices.first)
                  : null,
            ),
            const SizedBox(height: AppSpacing.space24),
            if (_errorMessage != null) ...[
              _buildStatusBanner(
                message: _errorMessage!,
                color: AppColors.danger,
                icon: Icons.error_outline,
                onDismiss: () => setState(() => _errorMessage = null),
              ),
              const SizedBox(height: AppSpacing.space12),
            ],
            if (_successMessage != null) ...[
              _buildStatusBanner(
                message: _successMessage!,
                color: AppColors.success,
                icon: Icons.check_circle_outline,
                onDismiss: () => setState(() => _successMessage = null),
              ),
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
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
            const SizedBox(height: AppSpacing.space12),
            Text(
              _tabController.index == 0 ? 'NO PENDING INVOICES' : 'NO SETTLED INVOICES YET',
              style: AppTypography.headlineSmall(
                color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space4),
            Text(
              _tabController.index == 0
                  ? 'All services have been paid and settled. Thank you for choosing PitMate!'
                  : 'Completed tax invoices will appear here once service orders are finalized.',
              style: AppTypography.bodySmall(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
      itemBuilder: (_, index) {
        final invoice = list[index];
        return CustomerInvoiceCard(
          invoice: invoice,
          templateName: _templateNamesByOrderId[invoice.serviceOrderId],
          onExport: () => _openInvoiceExportDialog(invoice),
          onPayOnline: () => _openCustomerPaymentSheet(invoice),
        );
      },
    );
  }

  Widget _buildStatusBanner({
    required String message,
    required Color color,
    required IconData icon,
    required VoidCallback onDismiss,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: AppSpacing.space8),
          Expanded(child: Text(message, style: AppTypography.bodySmall(color: color))),
          IconButton(
            icon: Icon(Icons.close, size: 16, color: color),
            onPressed: onDismiss,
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
      builder: (ctx) => CustomerPaymentSheet(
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
            success: (_) async {
              setState(() => _successMessage = 'Payment completed! Invoice is settled in full.');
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
              if (updated.isPaid) _tabController.animateTo(1);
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
      ),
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
