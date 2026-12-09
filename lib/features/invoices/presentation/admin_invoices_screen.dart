import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';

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

/// Workshop Admin Invoices & Financial Settlement Screen (F-015).
/// Features:
/// - Real Supabase queries and RPC mutations.
/// - Filter tabs (All, Issued/Unpaid, Paid).
/// - Dynamic PPN tax rate & workshop branding settings via `update_workshop_settings`.
/// - Live editable PPN tax rate in invoice generation dialog with real-time total preview.
/// - Printable PNG/JPG/PDF export preview on all non-cancelled invoices.
/// - Payment settlement modal with cash change calculator and QRIS/Card/Bank channels.
class AdminInvoicesScreen extends ConsumerStatefulWidget {
  const AdminInvoicesScreen({
    super.key,
    this.initialInvoices,
    this.repository,
    this.initialWorkshopSettings,
  });

  final List<InvoiceModel>? initialInvoices;
  final IInvoiceRepository? repository;
  final WorkshopSettingsModel? initialWorkshopSettings;

  @override
  ConsumerState<AdminInvoicesScreen> createState() => _AdminInvoicesScreenState();
}

class _AdminInvoicesScreenState extends ConsumerState<AdminInvoicesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  List<InvoiceModel> _invoices = [];
  WorkshopSettingsModel _workshopSettings = const WorkshopSettingsModel();
  String _searchQuery = '';

  IInvoiceRepository get _repo =>
      widget.repository ?? ref.read(invoiceRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    if (widget.initialWorkshopSettings != null) {
      _workshopSettings = widget.initialWorkshopSettings!;
    } else if (widget.repository != null || widget.initialInvoices == null) {
      _loadWorkshopSettings();
    }

    if (widget.initialInvoices != null && widget.initialInvoices!.isNotEmpty) {
      _invoices = List.from(widget.initialInvoices!);
    } else {
      _loadInvoices();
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
      failure: (_) {
        // Keep current/default settings cleanly if offline or uninitialized.
      },
    );
  }

  Future<void> _loadInvoices({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final result = await _repo.fetchInvoices();
    if (!mounted) return;

    result.when(
      success: (data) {
        setState(() {
          _invoices = data;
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

  Future<void> _refreshAll({bool silent = false}) async {
    await Future.wait([
      _loadWorkshopSettings(),
      _loadInvoices(silent: silent),
    ]);
  }

  List<InvoiceModel> get _filteredInvoices {
    final query = _searchQuery.trim().toLowerCase();
    List<InvoiceModel> list = _invoices;

    if (_tabController.index == 1) {
      list = list
          .where((inv) => !inv.isPaid && inv.status != InvoiceStatus.cancelled)
          .toList();
    } else if (_tabController.index == 2) {
      list = list.where((inv) => inv.isPaid).toList();
    }

    if (query.isNotEmpty) {
      list = list.where((inv) {
        final number = inv.invoiceNumber.toLowerCase();
        final cust = (inv.customerName ?? '').toLowerCase();
        final plate = (inv.vehiclePlate ?? '').toLowerCase();
        final order = (inv.orderNumber ?? '').toLowerCase();
        return number.contains(query) ||
            cust.contains(query) ||
            plate.contains(query) ||
            order.contains(query);
      }).toList();
    }

    return list;
  }

  int get _totalSettledRevenueCents => _invoices.fold(
      0, (sum, inv) => sum + (inv.amountPaidCents > 0 ? inv.amountPaidCents : 0));

  int get _totalOutstandingCents => _invoices.fold(
      0,
      (sum, inv) =>
          sum +
          (inv.outstandingBalanceCents > 0 ? inv.outstandingBalanceCents : 0));

  int get _totalTaxCollectedCents => _invoices.fold(
      0, (sum, inv) => sum + (inv.isPaid ? inv.taxAmountCents : 0));

  int get _unpaidInvoicesCount => _invoices
      .where((inv) => !inv.isPaid && inv.status != InvoiceStatus.cancelled)
      .length;

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _refreshAll(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Admin',
      userName: userName,
      userSubtitle: 'Finance & Operations',
      currentIndex: 9,
      navItems: RoleNavigation.adminNavItems,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        index,
        currentIndex: 9,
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
          onPressed: _refreshAll,
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.space16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildScreenHeader(isDark),
            const SizedBox(height: AppSpacing.space24),
            _buildMetricsOverview(isDark),
            const SizedBox(height: AppSpacing.space24),
            if (_errorMessage != null) ...[
              _buildErrorBanner(isDark),
              const SizedBox(height: AppSpacing.space12),
            ],
            if (_successMessage != null) ...[
              _buildSuccessBanner(isDark),
              const SizedBox(height: AppSpacing.space12),
            ],
            _buildFilterAndSearchControls(isDark),
            const SizedBox(height: AppSpacing.space12),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: AppColors.accentRed),
                ),
              )
            else if (_filteredInvoices.isEmpty)
              _buildEmptyState(isDark)
            else
              _buildInvoicesList(isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildScreenHeader(bool isDark) {
    final taxLabel = formatTaxPercent(_workshopSettings.taxPercent);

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
                  onPressed: _openWorkshopSettingsDialog,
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
                  onPressed: _openGenerateInvoiceDialog,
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

  Widget _buildMetricsOverview(bool isDark) {
    final taxLabel = formatTaxPercent(_workshopSettings.taxPercent);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 750;
        final children = [
          _buildMetricCard(
            title: 'SETTLED REVENUE',
            value: CurrencyFormatter.formatIdr(_totalSettledRevenueCents),
            subtitle: 'Realized workshop turnover',
            icon: Icons.payments,
            accentColor: AppColors.success,
            isDark: isDark,
          ),
          _buildMetricCard(
            title: 'OUTSTANDING BALANCE',
            value: CurrencyFormatter.formatIdr(_totalOutstandingCents),
            subtitle: '$_unpaidInvoicesCount pending settlement',
            icon: Icons.pending_actions,
            accentColor: AppColors.warning,
            isDark: isDark,
          ),
          _buildMetricCard(
            title: '$taxLabel% PPN TAX COLLECTED',
            value: CurrencyFormatter.formatIdr(_totalTaxCollectedCents),
            subtitle: 'Compliant tax withholdings',
            icon: Icons.account_balance,
            accentColor: AppColors.info,
            isDark: isDark,
          ),
          _buildMetricCard(
            title: 'TOTAL INVOICES',
            value: '${_invoices.length}',
            subtitle:
                '${_invoices.where((i) => i.isPaid).length} settled / ${_invoices.length}',
            icon: Icons.receipt_long,
            accentColor:
                isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
            isDark: isDark,
          ),
        ];

        if (isMobile) {
          return Column(
            children: children
                .map((child) => Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.space8),
                      child: child,
                    ))
                .toList(),
          );
        }

        return Row(
          children: children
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

  Widget _buildMetricCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required bool isDark,
  }) {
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

  Widget _buildFilterAndSearchControls(bool isDark) {
    final tabBar = TabBar(
      controller: _tabController,
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      indicatorColor: AppColors.accentRed,
      labelColor: AppColors.accentRed,
      unselectedLabelColor:
          isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
      labelStyle: AppTypography.labelMedium(fontWeight: FontWeight.bold),
      tabs: [
        Tab(text: 'ALL INVOICES (${_invoices.length})'),
        Tab(text: 'ISSUED & UNPAID ($_unpaidInvoicesCount)'),
        Tab(
          text: 'PAID & SETTLED (${_invoices.where((i) => i.isPaid).length})',
        ),
      ],
    );

    final searchField = SizedBox(
      height: 44,
      child: TextField(
        key: const Key('input_search_invoices'),
        onChanged: (val) => setState(() => _searchQuery = val),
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

  Widget _buildInvoicesList(bool isDark) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _filteredInvoices.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.space12),
      itemBuilder: (context, index) {
        final invoice = _filteredInvoices[index];
        return _buildInvoiceCard(invoice, isDark, index);
      },
    );
  }

  Widget _buildInvoiceCard(InvoiceModel invoice, bool isDark, int index) {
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
                  _buildFinancialPill('LABOR', invoice.formattedLabor, isDark),
                  _buildFinancialPill('PARTS', invoice.formattedParts, isDark),
                  _buildFinancialPill(taxLabel, invoice.formattedTax, isDark),
                  if (invoice.discountCents > 0)
                    _buildFinancialPill(
                      'DISCOUNT',
                      '-${invoice.formattedDiscount}',
                      isDark,
                      textColor: AppColors.success,
                    ),
                  if (invoice.depositAppliedCents > 0)
                    _buildFinancialPill(
                      'DEPOSIT',
                      '-${invoice.formattedDeposit}',
                      isDark,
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
                  onPressed: () => _openBreakdownModal(invoice),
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
                    onPressed: () => _openInvoiceExportDialog(invoice),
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
                    onPressed: () => _openPaymentModal(invoice),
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

  Widget _buildFinancialPill(String label, String value, bool isDark,
      {Color? textColor}) {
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

  Widget _buildEmptyState(bool isDark) {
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

  void _openBreakdownModal(InvoiceModel invoice) async {
    List<InvoiceItemModel> items = invoice.items;
    if (items.isEmpty) {
      final itemsResult = await _repo.fetchInvoiceItems(invoice.id);
      if (itemsResult.isSuccess && mounted) {
        items = itemsResult.dataOrNull ?? [];
      }
    }

    if (!mounted) return;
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
                    ...items.map((item) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? AppColors.backgroundDark
                              : AppColors.backgroundLight,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark
                                ? AppColors.borderDark
                                : AppColors.borderLight,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: item.itemType == InvoiceItemType.labor
                                    ? AppColors.info.withValues(alpha: 0.2)
                                    : AppColors.accentRed
                                        .withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                item.itemType.displayName.toUpperCase(),
                                style: AppTypography.labelSmall(
                                  fontWeight: FontWeight.bold,
                                  color: item.itemType == InvoiceItemType.labor
                                      ? AppColors.info
                                      : AppColors.accentRed,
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
                    }),
                  const SizedBox(height: AppSpacing.space12),
                  PitCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _buildRecapRow(
                            'Labor Subtotal', invoice.formattedLabor, isDark),
                        _buildRecapRow(
                            'Parts Subtotal', invoice.formattedParts, isDark),
                        if (invoice.discountCents > 0)
                          _buildRecapRow('Discount Applied',
                              '-${invoice.formattedDiscount}', isDark,
                              textColor: AppColors.success),
                        _buildRecapRow('Taxable Subtotal',
                            invoice.formattedTaxableSubtotal, isDark),
                        _buildRecapRow(
                            'PPN ($taxLabel%)', invoice.formattedTax, isDark),
                        if (invoice.depositAppliedCents > 0)
                          _buildRecapRow('Deposit Credited',
                              '-${invoice.formattedDeposit}', isDark),
                        if (invoice.insuranceCoverageCents > 0)
                          _buildRecapRow('Insurance Coverage',
                              '-${invoice.formattedInsurance}', isDark),
                        const Divider(),
                        _buildRecapRow(
                            'Total Invoice', invoice.formattedTotal, isDark,
                            isBold: true),
                        _buildRecapRow(
                            'Total Paid', invoice.formattedAmountPaid, isDark,
                            textColor: AppColors.success),
                        _buildRecapRow('Outstanding Balance',
                            invoice.formattedOutstanding, isDark,
                            textColor: invoice.outstandingBalanceCents > 0
                                ? AppColors.danger
                                : AppColors.success,
                            isBold: true),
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

  Widget _buildRecapRow(String title, String amount, bool isDark,
      {bool isBold = false, Color? textColor}) {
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
            style: isBold
                ? AppTypography.telemetrySmall(
                    fontWeight: FontWeight.bold,
                    color: textColor ??
                        (isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.graphitePrimary),
                  )
                : AppTypography.telemetrySmall(
                    fontWeight: FontWeight.w600,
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

  void _openPaymentModal(InvoiceModel invoice) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _PaymentSettlementDialog(
        invoice: invoice,
        onPaymentRecorded:
            (amountCents, method, refNumber, cashTendered, change) async {
          Navigator.pop(ctx);
          setState(() => _isLoading = true);

          final result = await _repo.recordPayment(
            invoiceId: invoice.id,
            amountCents: amountCents,
            paymentMethod: method,
            referenceNumber: refNumber,
            cashTenderedCents: cashTendered,
            changeCents: change,
          );

          if (!mounted) return;
          result.when(
            success: (paymentId) async {
              setState(() {
                _successMessage = 'Payment settled successfully ($paymentId).';
              });
              await _loadInvoices();
              final updated = _invoices.firstWhere(
                (inv) => inv.id == invoice.id,
                orElse: () => invoice.copyWith(
                  status: InvoiceStatus.paid,
                  amountPaidCents: invoice.totalAmountCents,
                  outstandingBalanceCents: 0,
                ),
              );
              if (mounted) _openInvoiceExportDialog(updated);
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

  void _openWorkshopSettingsDialog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _repo.fetchWorkshopSettings();
    if (!mounted) return;

    setState(() => _isLoading = false);
    result.when(
      success: (settings) {
        _workshopSettings = settings;
      },
      failure: (err) {
        _errorMessage = err.message;
      },
    );

    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _TaxAndWorkshopSettingsDialog(
        initialSettings: _workshopSettings,
        onSave: ({
          required double taxPercent,
          required String workshopName,
          required String workshopAddress,
          required String workshopPhone,
          required String warrantyNotes,
          required String footerNote,
        }) async {
          final saveResult = await _repo.updateWorkshopSettings(
            taxPercent: taxPercent,
            workshopName: workshopName,
            workshopAddress: workshopAddress,
            workshopPhone: workshopPhone,
            warrantyNotes: warrantyNotes,
            footerNote: footerNote,
          );
          if (!mounted) return saveResult.exceptionOrNull?.message;

          return saveResult.when(
            success: (saved) async {
              setState(() {
                _workshopSettings = saved;
                _successMessage =
                    'Workshop & PPN tax settings updated (${formatTaxPercent(saved.taxPercent)}% PPN).';
                _errorMessage = null;
              });
              await _loadWorkshopSettings();
              return null;
            },
            failure: (exception) => exception.message,
          );
        },
      ),
    );
  }

  void _openGenerateInvoiceDialog() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final eligibleOrdersFuture = _repo.fetchEligibleServiceOrdersForInvoice();
    final settingsFuture = _repo.fetchWorkshopSettings();

    final eligibleOrdersResult = await eligibleOrdersFuture;
    final settingsResult = await settingsFuture;

    if (!mounted) return;

    settingsResult.when(
      success: (settings) {
        _workshopSettings = settings;
      },
      failure: (_) {},
    );

    setState(() => _isLoading = false);

    if (eligibleOrdersResult.isFailure) {
      setState(() {
        _errorMessage = eligibleOrdersResult.exceptionOrNull?.message;
      });
    }
    final eligibleOrders = eligibleOrdersResult.dataOrNull ?? [];

    showDialog<void>(
      context: context,
      builder: (ctx) => _GenerateInvoiceDialog(
        eligibleOrders: eligibleOrders,
        initialTaxPercent: _workshopSettings.taxPercent,
        onGenerate: (
          serviceOrderId,
          resolvedTaxPercent,
          discountCents,
          discountReason,
          depositCents,
          insuranceCents,
        ) async {
          Navigator.pop(ctx);
          setState(() => _isLoading = true);

          final res = await _repo.generateInvoice(
            serviceOrderId: serviceOrderId,
            taxPercent: resolvedTaxPercent,
            discountCents: discountCents,
            discountReason: discountReason,
            depositCents: depositCents,
            insuranceCents: insuranceCents,
          );

          if (!mounted) return;
          res.when(
            success: (invoiceId) {
              setState(() {
                _successMessage = 'Invoice generated successfully ($invoiceId).';
              });
              _loadInvoices();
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
}

/// Dialog allowing Admin to configure global PPN tax rate and printable invoice workshop details.
class _TaxAndWorkshopSettingsDialog extends StatefulWidget {
  const _TaxAndWorkshopSettingsDialog({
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
  State<_TaxAndWorkshopSettingsDialog> createState() =>
      _TaxAndWorkshopSettingsDialogState();
}

class _TaxAndWorkshopSettingsDialogState
    extends State<_TaxAndWorkshopSettingsDialog> {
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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

/// Modal dialog for recording invoice payment with multi-channel and cash change calculator.
class _PaymentSettlementDialog extends StatefulWidget {
  const _PaymentSettlementDialog({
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
  State<_PaymentSettlementDialog> createState() =>
      _PaymentSettlementDialogState();
}

class _PaymentSettlementDialogState extends State<_PaymentSettlementDialog> {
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
                              color: isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.graphitePrimary,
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
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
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
                  style: AppTypography.labelSmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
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
                        color: isSelected
                            ? AppColors.accentRed
                            : (isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.graphitePrimary),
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
                  style: AppTypography.labelSmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: AppSpacing.space4),
                TextField(
                  key: const Key('input_payment_amount'),
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: _onAmountChanged,
                  style: AppTypography.telemetryMedium(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  TextField(
                    key: const Key('input_cash_tendered'),
                    controller: _cashTenderedController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    onChanged: _onCashTenderedChanged,
                    style: AppTypography.telemetryMedium(
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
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
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.space4),
                  TextField(
                    key: const Key('input_payment_reference'),
                    controller: _refController,
                    style: AppTypography.telemetrySmall(
                      color: isDark
                          ? AppColors.textPrimaryDark
                          : AppColors.graphitePrimary,
                    ),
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
class _GenerateInvoiceDialog extends StatefulWidget {
  const _GenerateInvoiceDialog({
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
  State<_GenerateInvoiceDialog> createState() => _GenerateInvoiceDialogState();
}

class _GenerateInvoiceDialogState extends State<_GenerateInvoiceDialog> {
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
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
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
            color: isDark
                ? AppColors.textPrimaryDark
                : AppColors.graphitePrimary,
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

    final discountFieldColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DISCOUNT (IDR)',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: const Key('input_invoice_discount'),
          controller: _discountController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (val) {
            final idr = int.tryParse(val) ?? 0;
            setState(() => _discountCents = CurrencyFormatter.idrToCents(idr));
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

    final depositFieldColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DEPOSIT CREDITED (IDR)',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: const Key('input_invoice_deposit'),
          controller: _depositController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (val) {
            final idr = int.tryParse(val) ?? 0;
            setState(() => _depositCents = CurrencyFormatter.idrToCents(idr));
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

    final insuranceFieldColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'INSURANCE (IDR)',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textSecondaryDark
                : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: const Key('input_invoice_insurance'),
          controller: _insuranceController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (val) {
            final idr = int.tryParse(val) ?? 0;
            setState(
                () => _insuranceCents = CurrencyFormatter.idrToCents(idr));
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
                        style: AppTypography.headlineSmall(
                          color: isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.graphitePrimary,
                        ),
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
                  style: AppTypography.labelSmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 400) {
                      return Column(
                        children: [
                          taxFieldColumn,
                          const SizedBox(height: AppSpacing.space12),
                          discountFieldColumn,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: taxFieldColumn),
                        const SizedBox(width: AppSpacing.space12),
                        Expanded(child: discountFieldColumn),
                      ],
                    );
                  },
                ),
                const SizedBox(height: AppSpacing.space12),
                if (_discountCents > 0) ...[
                  Text(
                    'DISCOUNT REASON (AUDIT)',
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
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
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 400) {
                      return Column(
                        children: [
                          depositFieldColumn,
                          const SizedBox(height: AppSpacing.space12),
                          insuranceFieldColumn,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: depositFieldColumn),
                        const SizedBox(width: AppSpacing.space12),
                        Expanded(child: insuranceFieldColumn),
                      ],
                    );
                  },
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
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _buildEstimateRow(
                        'Labor & Parts Subtotal',
                        CurrencyFormatter.formatIdr(
                            subtotals.laborCents + subtotals.partsCents),
                        isDark,
                      ),
                      if (_discountCents > 0)
                        _buildEstimateRow(
                          'Discount',
                          '-${CurrencyFormatter.formatIdr(_discountCents)}',
                          isDark,
                        ),
                      _buildEstimateRow(
                        'Taxable Subtotal',
                        CurrencyFormatter.formatIdr(taxableCents),
                        isDark,
                      ),
                      _buildEstimateRow(
                        'PPN ($taxLabel%)',
                        CurrencyFormatter.formatIdr(estimatedTaxCents),
                        isDark,
                      ),
                      if (_insuranceCents > 0)
                        _buildEstimateRow(
                          'Insurance Deduction',
                          '-${CurrencyFormatter.formatIdr(_insuranceCents)}',
                          isDark,
                        ),
                      const Divider(height: 14),
                      _buildEstimateRow(
                        'Estimated Grand Total',
                        CurrencyFormatter.formatIdr(estimatedGrandTotalCents),
                        isDark,
                        isBold: true,
                      ),
                      if (_depositCents > 0)
                        _buildEstimateRow(
                          'Balance After Deposit',
                          CurrencyFormatter.formatIdr(estimatedRemainingCents),
                          isDark,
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

  Widget _buildEstimateRow(
    String label,
    String value,
    bool isDark, {
    bool isBold = false,
  }) {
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
