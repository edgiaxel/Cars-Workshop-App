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
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

import '../data/models/qc_inspection_model.dart';
import '../data/repositories/qc_repository.dart';

/// Admin Quality Control & Final Sign-Off Screen (M5 - F-014).
///
/// Enables workshop administrators and inspectors to review service orders awaiting
/// Quality Control, verify the 5-point inspection checklist (Mechanical, Fluids,
/// Electrical, Safety, Cosmetics), record pass/fail results, and return vehicles
/// to repair technicians if defects are discovered.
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

  // Local checklist state for immediate interactive feedback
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
    _templateRepository =
        widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);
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
          _errorMessage = ordersResult.exceptionOrNull?.message ?? 'Failed to load QC pending orders';
          _isLoading = false;
        });
        return;
      }

      final orders = ordersResult.dataOrNull ?? [];
      _pendingOrders = orders;

      // Select target order: matching widget parameter, current selection, or first pending order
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

    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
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
        if (tpl != null) {
          setState(() => _resolvedTemplateName = tpl.name);
        }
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
          _itemNoteControllers[item.id] =
              TextEditingController(text: item.notes ?? '');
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
          content: Text(submitRes.exceptionOrNull?.message ?? 'Failed to initialize QC session'),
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
    final allPassed = updatedItems.isNotEmpty && updatedItems.every((i) => i.isPassed);

    if (!allPassed) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Theme.of(ctx).brightness == Brightness.dark
              ? AppColors.surfaceDark
              : AppColors.surfaceLight,
          title: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 26),
              const SizedBox(width: AppSpacing.space8),
              Text('Incomplete Checklist Items', style: AppTypography.headlineSmall()),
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
              child: Text('PROCEED & PASS', style: AppTypography.labelMedium(fontWeight: FontWeight.w700)),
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
      notes: _generalNotesController.text.trim().isEmpty ? null : _generalNotesController.text.trim(),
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
            onPressed: () {
              router?.go(RoutePaths.adminInvoices);
            },
          ),
        ),
      );
      await _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.exceptionOrNull?.message ?? 'Failed to record QC result'),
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
      builder: (ctx) => _AddCustomQcCheckDialog(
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
      builder: (ctx) => const _QcCorrectionDialog(),
    );

    if (reason == null || reason.isEmpty) return;

    setState(() => _isActionInProgress = true);

    final updatedItems = _buildUpdatedItemsList();
    // Also save current checklist states
    await _repository.recordQcResult(
      qcInspectionId: _activeInspection!.id,
      status: QcStatus.failed,
      notes: _generalNotesController.text.trim().isEmpty ? null : _generalNotesController.text.trim(),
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
          content: Text('Order ${_selectedOrder?.orderNumber ?? ''} returned to repair bay with defect notes.'),
          backgroundColor: AppColors.danger,
        ),
      );
      await _loadData();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(returnRes.exceptionOrNull?.message ?? 'Failed to return order to repair'),
          backgroundColor: AppColors.danger,
        ),
      );
    }

    if (mounted) setState(() => _isActionInProgress = false);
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
    final surfaceColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final authState = ref.watch(authNotifierProvider);
    String userName = 'User';
    if (authState is AuthAuthenticated) {
      userName = authState.userProfile.fullName;
    }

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
              : _buildMainContent(context, isDark, surfaceColor, borderColor, textColor),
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
            Text('Error Loading Quality Control', style: AppTypography.headlineSmall(color: textColor)),
            const SizedBox(height: AppSpacing.space8),
            Text(
              _errorMessage ?? '',
              style: AppTypography.bodySmall(color: AppColors.textSecondaryLight),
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
    BuildContext context,
    bool isDark,
    Color surfaceColor,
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
                  const Icon(Icons.verified_outlined, size: 64, color: AppColors.success),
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
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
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
            child: _buildInspectionWorkspace(context, isDark, textColor),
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
              // Left: Queue of orders in qc_pending
              SizedBox(
                width: 320,
                child: _buildPendingOrdersSidebar(isDark, surfaceColor, borderColor, textColor),
              ),
              Container(width: 1, color: borderColor),
              // Right: Active QC Checklist Workspace
              Expanded(
                child: SingleChildScrollView(
                  padding: AppSpacing.p16,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 860),
                      child: _buildInspectionWorkspace(context, isDark, textColor),
                    ),
                  ),
                ),
              ),
            ],
          );
        } else {
          return SingleChildScrollView(
            padding: AppSpacing.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildPendingOrdersDropdown(isDark, textColor),
                const SizedBox(height: AppSpacing.space12),
                _buildInspectionWorkspace(context, isDark, textColor),
              ],
            ),
          );
        }
      },
    );
  }

  Widget _buildPendingOrdersSidebar(
    bool isDark,
    Color surfaceColor,
    Color borderColor,
    Color textColor,
  ) {
    return Container(
      color: surfaceColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: AppSpacing.p16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      const Icon(Icons.fact_check_outlined, size: 20, color: AppColors.accentRed),
                      const SizedBox(width: AppSpacing.space8),
                      Text(
                        'QC QUEUE',
                        style: AppTypography.labelLarge(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warning, width: 1),
                  ),
                  child: Text(
                    '${_pendingOrders.length} PENDING',
                    style: AppTypography.labelSmall(
                      color: AppColors.warning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              itemCount: _pendingOrders.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final order = _pendingOrders[index];
                final isSelected = order.id == _selectedOrder?.id;

                return InkWell(
                  key: Key('qc_order_tile_${order.orderNumber}'),
                  onTap: () {
                    setState(() {
                      _selectedOrder = order;
                      _isLoading = true;
                    });
                    _loadInspectionForOrder(order.id);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    color: isSelected
                        ? (isDark
                            ? AppColors.surfaceElevatedDark
                            : AppColors.surfaceElevatedLight)
                        : Colors.transparent,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 4,
                          height: 52,
                          decoration: BoxDecoration(
                            color: isSelected ? AppColors.accentRed : Colors.transparent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    order.orderNumber,
                                    style: AppTypography.labelLarge(
                                      color: isSelected ? AppColors.accentRed : textColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      order.assignedBay ?? 'Bay --',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.end,
                                      style: AppTypography.bodySmall(
                                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                order.vehicleDescription,
                                style: AppTypography.bodySmall(
                                  color: textColor,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (order.customerName != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  order.customerName!,
                                  style: AppTypography.bodySmall(
                                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPendingOrdersDropdown(bool isDark, Color textColor) {
    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'SELECT PENDING ORDER FOR QC',
                  style: AppTypography.labelMedium(color: AppColors.accentRed),
                ),
              ),
              const SizedBox(width: 8),
              Text('${_pendingOrders.length} in queue', style: AppTypography.labelSmall()),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          DropdownButtonFormField<String>(
            key: const Key('qc_order_dropdown'),
            initialValue: _selectedOrder?.id,
            isExpanded: true,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            items: _pendingOrders.map((order) {
              return DropdownMenuItem<String>(
                value: order.id,
                child: Text('${order.orderNumber} • ${order.vehicleDescription}'),
              );
            }).toList(),
            onChanged: (newId) {
              if (newId == null) return;
              final selected = _pendingOrders.firstWhere((o) => o.id == newId);
              setState(() {
                _selectedOrder = selected;
                _isLoading = true;
              });
              _loadInspectionForOrder(newId);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInspectionWorkspace(BuildContext context, bool isDark, Color textColor) {
    if (_selectedOrder == null) {
      return const SizedBox.shrink();
    }

    if (_activeInspection == null) {
      return _buildNoActiveInspectionCard(textColor);
    }

    final items = _activeInspection!.items;
    final totalCount = items.length;
    final passedCount = items.where((i) => _itemPassStatus[i.id] == true).length;
    final progressFraction = totalCount == 0 ? 0.0 : passedCount / totalCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isQcFinalized) ...[
          _buildQcFinalizedBanner(context, isDark, textColor),
          const SizedBox(height: AppSpacing.space12),
        ],

        // 1. Vehicle & Order Header Card
        _buildOrderHeaderCard(isDark, textColor, totalCount, passedCount, progressFraction),
        const SizedBox(height: AppSpacing.space12),

        // 2. Checklist Items grouped by Category
        _buildChecklistCategoriesView(isDark, textColor),
        const SizedBox(height: AppSpacing.space12),

        // 3. General Inspection Notes Card
        _buildGeneralNotesCard(isDark, textColor),
        if (!_isQcFinalized) ...[
          const SizedBox(height: AppSpacing.space24),

          // 4. Action Buttons: PASS and FAIL & RETURN
          _buildActionButtonsBar(context, passedCount, totalCount),
        ],
      ],
    );
  }

  Widget _buildQcFinalizedBanner(
    BuildContext context,
    bool isDark,
    Color textColor,
  ) {
    final insp = _activeInspection!;
    final isPassed = insp.status == QcStatus.passed;
    final accentColor = isPassed ? AppColors.success : AppColors.danger;
    final defectNotes =
        (insp.correctionNotes ?? insp.failureReason ?? '').trim();

    return PitCard(
      key: const Key('banner_qc_finalized'),
      padding: AppSpacing.p16,
      accentBorderLeft: accentColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isPassed
                    ? Icons.verified_outlined
                    : Icons.assignment_return_outlined,
                color: accentColor,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.space8),
              Expanded(
                child: Text(
                  isPassed
                      ? 'QUALITY CONTROL PASSED - FINALIZED'
                      : 'QUALITY CONTROL FAILED - RETURNED TO REPAIR',
                  style: AppTypography.labelLarge(
                    color: accentColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            isPassed
                ? 'This Quality Control inspection has been finalized and locked. Proceed to invoicing or vehicle handover.'
                : 'This Quality Control inspection failed and returned the vehicle to repair. Checklist controls are locked.',
            style: AppTypography.bodySmall(
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
          if (!isPassed && defectNotes.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.space8),
            Text(
              'Correction Notes: $defectNotes',
              style: AppTypography.bodySmall(
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.space12),
          Wrap(
            spacing: AppSpacing.space8,
            runSpacing: AppSpacing.space8,
            children: isPassed
                ? [
                    ElevatedButton.icon(
                      key: const Key('btn_qc_finalized_invoices'),
                      onPressed: () {
                        GoRouter.maybeOf(context)
                            ?.go(RoutePaths.adminInvoices);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 44),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 18),
                      label: const Text('OPEN INVOICES'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_qc_finalized_handover'),
                      onPressed: () {
                        GoRouter.maybeOf(context)
                            ?.go(RoutePaths.adminHandover);
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.key_outlined, size: 18),
                      label: const Text('OPEN HANDOVER'),
                    ),
                  ]
                : [
                    ElevatedButton.icon(
                      key: const Key('btn_qc_finalized_workshop_floor'),
                      onPressed: () {
                        GoRouter.maybeOf(context)
                            ?.go(RoutePaths.adminWorkshopFloor);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(44, 44),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.warehouse_outlined, size: 18),
                      label: const Text('OPEN WORKSHOP FLOOR'),
                    ),
                  ],
          ),
        ],
      ),
    );
  }

  Widget _buildNoActiveInspectionCard(Color textColor) {
    return PitCard(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          const Icon(Icons.engineering_outlined, size: 48, color: AppColors.warning),
          const SizedBox(height: AppSpacing.space12),
          Text(
            'No Active QC Session for ${_selectedOrder!.orderNumber}',
            style: AppTypography.headlineSmall(color: textColor),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            'Initialize the standardized 5-point Quality Control inspection (Mechanical, Fluids, Electrical, Safety, Cosmetics) for this service order.',
            style: AppTypography.bodySmall(),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.space12),
          ElevatedButton.icon(
            key: const Key('qc_start_inspection_button'),
            onPressed: _isActionInProgress ? null : _initializeInspectionSession,
            icon: const Icon(Icons.play_arrow_outlined),
            label: _isActionInProgress
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('INITIALIZE QC INSPECTION'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderHeaderCard(
    bool isDark,
    Color textColor,
    int totalCount,
    int passedCount,
    double progressFraction,
  ) {
    return PitCard(
      accentBorderTop: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            runAlignment: WrapAlignment.start,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.space8,
                    runSpacing: 4,
                    children: [
                      Text(
                        _selectedOrder!.orderNumber,
                        style: AppTypography.headlineSmall(
                          color: textColor,
                        ),
                      ),
                      StatusBadge(
                        label: _activeInspection!.status.isPassed
                            ? 'QC PASSED'
                            : _activeInspection!.status.isFailed
                                ? 'QC FAILED'
                                : 'QC IN PROGRESS',
                        type: _activeInspection!.status.isPassed
                            ? StatusBadgeType.success
                            : _activeInspection!.status.isFailed
                                ? StatusBadgeType.danger
                                : StatusBadgeType.warning,
                      ),
                      if (_templateScopeChipLabel != null)
                        KeyedSubtree(
                          key: const Key('qc_template_scope_chip'),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: StatusBadge.info(
                              _templateScopeChipLabel!,
                              icon: Icons.layers_outlined,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _selectedOrder!.vehicleDescription,
                    style: AppTypography.bodyLarge(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bay: ${_selectedOrder!.assignedBay ?? 'Bay 01'}',
                    style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                  ),
                  if (_selectedOrder!.customerName != null)
                    Text(
                      'Customer: ${_selectedOrder!.customerName}',
                      style: AppTypography.bodySmall(),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space12),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.space12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'CHECKLIST COMPLETION: $passedCount OF $totalCount VERIFIED',
                  style: AppTypography.labelMedium(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${(progressFraction * 100).toInt()}%',
                style: AppTypography.labelLarge(
                  color: progressFraction == 1.0 ? AppColors.success : AppColors.warning,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.space4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: progressFraction,
              minHeight: 8,
              backgroundColor: isDark ? AppColors.borderDark : AppColors.borderLight,
              valueColor: AlwaysStoppedAnimation<Color>(
                progressFraction == 1.0 ? AppColors.success : AppColors.accentRed,
              ),
            ),
          ),
          if (!_isQcFinalized) ...[
            const SizedBox(height: AppSpacing.space12),
            Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_add_custom_qc_check'),
                    onPressed:
                        _isActionInProgress ? null : _openAddCustomQcCheckDialog,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('+ Custom QC Check'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: AppColors.info,
                      side: const BorderSide(color: AppColors.info),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                  if (totalCount > 0)
                    OutlinedButton.icon(
                      key: const Key('btn_qc_pass_all'),
                      onPressed:
                          _isActionInProgress ? null : _passAllChecklistItems,
                      icon: const Icon(
                        Icons.done_all,
                        size: 18,
                        color: AppColors.success,
                      ),
                      label: Text(
                        totalCount == 5
                            ? 'PASS ALL 5 CHECKS'
                            : 'PASS ALL $totalCount CHECKS',
                        style: AppTypography.labelMedium(
                          color: AppColors.success,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        side: const BorderSide(color: AppColors.success),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChecklistCategoriesView(bool isDark, Color textColor) {
    final categorizedItems = <String, List<QcChecklistItemModel>>{};
    for (final cat in _canonicalCategories) {
      categorizedItems[cat] = [];
    }

    if (_activeInspection != null) {
      for (final item in _activeInspection!.items) {
        categorizedItems.putIfAbsent(item.category, () => []).add(item);
      }
    }

    return Column(
      children: categorizedItems.entries.map((entry) {
        final categoryName = entry.key;
        final items = entry.value;
        if (items.isEmpty) return const SizedBox.shrink();

        final catPassed = items.where((i) => _itemPassStatus[i.id] == true).length;
        final isAllPassed = catPassed == items.length;

        IconData catIcon;
        switch (categoryName) {
          case 'Mechanical':
            catIcon = Icons.build_circle_outlined;
            break;
          case 'Fluids':
            catIcon = Icons.water_drop_outlined;
            break;
          case 'Electrical':
            catIcon = Icons.bolt_outlined;
            break;
          case 'Safety':
            catIcon = Icons.security_outlined;
            break;
          case 'Cosmetics':
            catIcon = Icons.auto_awesome_outlined;
            break;
          default:
            catIcon = Icons.checklist_outlined;
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.space12),
          child: PitCard(
            padding: AppSpacing.p16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(catIcon, color: AppColors.accentRed, size: 22),
                          const SizedBox(width: AppSpacing.space8),
                          Flexible(
                            child: Text(
                              categoryName.toUpperCase(),
                              style: AppTypography.headlineSmall(
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: isAllPassed
                            ? AppColors.success.withValues(alpha: 0.15)
                            : AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isAllPassed ? AppColors.success : AppColors.warning,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        '$catPassed / ${items.length} PASSED',
                        style: AppTypography.labelSmall(
                          color: isAllPassed ? AppColors.success : AppColors.warning,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.space8),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.space8),
                ...items.map((item) => _buildChecklistItemRow(item, isDark, textColor)),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildChecklistItemRow(
    QcChecklistItemModel item,
    bool isDark,
    Color textColor,
  ) {
    final isPassed = _itemPassStatus[item.id] ?? false;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.itemName,
                  style: AppTypography.bodyMedium(
                    color: textColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.space8),
              // Pass / Fail Toggle Segment (locked once QC is finalized)
              AbsorbPointer(
                absorbing: _isQcFinalized,
                child: Opacity(
                  opacity: _isQcFinalized ? 0.65 : 1.0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildToggleOption(
                        key: Key('qc_toggle_fail_${item.id}'),
                        label: 'FAIL',
                        icon: Icons.close,
                        isSelected: !isPassed,
                        activeColor: AppColors.danger,
                        onTap: _isQcFinalized
                            ? null
                            : () {
                                setState(() {
                                  _itemPassStatus[item.id] = false;
                                });
                              },
                      ),
                      const SizedBox(width: 6),
                      _buildToggleOption(
                        key: Key('qc_toggle_pass_${item.id}'),
                        label: 'PASS',
                        icon: Icons.check,
                        isSelected: isPassed,
                        activeColor: AppColors.success,
                        onTap: _isQcFinalized
                            ? null
                            : () {
                                setState(() {
                                  _itemPassStatus[item.id] = true;
                                });
                              },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          // Optional item-level notes field
          if (!isPassed || (_isQcFinalized && (item.notes?.isNotEmpty ?? false)))
            Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: TextField(
                key: Key('qc_item_notes_${item.id}'),
                controller: _itemNoteControllers[item.id],
                readOnly: _isQcFinalized,
                style: AppTypography.bodySmall(),
                decoration: InputDecoration(
                  hintText: 'Notes / defect observation for ${item.itemName}',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildToggleOption({
    required Key key,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback? onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? activeColor : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: isSelected ? activeColor : AppColors.borderLight,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected ? Colors.white : AppColors.textSecondaryLight,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: AppTypography.labelSmall(
                  color: isSelected ? Colors.white : AppColors.textSecondaryLight,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGeneralNotesCard(bool isDark, Color textColor) {
    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notes_outlined, size: 20, color: AppColors.accentRed),
              const SizedBox(width: AppSpacing.space8),
              Expanded(
                child: Text(
                  'INSPECTOR GENERAL NOTES & SIGN-OFF OBSERVATIONS',
                  style: AppTypography.labelMedium(color: textColor, fontWeight: FontWeight.w700),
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
              hintText: 'Add road test observations, cosmetic remarks, or technician feedback...',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtonsBar(
    BuildContext context,
    int passedCount,
    int totalCount,
  ) {
    if (_isQcFinalized) {
      return const SizedBox.shrink();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final isSmall = constraints.maxWidth < 600;
        final passButton = ElevatedButton.icon(
          key: const Key('qc_pass_button'),
          onPressed: _isActionInProgress ? null : _passQualityControl,
          icon: const Icon(Icons.check_circle_outline, color: Colors.white, size: 20),
          label: Text(
            'PASS QUALITY CONTROL',
            style: AppTypography.labelLarge(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
            minimumSize: const Size(200, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            elevation: 2,
          ),
        );

        final returnButton = ElevatedButton.icon(
          key: const Key('qc_fail_return_button'),
          onPressed: _isActionInProgress ? null : _failAndReturnToRepair,
          icon: const Icon(Icons.assignment_return_outlined, color: Colors.white, size: 20),
          label: Text(
            'FAIL & RETURN TO REPAIR',
            style: AppTypography.labelLarge(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(200, 48),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            elevation: 2,
          ),
        );

        if (isSmall) {
          return Wrap(
            spacing: AppSpacing.space12,
            runSpacing: AppSpacing.space12,
            children: [
              SizedBox(width: constraints.maxWidth, child: passButton),
              SizedBox(width: constraints.maxWidth, child: returnButton),
            ],
          );
        } else {
          return Row(
            children: [
              Expanded(child: returnButton),
              const SizedBox(width: AppSpacing.space12),
              Expanded(child: passButton),
            ],
          );
        }
      },
    );
  }
}

class _QcCorrectionDialog extends StatefulWidget {
  const _QcCorrectionDialog();

  @override
  State<_QcCorrectionDialog> createState() => _QcCorrectionDialogState();
}

class _QcCorrectionDialogState extends State<_QcCorrectionDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      title: Row(
        children: [
          const Icon(Icons.assignment_return_outlined, color: AppColors.accentRed, size: 26),
          const SizedBox(width: AppSpacing.space8),
          Text('FAIL & RETURN TO REPAIR', style: AppTypography.headlineSmall(color: AppColors.accentRed)),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Specify the defect or required rework for the assigned mechanic. The service order will revert to in_progress.',
                  style: AppTypography.bodySmall(),
                ),
                const SizedBox(height: AppSpacing.space12),
                TextFormField(
                  key: const Key('qc_correction_notes_input'),
                  controller: _controller,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Correction Notes / Defect Details',
                    hintText: 'e.g. Brake pedal spongy under heavy pressure. Bleed lines again.',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length < 5) {
                      return 'Please enter detailed correction notes (min 5 characters).';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text('CANCEL', style: AppTypography.labelMedium()),
        ),
        ElevatedButton(
          key: const Key('qc_confirm_return_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: Text('RETURN TO REPAIR', style: AppTypography.labelMedium(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _AddCustomQcCheckDialog extends StatefulWidget {
  const _AddCustomQcCheckDialog({
    required this.categories,
  });

  final List<String> categories;

  @override
  State<_AddCustomQcCheckDialog> createState() =>
      _AddCustomQcCheckDialogState();
}

class _AddCustomQcCheckDialogState extends State<_AddCustomQcCheckDialog> {
  final _formKey = GlobalKey<FormState>();
  final _itemController = TextEditingController();
  late String _selectedCategory;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.categories.contains('Custom QC')
        ? 'Custom QC'
        : widget.categories.first;
  }

  @override
  void dispose() {
    _itemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      title: Text(
        'ADD CUSTOM QC CHECK',
        style: AppTypography.headlineSmall(),
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('dropdown_custom_qc_category'),
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: widget.categories
                      .map(
                        (cat) => DropdownMenuItem(
                          value: cat,
                          child: Text(cat),
                        ),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('input_custom_qc_item_name'),
                  controller: _itemController,
                  decoration: const InputDecoration(
                    labelText: 'Verification Item *',
                    hintText: 'e.g. Road test vibration free at 80 km/h',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length < 2) {
                      return 'Enter a verification item name.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_add_custom_qc'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.racingRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 44),
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(
                (
                  category: _selectedCategory,
                  itemName: _itemController.text.trim(),
                ),
              );
            }
          },
          child: const Text('ADD QC CHECK'),
        ),
      ],
    );
  }
}
