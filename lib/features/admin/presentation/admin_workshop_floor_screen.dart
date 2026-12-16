import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_workshop_floor_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/dispatch_operations_modal.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_orders/data/repositories/service_order_repository.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/features/workshop/data/repositories/workshop_bay_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Workshop Floor & Dispatch Console.
///
/// Data flow: `_loadFloorData` fetches bays, active service orders, floor
/// assistance requests, additional findings, mechanic roster, and undispatched
/// approved estimate items, then delegates UI rendering to widgets in
/// `admin_workshop_floor_cards.dart`.
class AdminWorkshopFloorScreen extends ConsumerStatefulWidget {
  const AdminWorkshopFloorScreen({
    super.key,
    this.bayRepository,
    this.orderRepository,
    this.operationsRepository,
    this.initialBays,
    this.initialOrders,
    this.initialAssistanceRequests,
    this.initialAdditionalFindings,
    this.initialMechanics,
    this.initialUndispatchedOrderIds,
  });

  final WorkshopBayRepository? bayRepository;
  final ServiceOrderRepository? orderRepository;
  final ServiceOperationsRepository? operationsRepository;
  final List<WorkshopBayModel>? initialBays;
  final List<ServiceOrderModel>? initialOrders;
  final List<TaskAssistanceRequestModel>? initialAssistanceRequests;
  final List<AdditionalFindingModel>? initialAdditionalFindings;
  final List<Map<String, dynamic>>? initialMechanics;
  final Set<String>? initialUndispatchedOrderIds;

  @override
  ConsumerState<AdminWorkshopFloorScreen> createState() =>
      _AdminWorkshopFloorScreenState();
}

class _AdminWorkshopFloorScreenState
    extends ConsumerState<AdminWorkshopFloorScreen> {
  late final WorkshopBayRepository _bayRepo;
  late final ServiceOrderRepository _orderRepo;
  late final ServiceOperationsRepository _opsRepo;

  List<WorkshopBayModel> _bays = [];
  List<ServiceOrderModel> _allActiveOrders = [];
  List<ServiceOrderModel> _unassignedOrders = [];
  List<TaskAssistanceRequestModel> _assistanceRequests = [];
  List<AdditionalFindingModel> _additionalFindings = [];
  List<Map<String, dynamic>> _mechanics = [];
  Set<String> _undispatchedOrderIds = {};
  bool _isLoading = true;
  bool _isInitializingBays = false;
  final Set<String> _togglingBayIds = {};
  final Set<String> _mutatingItemIds = {};
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _bayRepo = widget.bayRepository ?? WorkshopBayRepository();
    _orderRepo = widget.orderRepository ?? ServiceOrderRepository();
    _opsRepo = widget.operationsRepository ?? ServiceOperationsRepository();
    if (widget.initialBays != null) {
      _bays = List.from(widget.initialBays!);
      _allActiveOrders = List.from(widget.initialOrders ?? const []);
      _assistanceRequests = List.from(
        widget.initialAssistanceRequests ?? const [],
      );
      _additionalFindings = List.from(
        widget.initialAdditionalFindings ?? const [],
      );
      _mechanics = List.from(widget.initialMechanics ?? const []);
      _undispatchedOrderIds = Set.from(
        widget.initialUndispatchedOrderIds ?? const {},
      );
      _recomputeUnassignedOrders();
      _isLoading = false;
      if (widget.operationsRepository != null || _tryGetClient() != null) {
        _refreshOperationsOnly();
      }
    } else {
      _loadFloorData();
    }
  }

  void _recomputeUnassignedOrders() {
    final occupiedOrderIds = _bays
        .map((b) => b.currentServiceOrderId)
        .whereType<String>()
        .toSet();

    _unassignedOrders = _allActiveOrders.where((order) {
      return !occupiedOrderIds.contains(order.id) &&
          (order.status == 'estimate_approved' ||
              order.status == 'estimate_pending' ||
              order.status == 'inspection_completed' ||
              order.status == 'estimate_rejected' ||
              order.status == 'in_progress' ||
              order.status == 'inspection_pending');
    }).toList();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<Set<String>> _fetchUndispatchedOrderIds(
    SupabaseClient client,
    List<String> inProgressOrderIds,
  ) async {
    if (inProgressOrderIds.isEmpty) return const {};

    final estRes = await client
        .from('estimates')
        .select('id, service_order_id')
        .inFilter('service_order_id', inProgressOrderIds)
        .inFilter('status', ['approved', 'partially_approved']);
    final estRows = (estRes as List).cast<Map<String, dynamic>>();
    if (estRows.isEmpty) return const {};

    final estToOrder = <String, String>{};
    for (final e in estRows) {
      final estId = e['id'] as String?;
      final orderId = e['service_order_id'] as String?;
      if (estId != null && orderId != null) {
        estToOrder[estId] = orderId;
      }
    }
    if (estToOrder.isEmpty) return const {};

    final itemsRes = await client
        .from('estimate_items')
        .select('id, estimate_id')
        .inFilter('estimate_id', estToOrder.keys.toList())
        .eq('authorization_status', 'approved');
    final itemRows = (itemsRes as List).cast<Map<String, dynamic>>();
    if (itemRows.isEmpty) return const {};

    final tasksRes = await client
        .from('service_order_tasks')
        .select('estimate_item_id')
        .inFilter('service_order_id', inProgressOrderIds);
    final dispatchedItemIds = (tasksRes as List)
        .map((r) => (r as Map<String, dynamic>)['estimate_item_id'] as String?)
        .whereType<String>()
        .toSet();

    final undispatchedOrders = <String>{};
    for (final item in itemRows) {
      final itemId = item['id'] as String?;
      final estId = item['estimate_id'] as String?;
      if (itemId != null &&
          estId != null &&
          !dispatchedItemIds.contains(itemId)) {
        final orderId = estToOrder[estId];
        if (orderId != null) {
          undispatchedOrders.add(orderId);
        }
      }
    }
    return undispatchedOrders;
  }

  Future<void> _refreshOperationsOnly() async {
    final client = _tryGetClient();
    if (widget.operationsRepository == null && client == null) return;

    var assistance = List<TaskAssistanceRequestModel>.from(_assistanceRequests);
    var findings = List<AdditionalFindingModel>.from(_additionalFindings);
    var mechanics = List<Map<String, dynamic>>.from(_mechanics);

    try {
      assistance = await _opsRepo.fetchAssistanceRequests();
    } catch (_) {}
    try {
      findings = await _opsRepo.fetchAllActiveAdditionalFindings();
    } catch (_) {}

    if (client != null) {
      try {
        final mechRes = await client
            .from('profiles')
            .select('id, full_name, phone_number')
            .eq('role', 'mechanic')
            .order('full_name', ascending: true);
        mechanics = List<Map<String, dynamic>>.from(mechRes as List);
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _assistanceRequests = assistance;
      _additionalFindings = findings;
      _mechanics = mechanics;
    });
  }

  Future<void> _loadFloorData({bool silent = false}) async {
    final client = _tryGetClient();
    if (widget.bayRepository == null && client == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final bays = await _bayRepo.fetchBays();
      final allOrders = await _orderRepo.fetchActiveOrders();

      var assistance = List<TaskAssistanceRequestModel>.from(
        widget.initialAssistanceRequests ?? const [],
      );
      var findings = List<AdditionalFindingModel>.from(
        widget.initialAdditionalFindings ?? const [],
      );
      var mechanics = List<Map<String, dynamic>>.from(
        widget.initialMechanics ?? const [],
      );
      var undispatched = Set<String>.from(
        widget.initialUndispatchedOrderIds ?? const {},
      );

      if (widget.operationsRepository != null || client != null) {
        try {
          assistance = await _opsRepo.fetchAssistanceRequests();
        } catch (_) {}
        try {
          findings = await _opsRepo.fetchAllActiveAdditionalFindings();
        } catch (_) {}
      }

      if (client != null) {
        try {
          final mechRes = await client
              .from('profiles')
              .select('id, full_name, phone_number')
              .eq('role', 'mechanic')
              .order('full_name', ascending: true);
          mechanics = List<Map<String, dynamic>>.from(mechRes as List);
        } catch (_) {}

        final inProgressIds = <String>{
          for (final b in bays)
            if ((b.currentOrderStatus ?? '').toLowerCase() == 'in_progress' &&
                b.currentServiceOrderId != null)
              b.currentServiceOrderId!,
          for (final o in allOrders)
            if (o.status.toLowerCase() == 'in_progress') o.id,
        }.toList();

        if (inProgressIds.isNotEmpty) {
          try {
            undispatched = await _fetchUndispatchedOrderIds(
              client,
              inProgressIds,
            );
          } catch (_) {}
        } else {
          undispatched = {};
        }
      }

      if (!mounted) return;
      setState(() {
        _bays = bays;
        _allActiveOrders = allOrders;
        _assistanceRequests = assistance;
        _additionalFindings = findings;
        _mechanics = mechanics;
        _undispatchedOrderIds = undispatched;
        _recomputeUnassignedOrders();
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _reloadAfterMutation() async {
    if (widget.initialBays != null) {
      await _refreshOperationsOnly();
    } else {
      await _loadFloorData();
    }
  }

  Future<void> _assignHelperForAssistance(TaskAssistanceRequestModel req) async {
    if (_mutatingItemIds.contains(req.id)) return;

    var mechOptions = List<Map<String, dynamic>>.from(_mechanics);
    if (mechOptions.isEmpty) {
      final client = _tryGetClient();
      if (client != null) {
        try {
          final res = await client
              .from('profiles')
              .select('id, full_name, phone_number')
              .eq('role', 'mechanic')
              .order('full_name', ascending: true);
          mechOptions = List<Map<String, dynamic>>.from(res as List);
          if (mounted) setState(() => _mechanics = mechOptions);
        } catch (_) {}
      }
    }

    if (!mounted) return;
    if (mechOptions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active mechanics available to assign as helper.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    String? selectedHelperId =
        req.helperMechanicId ?? (mechOptions.first['id'] as String?);
    final confirmedId = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          key: const Key('dialog_assign_helper'),
          title: const Text('Assign Assistance Helper'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select a helper mechanic for "${req.taskTitle ?? 'Operation'}":',
                style: AppTypography.bodySmall(),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('dropdown_assign_helper_mechanic'),
                isExpanded: true,
                initialValue: mechOptions.any((m) => m['id'] == selectedHelperId)
                    ? selectedHelperId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'Helper Mechanic',
                  border: OutlineInputBorder(),
                ),
                items: mechOptions.map((m) {
                  final id = (m['id'] as String?) ?? '';
                  final name = (m['full_name'] as String?) ?? 'Mechanic';
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) => setDialogState(() => selectedHelperId = val),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_confirm_assign_helper'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
              ),
              onPressed: selectedHelperId == null
                  ? null
                  : () => Navigator.pop(ctx, selectedHelperId),
              child: const Text('ASSIGN HELPER'),
            ),
          ],
        ),
      ),
    );

    if (confirmedId == null || confirmedId.isEmpty || !mounted) return;
    setState(() => _mutatingItemIds.add(req.id));
    try {
      await _opsRepo.resolveAssistanceRequest(
        requestId: req.id,
        status: 'accepted',
        helperId: confirmedId,
      );
      await _reloadAfterMutation();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Helper assigned to assistance request.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to assign helper: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _mutatingItemIds.remove(req.id));
    }
  }

  Future<void> _resolveAssistanceRequest(TaskAssistanceRequestModel req) async {
    if (_mutatingItemIds.contains(req.id)) return;
    setState(() => _mutatingItemIds.add(req.id));
    try {
      await _opsRepo.resolveAssistanceRequest(
        requestId: req.id,
        status: 'resolved',
        helperId: req.helperMechanicId,
      );
      await _reloadAfterMutation();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Assistance request marked resolved.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to resolve assistance: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _mutatingItemIds.remove(req.id));
    }
  }

  Future<void> _updateFindingStatus(
    AdditionalFindingModel finding,
    String newStatus,
  ) async {
    if (_mutatingItemIds.contains(finding.id)) return;
    setState(() => _mutatingItemIds.add(finding.id));
    try {
      await _opsRepo.updateAdditionalFindingStatus(
        findingId: finding.id,
        status: newStatus,
      );
      await _reloadAfterMutation();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Additional finding marked as $newStatus.'),
            backgroundColor:
                newStatus == 'dismissed' ? AppColors.warning : AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to update finding: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _mutatingItemIds.remove(finding.id));
    }
  }

  Future<void> _toggleBayMaintenance(WorkshopBayModel bay) async {
    if (bay.isOccupied || _togglingBayIds.contains(bay.id)) return;
    final nextStatus =
        bay.isMaintenance ? BayStatus.available : BayStatus.maintenance;

    setState(() => _togglingBayIds.add(bay.id));
    try {
      await _bayRepo.setBayStatus(bayId: bay.id, status: nextStatus);
      await _loadFloorData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${bay.name} is now ${nextStatus.label.toUpperCase()}.',
            ),
            backgroundColor: nextStatus == BayStatus.maintenance
                ? AppColors.warning
                : AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to update bay status: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _togglingBayIds.remove(bay.id));
    }
  }

  Future<void> _initializeDefaultBays() async {
    setState(() => _isInitializingBays = true);
    try {
      final bays = await _bayRepo.initializeDefaultBays();
      if (!mounted) return;
      setState(() {
        _bays = bays;
        _isInitializingBays = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Initialized ${bays.length} workshop bays.'),
          backgroundColor: AppColors.success,
        ),
      );
      _loadFloorData();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isInitializingBays = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to initialize bays: $e'),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _openDispatchModal(ServiceOrderModel order) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DispatchOperationsModal(
        serviceOrder: order,
        operationsRepository: widget.operationsRepository,
        bayRepository: widget.bayRepository,
        initialMechanics: widget.initialMechanics,
        onDispatched: _reloadAfterMutation,
      ),
    );
  }

  Future<void> _openDispatchModalForBay(WorkshopBayModel bay) async {
    final orderId = bay.currentServiceOrderId;
    if (orderId == null) return;

    ServiceOrderModel? matched;
    for (final order in _allActiveOrders) {
      if (order.id == orderId) {
        matched = order;
        break;
      }
    }
    matched ??= await _orderRepo.fetchOrderById(orderId);
    if (!mounted) return;
    if (matched == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not locate service order details for dispatch.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    await _openDispatchModal(matched);
  }

  Future<void> _showAssignBayModal(ServiceOrderModel order) async {
    if (_bays.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No bays initialized yet. Click "INITIALIZE 5 WORKSHOP BAYS" first.',
          ),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }

    final firstAvailable = _bays.firstWhere(
      (b) => b.isAvailable || b.currentServiceOrderId == order.id,
      orElse: () => _bays.first,
    );
    int selectedBayNum = firstAvailable.bayNumber;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final selectedBay = _bays
                .where((b) => b.bayNumber == selectedBayNum)
                .firstOrNull;
            final canConfirm = selectedBay != null &&
                (selectedBay.isAvailable ||
                    selectedBay.currentServiceOrderId == order.id);

            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'ASSIGN VEHICLE TO BAY',
                          style: AppTypography.headlineMedium(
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
                  const SizedBox(height: 8),
                  Text(
                    'Order: ${order.orderNumber} • ${order.vehicleDescription}',
                    style: AppTypography.bodySmall(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'SELECT SERVICE BAY (1 - ${_bays.length})',
                    style: AppTypography.labelSmall(
                      color: isDark
                          ? AppColors.textMutedDark
                          : AppColors.textMutedLight,
                    ),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<int>(
                    groupValue: selectedBayNum,
                    onChanged: (val) {
                      if (val == null) return;
                      final target =
                          _bays.where((b) => b.bayNumber == val).firstOrNull;
                      if (target != null && target.isMaintenance) return;
                      setModalState(() => selectedBayNum = val);
                    },
                    child: Column(
                      children: _bays.map((existingBay) {
                        final isOccupied = existingBay.isOccupied &&
                            existingBay.currentServiceOrderId != order.id;
                        final isMaintenance = existingBay.isMaintenance;

                        return RadioListTile<int>(
                          value: existingBay.bayNumber,
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  existingBay.name,
                                  style: AppTypography.labelMedium(
                                    color: isOccupied
                                        ? AppColors.danger
                                        : isMaintenance
                                            ? AppColors.warning
                                            : (isDark
                                                ? AppColors.textPrimaryDark
                                                : AppColors.graphitePrimary),
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (isOccupied)
                                StatusBadge.danger('OCCUPIED')
                              else if (isMaintenance)
                                StatusBadge.warning('MAINTENANCE')
                              else
                                StatusBadge.success('AVAILABLE'),
                            ],
                          ),
                          subtitle: isOccupied && existingBay.vehiclePlate != null
                              ? Text(
                                  'Current: ${existingBay.vehiclePlate} (${existingBay.currentOrderNumber ?? ''})',
                                  style: const TextStyle(fontSize: 12),
                                )
                              : isMaintenance
                                  ? const Text(
                                      'Bay locked for maintenance',
                                      style: TextStyle(fontSize: 12),
                                    )
                                  : null,
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    key: const Key('btn_confirm_bay_assign'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentRed,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(48),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSpacing.roundedSmall,
                      ),
                    ),
                    onPressed: !canConfirm
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            Navigator.pop(ctx);
                            try {
                              await _bayRepo.assignBay(
                                serviceOrderId: order.id,
                                bayNumber: selectedBayNum,
                              );
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Successfully assigned ${order.orderNumber} to Bay 0$selectedBayNum',
                                    ),
                                    backgroundColor: AppColors.success,
                                  ),
                                );
                                _loadFloorData();
                              }
                            } catch (e) {
                              if (mounted) {
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e
                                          .toString()
                                          .replaceAll('Exception: ', ''),
                                    ),
                                    backgroundColor: AppColors.danger,
                                  ),
                                );
                              }
                            }
                          },
                    child: const Text(
                      'CONFIRM BAY ASSIGNMENT',
                      style: TextStyle(fontWeight: FontWeight.bold),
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

  void _navigateToRoute(String route) {
    if (GoRouter.maybeOf(context) != null) {
      context.go(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          if (widget.initialBays != null) {
            _refreshOperationsOnly();
          } else {
            _loadFloorData(silent: true);
          }
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final totalBays = _bays.length;
    final occupiedCount = _bays.where((b) => b.isOccupied).length;
    final pct = totalBays > 0 ? ((occupiedCount / totalBays) * 100).round() : 0;
    final telemetryNotice = totalBays > 0
        ? '$occupiedCount/$totalBays BAYS ACTIVE ($pct%)'
        : 'NO BAYS CONFIGURED';

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Dispatch',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 2,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        i,
        currentIndex: 2,
      ),
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: telemetryNotice,
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: _loadFloorData,
          tooltip: 'Refresh Floor Telemetry',
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.danger,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      Text(_errorMessage!, style: TextStyle(color: textColor)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                        onPressed: _loadFloorData,
                        child: const Text('RETRY'),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadFloorData,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 18.0,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1040),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AdminFloorHeaderCard(
                              occupiedCount: occupiedCount,
                              totalBays: totalBays,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'PHYSICAL WORKSHOP BAYS',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            AdminWorkshopBaysGrid(
                              bays: _bays,
                              togglingBayIds: _togglingBayIds,
                              undispatchedOrderIds: _undispatchedOrderIds,
                              isInitializingBays: _isInitializingBays,
                              onInitializeBays: _initializeDefaultBays,
                              onToggleMaintenance: _toggleBayMaintenance,
                              onDispatchBay: _openDispatchModalForBay,
                              onOpenInspectionReview: (orderId) =>
                                  _navigateToRoute(
                                '${RoutePaths.adminInspectionReview}?orderId=$orderId',
                              ),
                              onOpenEstimateBuilder: (orderId) =>
                                  _navigateToRoute(
                                '${RoutePaths.adminEstimateBuilder}?orderId=$orderId',
                              ),
                              onOpenPartRequests: () =>
                                  _navigateToRoute(RoutePaths.adminPartRequests),
                              onOpenQualityControl: () =>
                                  _navigateToRoute(RoutePaths.adminQualityControl),
                              onOpenInvoices: () =>
                                  _navigateToRoute(RoutePaths.adminInvoices),
                              onOpenHandover: () =>
                                  _navigateToRoute(RoutePaths.adminHandover),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              'UNASSIGNED / AWAITING BAY DISPATCH (${_unassignedOrders.length})',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            AdminUnassignedQueueSection(
                              orders: _unassignedOrders,
                              undispatchedOrderIds: _undispatchedOrderIds,
                              onAssignBay: _showAssignBayModal,
                              onDispatchOrder: _openDispatchModal,
                              onOpenEstimateBuilder: (orderId) => context.go(
                                '${RoutePaths.adminEstimateBuilder}?orderId=$orderId',
                              ),
                            ),
                            const SizedBox(height: 24),
                            AdminAssistanceRequestsSection(
                              requests: _assistanceRequests,
                              mutatingItemIds: _mutatingItemIds,
                              onAssignHelper: _assignHelperForAssistance,
                              onResolveRequest: _resolveAssistanceRequest,
                            ),
                            const SizedBox(height: 24),
                            AdminAdditionalFindingsSection(
                              findings: _additionalFindings,
                              mutatingItemIds: _mutatingItemIds,
                              onMarkReviewed: (f) =>
                                  _updateFindingStatus(f, 'reviewed'),
                              onOpenReviewEstimate: (f) => _navigateToRoute(
                                '${RoutePaths.adminInspectionReview}?orderId=${f.serviceOrderId}',
                              ),
                              onDismiss: (f) =>
                                  _updateFindingStatus(f, 'dismissed'),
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
