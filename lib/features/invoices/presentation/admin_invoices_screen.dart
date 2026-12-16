import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';

import '../../../../app/router/route_paths.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../shared/navigation/role_navigation.dart';
import '../../../../shared/widgets/responsive_role_scaffold.dart';
import '../data/models/invoice_export_payload.dart';
import '../data/models/invoice_model.dart';
import '../data/repositories/invoice_repository.dart';
import 'widgets/admin_invoice_cards.dart';
import 'widgets/admin_invoice_dialogs.dart';
import 'widgets/invoice_export_preview_dialog.dart';

/// Workshop Admin Invoices & Financial Settlement screen (F-015).
///
/// Data flow:
/// - Loads invoices and workshop PPN settings from [IInvoiceRepository].
/// - Refreshes silently on Supabase realtime notifications via [notificationsNotifierProvider].
/// - Mutations (`recordPayment`, `updateWorkshopSettings`, `generateInvoice`) update Supabase
///   and reload invoices in memory using integer cents via [InvoiceModel].
///
/// UI layout blocks live in:
/// - [admin_invoice_cards.dart]: KPI metrics, filter/search card, invoice cards, breakdown sheet.
/// - [admin_invoice_dialogs.dart]: settings, payment settlement, and invoice generator modals.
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
  ConsumerState<AdminInvoicesScreen> createState() =>
      _AdminInvoicesScreenState();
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
        setState(() => _workshopSettings = settings);
      },
      failure: (_) {},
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

    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final filtered = _filteredInvoices;

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Admin',
      userName: userName,
      userSubtitle: 'Finance & Operations',
      currentIndex: 10,
      navItems: RoleNavigation.adminNavItems,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        index,
        currentIndex: 10,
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
            AdminInvoicesHeaderCard(
              taxPercent: _workshopSettings.taxPercent,
              onOpenSettings: _openWorkshopSettingsDialog,
              onOpenGenerate: _openGenerateInvoiceDialog,
            ),
            const SizedBox(height: AppSpacing.space24),
            AdminInvoicesMetricsOverview(
              settledRevenueCents: _totalSettledRevenueCents,
              outstandingCents: _totalOutstandingCents,
              taxCollectedCents: _totalTaxCollectedCents,
              totalInvoices: _invoices.length,
              paidInvoicesCount: _invoices.where((i) => i.isPaid).length,
              unpaidInvoicesCount: _unpaidInvoicesCount,
              taxPercent: _workshopSettings.taxPercent,
            ),
            const SizedBox(height: AppSpacing.space24),
            if (_errorMessage != null) ...[
              AdminInvoicesFeedbackBanner(
                message: _errorMessage!,
                isError: true,
                onDismiss: () => setState(() => _errorMessage = null),
              ),
              const SizedBox(height: AppSpacing.space12),
            ],
            if (_successMessage != null) ...[
              AdminInvoicesFeedbackBanner(
                message: _successMessage!,
                isError: false,
                onDismiss: () => setState(() => _successMessage = null),
              ),
              const SizedBox(height: AppSpacing.space12),
            ],
            AdminInvoicesFilterCard(
              tabController: _tabController,
              totalCount: _invoices.length,
              unpaidCount: _unpaidInvoicesCount,
              paidCount: _invoices.where((i) => i.isPaid).length,
              onSearchChanged: (val) => setState(() => _searchQuery = val),
            ),
            const SizedBox(height: AppSpacing.space12),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(40),
                  child: CircularProgressIndicator(color: AppColors.accentRed),
                ),
              )
            else if (filtered.isEmpty)
              const AdminInvoicesEmptyCard()
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.space12),
                itemBuilder: (context, index) {
                  final invoice = filtered[index];
                  return AdminInvoiceCard(
                    invoice: invoice,
                    onOpenBreakdown: () => _openBreakdownModal(invoice),
                    onOpenExport: () => _openInvoiceExportDialog(invoice),
                    onOpenPayment: () => _openPaymentModal(invoice),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openBreakdownModal(InvoiceModel invoice) async {
    List<InvoiceItemModel> items = invoice.items;
    if (items.isEmpty) {
      final itemsResult = await _repo.fetchInvoiceItems(invoice.id);
      if (itemsResult.isSuccess && mounted) {
        items = itemsResult.dataOrNull ?? [];
      }
    }

    if (!mounted) return;
    showInvoiceBreakdownSheet(
      context: context,
      invoice: invoice,
      items: items,
    );
  }

  void _openPaymentModal(InvoiceModel invoice) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PaymentSettlementDialog(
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

  Future<void> _openWorkshopSettingsDialog() async {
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
      builder: (ctx) => TaxAndWorkshopSettingsDialog(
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

  Future<void> _openGenerateInvoiceDialog() async {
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
      builder: (ctx) => GenerateInvoiceDialog(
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
