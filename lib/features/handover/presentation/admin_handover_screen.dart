import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

import '../data/models/vehicle_handover_model.dart';
import '../data/repositories/handover_repository.dart';
import 'widgets/admin_handover_cards.dart';

/// Admin Vehicle Handover & Delivery screen (UI-A11).
///
/// Data flow:
/// - Loads pending and completed handovers from [IHandoverRepository].
/// - Enforces all 4 physical checklist items plus either settled invoice payment
///   or an authorized unpaid override reason before calling `recordVehicleHandover`.
///
/// UI sections live in [admin_handover_cards.dart]:
/// - [AdminHandoverHeader]
/// - [AdminHandoverQueueView]
/// - [AdminHandoverFormView]
class AdminHandoverScreen extends ConsumerStatefulWidget {
  const AdminHandoverScreen({
    super.key,
    this.repository,
    this.initialOrderId,
  });

  final IHandoverRepository? repository;
  final String? initialOrderId;

  @override
  ConsumerState<AdminHandoverScreen> createState() =>
      _AdminHandoverScreenState();
}

class _AdminHandoverScreenState extends ConsumerState<AdminHandoverScreen> {
  late final IHandoverRepository _repository;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<HandoverOrderCandidate> _pendingOrders = [];
  List<HandoverOrderCandidate> _historyOrders = [];
  HandoverOrderCandidate? _selectedOrder;

  int _activeTab = 0;
  String _searchQuery = '';

  HandoverChecklist _checklist = const HandoverChecklist();
  bool _customerConfirmed = true;
  bool _allowUnpaidOverride = false;
  final TextEditingController _overrideReasonController =
      TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  static const String _defaultTempoReason =
      'Tempo - Deferred payment authorized by Admin';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ref.read(handoverRepositoryProvider);
    _loadHandoverData();
  }

  @override
  void dispose() {
    _overrideReasonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadHandoverData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final queueResult = await _repository.fetchHandoverQueue();
    final historyResult = await _repository.fetchHandoverHistory();

    if (!mounted) return;

    if (queueResult.isSuccess && historyResult.isSuccess) {
      final queue = queueResult.dataOrNull ?? [];
      final history = historyResult.dataOrNull ?? [];

      setState(() {
        _isLoading = false;
        _pendingOrders = queue;
        _historyOrders = history;

        if (widget.initialOrderId != null) {
          final found =
              queue.where((o) => o.orderId == widget.initialOrderId).firstOrNull;
          if (found != null) {
            _selectOrder(found);
          }
        }
      });
    } else {
      final err = queueResult.exceptionOrNull?.message ??
          historyResult.exceptionOrNull?.message ??
          'Failed to load handover orders';
      setState(() {
        _isLoading = false;
        _errorMessage = err;
      });
    }
  }

  void _selectOrder(HandoverOrderCandidate order) {
    setState(() {
      _selectedOrder = order;
      if (order.handover != null) {
        _checklist = order.handover!.checklist;
        _customerConfirmed = order.handover!.customerConfirmed;
        final existingReason = order.handover!.paymentOverrideReason ?? '';
        _overrideReasonController.text = existingReason;
        _allowUnpaidOverride = existingReason.trim().isNotEmpty;
        _notesController.text = order.handover!.notes ?? '';
      } else {
        _checklist = const HandoverChecklist(
          vehicleCleaned: true,
          personalItemsReturned: true,
          oldPartsPresented: true,
          keysReturned: true,
        );
        _customerConfirmed = true;
        _allowUnpaidOverride = false;
        _overrideReasonController.clear();
        _notesController.clear();
      }
    });
  }

  bool get _isOverrideRequired {
    if (_selectedOrder == null) return false;
    return _selectedOrder!.hasInvoice && !_selectedOrder!.isPaid;
  }

  bool get _isHandoverValid {
    if (_selectedOrder == null) return false;
    if (_selectedOrder!.isHandedOver) return false;
    if (!_checklist.isComplete) return false;
    if (!_selectedOrder!.hasInvoice) return false;
    if (_isOverrideRequired &&
        (_overrideReasonController.text.trim().isEmpty ||
            !_allowUnpaidOverride)) {
      return false;
    }
    return true;
  }

  Future<void> _submitHandover() async {
    final order = _selectedOrder;
    if (order == null || !_isHandoverValid || _isSubmitting) return;

    setState(() => _isSubmitting = true);

    final authState = ref.read(authNotifierProvider);
    final adminId = authState is AuthAuthenticated
        ? authState.userProfile.id
        : '00000000-0000-0000-0000-000000000001';

    final result = await _repository.recordVehicleHandover(
      serviceOrderId: order.orderId,
      adminId: adminId,
      checklist: _checklist,
      customerConfirmed: _customerConfirmed,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      paymentOverrideReason: _overrideReasonController.text.trim().isEmpty
          ? null
          : _overrideReasonController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (result.isSuccess) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Vehicle ${order.vehiclePlate} handed over successfully. Order ${order.orderNumber} closed, workshop bay released, and maintenance reminders generated.',
          ),
          backgroundColor: AppColors.success,
          duration: const Duration(seconds: 5),
        ),
      );
      setState(() {
        _selectedOrder = null;
        _activeTab = 1;
      });
      await _loadHandoverData();
    } else {
      final err = result.exceptionOrNull?.message ?? 'Failed to record handover';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Handover failed: $err'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  List<HandoverOrderCandidate> get _currentList {
    final list = _activeTab == 0 ? _pendingOrders : _historyOrders;
    if (_searchQuery.trim().isEmpty) return list;
    final q = _searchQuery.toLowerCase().trim();
    return list.where((o) {
      return o.orderNumber.toLowerCase().contains(q) ||
          o.vehiclePlate.toLowerCase().contains(q) ||
          o.customerName.toLowerCase().contains(q) ||
          o.vehicleMake.toLowerCase().contains(q) ||
          o.vehicleModel.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final userName =
        authState is AuthAuthenticated ? authState.userProfile.fullName : 'User';
    final telemetryNotice = _pendingOrders.isEmpty
        ? 'ALL DELIVERIES COMPLETE'
        : '${_pendingOrders.length} READY FOR HANDOVER';

    return ResponsiveRoleScaffold(
      roleTitle: 'Vehicle Handover & Delivery',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 10,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: telemetryNotice,
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Queue',
          onPressed: _loadHandoverData,
        ),
      ],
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminHandoverHeader(
                  pendingCount: _pendingOrders.length,
                  historyCount: _historyOrders.length,
                  onRefresh: _loadHandoverData,
                ),
                const SizedBox(height: AppSpacing.space16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48.0),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_errorMessage != null)
                  AdminHandoverErrorBanner(
                    message: _errorMessage!,
                    onRetry: _loadHandoverData,
                  )
                else if (_selectedOrder != null)
                  AdminHandoverFormView(
                    order: _selectedOrder!,
                    checklist: _checklist,
                    customerConfirmed: _customerConfirmed,
                    allowUnpaidOverride: _allowUnpaidOverride,
                    isOverrideRequired: _isOverrideRequired,
                    isHandoverValid: _isHandoverValid,
                    isSubmitting: _isSubmitting,
                    overrideReasonController: _overrideReasonController,
                    notesController: _notesController,
                    onBack: () => setState(() => _selectedOrder = null),
                    onGoToInvoices: () => context.go(RoutePaths.adminInvoices),
                    onToggleUnpaidOverride: (checked) {
                      setState(() {
                        _allowUnpaidOverride = checked;
                        if (_allowUnpaidOverride &&
                            _overrideReasonController.text.trim().isEmpty) {
                          _overrideReasonController.text = _defaultTempoReason;
                        } else if (!_allowUnpaidOverride &&
                            _overrideReasonController.text.trim() ==
                                _defaultTempoReason) {
                          _overrideReasonController.clear();
                        }
                      });
                    },
                    onOverrideReasonChanged: (val) => setState(
                      () => _allowUnpaidOverride = val.trim().isNotEmpty,
                    ),
                    onVerifyAllChecklist: () {
                      setState(() {
                        _checklist = const HandoverChecklist(
                          vehicleCleaned: true,
                          personalItemsReturned: true,
                          oldPartsPresented: true,
                          keysReturned: true,
                        );
                      });
                    },
                    onChecklistChanged: (updated) =>
                        setState(() => _checklist = updated),
                    onCustomerConfirmedChanged: (val) =>
                        setState(() => _customerConfirmed = val),
                    onSubmit: _submitHandover,
                  )
                else
                  AdminHandoverQueueView(
                    activeTab: _activeTab,
                    pendingCount: _pendingOrders.length,
                    historyCount: _historyOrders.length,
                    searchQuery: _searchQuery,
                    orders: _currentList,
                    onTabChanged: (tab) => setState(() => _activeTab = tab),
                    onSearchChanged: (val) =>
                        setState(() => _searchQuery = val),
                    onClearSearch: () => setState(() => _searchQuery = ''),
                    onSelectOrder: _selectOrder,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
