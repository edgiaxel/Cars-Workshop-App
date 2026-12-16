import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/quality_control/presentation/widgets/admin_qc_cards.dart';
import 'package:pitmate/features/quality_control/presentation/widgets/admin_qc_dialogs.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

import '../data/models/qc_inspection_model.dart';
import '../data/repositories/qc_repository.dart';

/// Admin Quality Control & Final Sign-Off Screen.
///
/// Data flow: `_loadData` fetches orders awaiting QC (`qc_pending`) and loads
/// the active QC checklist session via `IQcRepository`. Checklist state stays in
/// `_itemPassStatus` and `_itemNoteControllers` until the admin passes QC or
/// returns the vehicle to repair using widgets in `admin_qc_cards.dart`.
class AdminQcScreen extends ConsumerStatefulWidget {
  const AdminQcScreen({
    super.key,
    this.serviceOrderId,
    this.qcInspectionId,
    this.repository,
    this.templateRepository,
  });

  final String? serviceOrderId;
  final String? qcInspectionId;
  final IQcRepository? repository;
  final IServiceTemplateRepository? templateRepository;

  @override
  ConsumerState<AdminQcScreen> createState() => _AdminQcScreenState();
}

class _AdminQcScreenState extends ConsumerState<AdminQcScreen> {
  late final IQcRepository _repository;
  late final IServiceTemplateRepository _templateRepository;

  bool _isLoading = true;
  bool _isActionInProgress = false;
  String? _errorMessage;

  List<ServiceOrderModel> _pendingOrders = [];
  ServiceOrderModel? _selectedOrder;
  QcInspectionModel? _activeInspection;
  String? _resolvedTemplateName;

  final Map<String, bool> _itemPassStatus = {};
  final Map<String, TextEditingController> _itemNoteControllers = {};
  final TextEditingController _generalNotesController = TextEditingController();

  static const List<String> _canonicalCategories = [
    'Mechanical',
    'Fluids',
    'Electrical',
    'Safety',
    'Cosmetics',
  ];

  bool get _isQcFinalized =>
      _activeInspection != null &&
      (_activeInspection!.status == QcStatus.passed ||
          _activeInspection!.status == QcStatus.failed);

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ref.read(qcRepositoryProvider);
    _templateRepository = widget.templateRepository ??
        ref.read(serviceTemplateRepositoryProvider);
    _loadData();
  }

  @override
  void dispose() {
    _generalNotesController.dispose();
    for (final controller in _itemNoteControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadData({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final ordersResult = await _repository.fetchQcPendingOrders();
      if (!mounted) return;

      if (ordersResult.isFailure) {
        if (silent) return;
        setState(() {
          _errorMessage = ordersResult.exceptionOrNull?.message ??
              'Failed to load QC pending orders';
          _isLoading = false;
        });
        return;
      }

      final orders = ordersResult.dataOrNull ?? [];
      _pendingOrders = orders;

      ServiceOrderModel? targetOrder;
      final preferredOrderId = widget.serviceOrderId ?? _selectedOrder?.id;
      if (preferredOrderId != null) {
        targetOrder = orders.where((o) => o.id == preferredOrderId).firstOrNull;
      }
      if (targetOrder == null && widget.qcInspectionId == null) {
        targetOrder = orders.firstOrNull;
      }
      _selectedOrder = targetOrder;

      if (targetOrder != null) {
        await _loadInspectionForOrder(targetOrder.id, preserveLocalEdits: silent);
      } else if (widget.qcInspectionId != null || widget.serviceOrderId != null) {
        await _loadInspectionForOrder(
          widget.serviceOrderId ?? '',
          preserveLocalEdits: silent,
        );
      } else {
        setState(() {
          _activeInspection = null;
          _resolvedTemplateName = null;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (silent) return;
      if (mounted) {
        setState(() {
          _errorMessage = 'An unexpected error occurred: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _loadInspectionForOrder(
    String orderId, {
    bool preserveLocalEdits = false,
  }) async {
    final inspResult = widget.qcInspectionId != null
        ? await _repository.fetchInspectionById(widget.qcInspectionId!)
        : await _repository.fetchActiveInspectionForOrder(orderId);

    if (!mounted) return;

    if (inspResult.isSuccess && inspResult.dataOrNull != null) {
      final loaded = inspResult.dataOrNull!;
      final sameInspection = _activeInspection?.id == loaded.id;
      _activeInspection = loaded;
      _selectedOrder ??= loaded.serviceOrder ??
          ServiceOrderModel(
            id: loaded.serviceOrderId,
            orderNumber: loaded.orderNumber ?? loaded.serviceOrderId,
            customerId: '',
            vehicleId: '',
            odometer: 0,
            customerComplaint: '',
            createdAt: loaded.createdAt,
            updatedAt: loaded.updatedAt,
            customerName: loaded.customerName,
            customerPhone: loaded.customerPhone,
            vehiclePlate: loaded.vehiclePlate,
            vehicleMake: loaded.vehicleMake,
            vehicleModel: loaded.vehicleModel,
          );
      _syncChecklistState(preserveExisting: preserveLocalEdits && sameInspection);
      await _resolveTemplateScope();
    } else {
      _activeInspection = null;
      _resolvedTemplateName = null;
    }

    if (mounted) setState(() => _isLoading = false);
  }

  Future<void> _resolveTemplateScope() async {
    final order = _selectedOrder ?? _activeInspection?.serviceOrder;
    final directName = order?.serviceTemplateName?.trim();
    if (directName != null && directName.isNotEmpty) {
      _resolvedTemplateName = directName;
      return;
    }

    final tplId = order?.serviceTemplateId;
    if (tplId == null || tplId.isEmpty) {
      _resolvedTemplateName = null;
      return;
    }

    final res = await _templateRepository.fetchTemplateById(tplId);
    if (!mounted) return;
    res.when(
      success: (tpl) {
        if (tpl != null) setState(() => _resolvedTemplateName = tpl.name);
      },
      failure: (_) {},
    );
  }

  void _syncChecklistState({bool preserveExisting = false}) {
    if (!preserveExisting) {
      _itemPassStatus.clear();
      for (final controller in _itemNoteControllers.values) {
        controller.dispose();
      }
      _itemNoteControllers.clear();
    }

    if (_activeInspection != null) {
      final currentIds = _activeInspection!.items.map((e) => e.id).toSet();
      if (preserveExisting) {
        final staleIds = _itemNoteControllers.keys
            .where((id) => !currentIds.contains(id))
            .toList();
        for (final staleId in staleIds) {
          _itemPassStatus.remove(staleId);
          _itemNoteControllers.remove(staleId)?.dispose();
        }
      }

      for (final item in _activeInspection!.items) {
        if (!preserveExisting || !_itemPassStatus.containsKey(item.id)) {
          _itemPassStatus[item.id] = item.isPassed;
        }
        if (!preserveExisting || !_itemNoteControllers.containsKey(item.id)) {
          _itemNoteControllers[item.id] = TextEditingController(
            text: item.notes ?? '',
          );
        }
      }
      if (!preserveExisting) {
        _generalNotesController.text = _activeInspection!.notes ?? '';
      }
    }
  }

  Future<void> _initializeInspectionSession() async {
    if (_selectedOrder == null) return;

    setState(() => _isActionInProgress = true);

    String inspectorId = '00000000-0000-0000-0000-000000000000';
    final authState = ref.read(authNotifierProvider);
    if (authState is AuthAuthenticated) {
      inspectorId = authState.userProfile.id;
    }

    final submitRes = await _repository.submitOrderForQc(
      serviceOrderId: _selectedOrder!.id,
      inspectorId: inspectorId,
    );

    if (!mounted) return;

    if (submitRes.isSuccess) {
      await _loadInspectionForOrder(_selectedOrder!.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Quality Control inspection session initialized.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            submitRes.exceptionOrNull?.message ??
                'Failed to initialize QC session',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }

    if (mounted) setState(() => _isActionInProgress = false);
  }

  List<QcChecklistItemModel> _buildUpdatedItemsList() {
    if (_activeInspection == null) return [];
    return _activeInspection!.items.map((item) {
      final isPassed = _itemPassStatus[item.id] ?? item.isPassed;
      final notes = _itemNoteControllers[item.id]?.text.trim();
      return item.copyWith(
        isPassed: isPassed,
        notes: notes?.isEmpty ?? true ? null : notes,
      );
    }).toList();
  }

  Future<void> _passQualityControl() async {
    if (_activeInspection == null || _isQcFinalized) return;

    final updatedItems = _buildUpdatedItemsList();
    final allPassed =
        updatedItems.isNotEmpty && updatedItems.every((i) => i.isPassed);

    if (!allPassed) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(ctx).brightness == Brightness.dark
              ? AppColors.surfaceDark
              : AppColors.surfaceLight,
          title: Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AppColors.warning,
                size: 26,
              ),
              const SizedBox(width: AppSpacing.space8),
              Text(
                'Incomplete Checklist Items',
                style: AppTypography.headlineSmall(),
              ),
            ],
          ),
          content: Text(
            'Some checklist items are currently not marked as passed. Are you sure you want to pass Quality Control and mark this service order as completed?',
            style: AppTypography.bodyMedium(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text('REVIEW ITEMS', style: AppTypography.labelMedium()),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'PROCEED & PASS',
                style: AppTypography.labelMedium(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      );

      if (proceed != true) return;
    }

    setState(() => _isActionInProgress = true);

    final result = await _repository.recordQcResult(
      qcInspectionId: _activeInspection!.id,
      status: QcStatus.passed,
      notes: _generalNotesController.text.trim().isEmpty
          ? null
          : _generalNotesController.text.trim(),
      items: updatedItems,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      final router = GoRouter.maybeOf(context);
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'QC PASSED: Service order ${_selectedOrder?.orderNumber ?? ''} marked as COMPLETED.',
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(
            label: 'GO TO INVOICES',
            textColor: Colors.white,
            onPressed: () => router?.go(RoutePaths.adminInvoices),
          ),
        ),
      );
      await _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.exceptionOrNull?.message ?? 'Failed to record QC result',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }

    if (mounted) setState(() => _isActionInProgress = false);
  }

  void _passAllChecklistItems() {
    if (_activeInspection == null || _isQcFinalized) return;
    setState(() {
      for (final item in _activeInspection!.items) {
        _itemPassStatus[item.id] = true;
      }
    });
  }

  String? get _templateScopeChipLabel {
    final name = (_resolvedTemplateName ??
            _selectedOrder?.serviceTemplateName ??
            _activeInspection?.serviceOrder?.serviceTemplateName ??
            '')
        .trim();
    if (name.isNotEmpty) return name;
    final mode = (_selectedOrder?.workflowMode ??
            _activeInspection?.serviceOrder?.workflowMode ??
            'scoped')
        .toLowerCase()
        .trim();
    if (mode == 'full') return 'Full 17-Point Scope';
    if (mode == 'custom') return 'Custom Checklist Scope';
    final tplId = _selectedOrder?.serviceTemplateId ??
        _activeInspection?.serviceOrder?.serviceTemplateId;
    if (tplId != null && tplId.isNotEmpty) return 'Template Scope';
    return null;
  }

  Future<void> _openAddCustomQcCheckDialog() async {
    if (_activeInspection == null || _isQcFinalized) return;

    final payload = await showDialog<({String category, String itemName})>(
      context: context,
      builder: (_) => AddCustomQcCheckDialog(
        categories: [..._canonicalCategories, 'Custom QC'],
      ),
    );
    if (payload == null || !mounted) return;

    setState(() => _isActionInProgress = true);
    final result = await _repository.addChecklistItem(
      qcInspectionId: _activeInspection!.id,
      category: payload.category,
      itemName: payload.itemName,
    );
    if (!mounted) return;

    result.when(
      success: (newItem) {
        setState(() {
          final currentItems = _activeInspection!.items;
          final alreadyIncluded = currentItems.any((i) => i.id == newItem.id);
          final nextItems =
              alreadyIncluded ? currentItems : [...currentItems, newItem];
          _activeInspection = _activeInspection!.copyWith(items: nextItems);
          _itemPassStatus[newItem.id] = newItem.isPassed;
          _itemNoteControllers.putIfAbsent(
            newItem.id,
            () => TextEditingController(text: newItem.notes ?? ''),
          );
          _isActionInProgress = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added QC check "${newItem.itemName}".'),
            backgroundColor: AppColors.success,
          ),
        );
      },
      failure: (err) {
        setState(() => _isActionInProgress = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to add QC check: ${err.message}'),
            backgroundColor: AppColors.danger,
          ),
        );
      },
    );
  }

  Future<void> _failAndReturnToRepair() async {
    if (_activeInspection == null || _isQcFinalized) return;

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const QcCorrectionDialog(),
    );

    if (reason == null || reason.isEmpty) return;

    setState(() => _isActionInProgress = true);

    final updatedItems = _buildUpdatedItemsList();
    await _repository.recordQcResult(
      qcInspectionId: _activeInspection!.id,
      status: QcStatus.failed,
      notes: _generalNotesController.text.trim().isEmpty
          ? null
          : _generalNotesController.text.trim(),
      failureReason: reason,
      items: updatedItems,
    );

    final returnRes = await _repository.returnToRepairFromQc(
      qcInspectionId: _activeInspection!.id,
      correctionNotes: reason,
    );

    if (!mounted) return;

    if (returnRes.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Order ${_selectedOrder?.orderNumber ?? ''} returned to repair bay with defect notes.',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
      await _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            returnRes.exceptionOrNull?.message ??
                'Failed to return order to repair',
          ),
          backgroundColor: AppColors.danger,
        ),
      );
    }

    if (mounted) setState(() => _isActionInProgress = false);
  }

  void _onSelectOrder(ServiceOrderModel order) {
    setState(() {
      _selectedOrder = order;
      _isLoading = true;
    });
    _loadInspectionForOrder(order.id);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _loadData(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final authState = ref.watch(authNotifierProvider);
    final userName =
        authState is AuthAuthenticated ? authState.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Quality Control',
      userSubtitle: 'Workshop Admin',
      userName: userName,
      currentIndex: 8,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        i,
        currentIndex: 8,
      ),
      navItems: RoleNavigation.adminNavItems,
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RoutePaths.adminWorkshopFloor);
        }
      },
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      telemetryNotice: _selectedOrder != null
          ? 'QC ACTIVE • ${_selectedOrder!.orderNumber}'
          : 'QC ACTIVE',
      actions: [
        if (_activeInspection != null &&
            MediaQuery.sizeOf(context).width >= 480)
          Padding(
            padding: const EdgeInsets.only(right: 4.0),
            child: Center(
              child: StatusBadge(
                label: _activeInspection!.status.displayName.toUpperCase(),
                type: _activeInspection!.status.isPassed
                    ? StatusBadgeType.success
                    : _activeInspection!.status.isFailed
                        ? StatusBadgeType.danger
                        : StatusBadgeType.inProgress,
              ),
            ),
          ),
        const NotificationBellButton(),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorView(textColor)
              : _buildMainContent(isDark, borderColor, textColor),
    );
  }

  Widget _buildErrorView(Color textColor) {
    return Center(
      child: Padding(
        padding: AppSpacing.p16,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.danger, size: 48),
            const SizedBox(height: AppSpacing.space12),
            Text(
              'Error Loading Quality Control',
              style: AppTypography.headlineSmall(color: textColor),
            ),
            const SizedBox(height: AppSpacing.space8),
            Text(
              _errorMessage ?? '',
              style: AppTypography.bodySmall(
                color: AppColors.textSecondaryLight,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.space12),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh),
              label: const Text('RETRY'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent(
    bool isDark,
    Color borderColor,
    Color textColor,
  ) {
    if (_pendingOrders.isEmpty && _activeInspection == null) {
      return Center(
        child: SingleChildScrollView(
          padding: AppSpacing.p16,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: PitCard(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.verified_outlined,
                    size: 64,
                    color: AppColors.success,
                  ),
                  const SizedBox(height: AppSpacing.space12),
                  Text(
                    'No Orders Awaiting Quality Control',
                    style: AppTypography.headlineSmall(color: textColor),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.space8),
                  Text(
                    'All completed vehicle service tasks have been verified, or no service orders are currently in qc_pending status.',
                    style: AppTypography.bodyMedium(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.space24),
                  ElevatedButton.icon(
                    onPressed: _loadData,
                    icon: const Icon(Icons.refresh),
                    label: const Text('REFRESH QUEUE'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_pendingOrders.isEmpty && _activeInspection != null) {
      return SingleChildScrollView(
        padding: AppSpacing.p16,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: _buildInspectionWorkspace(textColor),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= AppSpacing.mobileBreakpoint;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 320,
                child: QcPendingOrdersSidebar(
                  pendingOrders: _pendingOrders,
                  selectedOrderId: _selectedOrder?.id,
                  onSelectOrder: _onSelectOrder,
                ),
              ),
              Container(width: 1, color: borderColor),
              Expanded(
                child: SingleChildScrollView(
                  padding: AppSpacing.p16,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: _buildInspectionWorkspace(textColor),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        return SingleChildScrollView(
          padding: AppSpacing.p16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              QcPendingOrdersDropdown(
                pendingOrders: _pendingOrders,
                selectedOrderId: _selectedOrder?.id,
                onSelectOrder: _onSelectOrder,
              ),
              const SizedBox(height: AppSpacing.space12),
              _buildInspectionWorkspace(textColor),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInspectionWorkspace(Color textColor) {
    if (_selectedOrder == null) return const SizedBox.shrink();

    if (_activeInspection == null) {
      return QcNoActiveInspectionCard(
        orderNumber: _selectedOrder!.orderNumber,
        isActionInProgress: _isActionInProgress,
        onStartInspection: _initializeInspectionSession,
      );
    }

    final items = _activeInspection!.items;
    final totalCount = items.length;
    final passedCount = items.where((i) => _itemPassStatus[i.id] == true).length;
    final progressFraction = totalCount == 0 ? 0.0 : passedCount / totalCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isQcFinalized) ...[
          QcFinalizedBanner(
            inspection: _activeInspection!,
            onOpenInvoices: () =>
                GoRouter.maybeOf(context)?.go(RoutePaths.adminInvoices),
            onOpenHandover: () =>
                GoRouter.maybeOf(context)?.go(RoutePaths.adminHandover),
            onOpenWorkshopFloor: () =>
                GoRouter.maybeOf(context)?.go(RoutePaths.adminWorkshopFloor),
          ),
          const SizedBox(height: AppSpacing.space12),
        ],
        QcOrderHeaderCard(
          order: _selectedOrder!,
          inspection: _activeInspection!,
          templateScopeLabel: _templateScopeChipLabel,
          totalCount: totalCount,
          passedCount: passedCount,
          progressFraction: progressFraction,
          isQcFinalized: _isQcFinalized,
          isActionInProgress: _isActionInProgress,
          onAddCustomCheck: _openAddCustomQcCheckDialog,
          onPassAllChecks: _passAllChecklistItems,
        ),
        const SizedBox(height: AppSpacing.space12),
        QcChecklistCategoriesView(
          canonicalCategories: _canonicalCategories,
          items: items,
          itemPassStatus: _itemPassStatus,
          itemNoteControllers: _itemNoteControllers,
          isQcFinalized: _isQcFinalized,
          onToggleItem: (itemId, isPassed) =>
              setState(() => _itemPassStatus[itemId] = isPassed),
        ),
        const SizedBox(height: AppSpacing.space12),
        PitCard(
          padding: AppSpacing.p16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.notes_outlined,
                    size: 20,
                    color: AppColors.accentRed,
                  ),
                  const SizedBox(width: AppSpacing.space8),
                  Expanded(
                    child: Text(
                      'INSPECTOR GENERAL NOTES & SIGN-OFF OBSERVATIONS',
                      style: AppTypography.labelMedium(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.space8),
              TextField(
                key: const Key('qc_general_notes_input'),
                controller: _generalNotesController,
                readOnly: _isQcFinalized,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText:
                      'Add road test observations, cosmetic remarks, or technician feedback...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        if (!_isQcFinalized) ...[
          const SizedBox(height: AppSpacing.space24),
          QcActionButtonsBar(
            isActionInProgress: _isActionInProgress,
            onPassQc: _passQualityControl,
            onFailAndReturn: _failAndReturnToRepair,
          ),
        ],
      ],
    );
  }
}
