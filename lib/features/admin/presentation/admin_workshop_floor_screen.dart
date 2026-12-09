import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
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
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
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
            undispatched = await _fetchUndispatchedOrderIds(client, inProgressIds);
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
          if (mounted) {
            setState(() => _mechanics = mechOptions);
          }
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
      if (mounted) {
        setState(() => _mutatingItemIds.remove(req.id));
      }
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
      if (mounted) {
        setState(() => _mutatingItemIds.remove(req.id));
      }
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
            backgroundColor: newStatus == 'dismissed'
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
              'Failed to update finding: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _mutatingItemIds.remove(finding.id));
      }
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
      if (mounted) {
        setState(() => _togglingBayIds.remove(bay.id));
      }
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
      builder: (ctx) => DispatchOperationsModal(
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
                      final target = _bays
                          .where((b) => b.bayNumber == val)
                          .firstOrNull;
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
                            _buildFloorHeader(
                              isDark,
                              textColor,
                              occupiedCount,
                              totalBays,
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
                            _buildBaysGrid(isDark, textColor),
                            const SizedBox(height: 24),
                            Text(
                              'UNASSIGNED / AWAITING BAY DISPATCH (${_unassignedOrders.length})',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildUnassignedQueue(isDark, textColor),
                            const SizedBox(height: 24),
                            _buildAssistanceRequestsSection(isDark, textColor),
                            const SizedBox(height: 24),
                            _buildAdditionalFindingsSection(isDark, textColor),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _buildFloorHeader(
    bool isDark,
    Color textColor,
    int occupiedCount,
    int totalBays,
  ) {
    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 600;

          final iconWidget = Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.accentRed.withValues(alpha: 0.1),
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: const Icon(
              Icons.precision_manufacturing,
              color: AppColors.accentRed,
              size: 28,
            ),
          );

          final badgeWidget = Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: occupiedCount > 0 ? AppColors.warning : AppColors.success,
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: Text(
              totalBays > 0
                  ? '$occupiedCount / $totalBays OCCUPIED'
                  : '0 BAYS INITIALIZED',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 11,
              ),
            ),
          );

          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        iconWidget,
                        const SizedBox(width: 12),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'WORKSHOP OPERATIONS CONSOLE',
                                style: AppTypography.headlineSmall(
                                  color: textColor,
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.success,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'LIVE DISPATCH',
                                    style: AppTypography.telemetrySmall(
                                      color: AppColors.success,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    badgeWidget,
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Physical bay allocation, conflict detection, and live workload dispatch.',
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            );
          }

          return Row(
            children: [
              iconWidget,
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            'PITMATE BAY OPERATIONS CONSOLE',
                            style: AppTypography.headlineMedium(color: textColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'LIVE',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.success,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Physical bay allocation, conflict detection, and live workload dispatch.',
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              badgeWidget,
            ],
          );
        },
      ),
    );
  }

  void _navigateToRoute(String route) {
    if (GoRouter.maybeOf(context) != null) {
      context.go(route);
    }
  }

  Widget _buildBayQuickActions(WorkshopBayModel bay) {
    final status = (bay.currentOrderStatus ?? '').toLowerCase();
    final orderId = bay.currentServiceOrderId;
    if (orderId == null || orderId.isEmpty) {
      return const SizedBox.shrink();
    }

    if (status == 'estimate_approved') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          key: Key('btn_dispatch_bay_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('DISPATCH OPERATIONS'),
          onPressed: () => _openDispatchModalForBay(bay),
        ),
      );
    }

    if (status == 'in_progress') {
      final hasUndispatched = _undispatchedOrderIds.contains(orderId);
      if (hasUndispatched) {
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: Key('btn_bay_action_${bay.bayNumber}'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
              ),
              icon: const Icon(Icons.fact_check_outlined, size: 16),
              label: const Text('INSPECTION REVIEW'),
              onPressed: () => _navigateToRoute(
                '${RoutePaths.adminInspectionReview}?orderId=$orderId',
              ),
            ),
            ElevatedButton.icon(
              key: Key('btn_dispatch_bay_${bay.bayNumber}'),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('DISPATCH SUPPLEMENTARY'),
              onPressed: () => _openDispatchModalForBay(bay),
            ),
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            key: Key('status_repair_active_${bay.bayNumber}'),
            child: StatusBadge.success(
              'REPAIR ACTIVE',
              icon: Icons.build_circle_outlined,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                key: Key('btn_bay_parts_${bay.bayNumber}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.handyman_outlined, size: 16),
                label: const Text('PART REQUESTS'),
                onPressed: () => _navigateToRoute(RoutePaths.adminPartRequests),
              ),
              OutlinedButton.icon(
                key: Key('btn_bay_action_${bay.bayNumber}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                ),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('INSPECTION'),
                onPressed: () => _navigateToRoute(
                  '${RoutePaths.adminInspectionReview}?orderId=$orderId',
                ),
              ),
            ],
          ),
        ],
      );
    }

    if (status == 'qc_pending') {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.info,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.verified_outlined, size: 16),
          label: const Text('QUALITY CONTROL'),
          onPressed: () => _navigateToRoute(RoutePaths.adminQualityControl),
        ),
      );
    }

    if (status == 'completed') {
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ElevatedButton.icon(
            key: Key('btn_bay_action_${bay.bayNumber}'),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(44, 44),
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined, size: 16),
            label: const Text('INVOICES'),
            onPressed: () => _navigateToRoute(RoutePaths.adminInvoices),
          ),
          OutlinedButton.icon(
            key: Key('btn_bay_handover_${bay.bayNumber}'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.key_outlined, size: 16),
            label: const Text('HANDOVER'),
            onPressed: () => _navigateToRoute(RoutePaths.adminHandover),
          ),
        ],
      );
    }

    if (status == 'closed') {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
          ),
          icon: const Icon(Icons.key_outlined, size: 16),
          label: const Text('VEHICLE HANDOVER'),
          onPressed: () => _navigateToRoute(RoutePaths.adminHandover),
        ),
      );
    }

    // Default for intake_pending, inspection_*, estimate_pending, estimate_rejected
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ElevatedButton.icon(
          key: Key('btn_bay_action_${bay.bayNumber}'),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(44, 44),
            backgroundColor: AppColors.info,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: AppSpacing.roundedSmall,
            ),
          ),
          icon: const Icon(Icons.fact_check_outlined, size: 16),
          label: const Text('INSPECTION REVIEW'),
          onPressed: () => _navigateToRoute(
            '${RoutePaths.adminInspectionReview}?orderId=$orderId',
          ),
        ),
        if (status == 'estimate_pending' || status == 'estimate_rejected')
          OutlinedButton.icon(
            key: Key('btn_bay_estimate_${bay.bayNumber}'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.calculate_outlined, size: 16),
            label: const Text('ESTIMATE'),
            onPressed: () => _navigateToRoute(
              '${RoutePaths.adminEstimateBuilder}?orderId=$orderId',
            ),
          ),
      ],
    );
  }

  Widget _buildBaysGrid(bool isDark, Color textColor) {
    if (_bays.isEmpty) {
      return PitCard(
        accentBorderLeft: AppColors.warning,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.warehouse_outlined,
                    color: AppColors.warning,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'No workshop bays configured yet.',
                          style: AppTypography.headlineSmall(color: textColor),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Initialize the 5 standard PitMate service bays to enable bay check-ins and technician job dispatch.',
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
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                key: const Key('btn_initialize_bays'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                ),
                icon: _isInitializingBays
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.add_business_outlined, size: 18),
                label: Text(
                  _isInitializingBays
                      ? 'INITIALIZING BAYS...'
                      : 'INITIALIZE 5 WORKSHOP BAYS',
                ),
                onPressed: _isInitializingBays ? null : _initializeDefaultBays,
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 700 ? 3 : 1;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: _bays.map((bay) {
            final cardWidth = constraints.maxWidth > 700
                ? (constraints.maxWidth - (crossAxisCount - 1) * 12) /
                    crossAxisCount
                : constraints.maxWidth;
            final isToggling = _togglingBayIds.contains(bay.id);

            return SizedBox(
              width: cardWidth,
              child: PitCard(
                accentBorderLeft: bay.isOccupied
                    ? AppColors.accentRed
                    : bay.isMaintenance
                        ? AppColors.warning
                        : AppColors.success,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            bay.name.toUpperCase(),
                            style: AppTypography.labelLarge(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (bay.isOccupied)
                          StatusBadge.danger('OCCUPIED')
                        else if (bay.isMaintenance)
                          StatusBadge.warning('MAINTENANCE')
                        else
                          StatusBadge.success('AVAILABLE'),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (bay.isOccupied) ...[
                      Row(
                        children: [
                          const Icon(
                            Icons.directions_car,
                            size: 16,
                            color: AppColors.accentRed,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              bay.vehiclePlate ?? 'Vehicle Assigned',
                              style: AppTypography.headlineSmall(
                                color: textColor,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        bay.vehicleModel ?? 'Vehicle Assigned',
                        style: AppTypography.bodySmall(
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Order: ${bay.currentOrderNumber ?? ''} (${(bay.currentOrderStatus ?? 'active').replaceAll('_', ' ')})',
                        style: AppTypography.telemetrySmall(
                          color: isDark
                              ? AppColors.textMutedDark
                              : AppColors.textMutedLight,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildBayQuickActions(bay),
                    ] else ...[
                      Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          bay.isMaintenance
                              ? 'Bay is in maintenance mode and excluded from intake.'
                              : 'Ready to receive next vehicle operation.',
                          style: AppTypography.bodySmall(
                            color: isDark
                                ? AppColors.textMutedDark
                                : AppColors.textMutedLight,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: Key('btn_toggle_maintenance_${bay.bayNumber}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: bay.isMaintenance
                                ? AppColors.success
                                : AppColors.warning,
                            side: BorderSide(
                              color: bay.isMaintenance
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                          onPressed: isToggling
                              ? null
                              : () => _toggleBayMaintenance(bay),
                          icon: isToggling
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Icon(
                                  bay.isMaintenance
                                      ? Icons.check_circle_outline
                                      : Icons.build_outlined,
                                  size: 16,
                                ),
                          label: Text(
                            bay.isMaintenance
                                ? 'SET AVAILABLE'
                                : 'SET MAINTENANCE',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildUnassignedQueue(bool isDark, Color textColor) {
    if (_unassignedOrders.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Center(
            child: Text(
              'No vehicles currently waiting for bay assignment.',
              style: AppTypography.bodyMedium(
                color: isDark
                    ? AppColors.textMutedDark
                    : AppColors.textMutedLight,
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: _unassignedOrders.map((order) {
        final canDispatch = order.status == 'estimate_approved' ||
            (order.status == 'in_progress' &&
                _undispatchedOrderIds.contains(order.id));
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PitCard(
            child: LayoutBuilder(
              builder: (context, c) {
                final isCompact = c.maxWidth < 540;
                final iconBox = Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  child: const Icon(Icons.car_repair, size: 24),
                );

                final detailsCol = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.orderNumber} • ${order.vehicleDescription}',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Customer: ${order.customerName ?? 'Walk-in'} • Status: ${order.status}',
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                );

                final actionButtons = Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: Key('btn_assign_bay_${order.id}'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.login, size: 16),
                      label: const Text('ASSIGN BAY'),
                      onPressed: () => _showAssignBayModal(order),
                    ),
                    if (canDispatch)
                      ElevatedButton.icon(
                        key: Key('btn_dispatch_ops_${order.id}'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: AppColors.accentRed,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppSpacing.roundedSmall,
                          ),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: Text(
                          order.status == 'in_progress'
                              ? 'DISPATCH SUPPLEMENTARY'
                              : 'DISPATCH OPERATIONS',
                        ),
                        onPressed: () => _openDispatchModal(order),
                      ),
                  ],
                );

                if (isCompact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          iconBox,
                          const SizedBox(width: 12),
                          Expanded(child: detailsCol),
                        ],
                      ),
                      const SizedBox(height: 10),
                      actionButtons,
                    ],
                  );
                }

                return Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(child: detailsCol),
                    const SizedBox(width: 12),
                    actionButtons,
                  ],
                );
              },
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAssistanceRequestsSection(bool isDark, Color textColor) {
    final activeRequests =
        _assistanceRequests.where((r) => !r.isResolved).toList();
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      key: const Key('section_assistance_requests'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'FLOOR ASSISTANCE REQUESTS (${activeRequests.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (activeRequests.isNotEmpty)
              StatusBadge.warning('${activeRequests.length} ACTIVE'),
          ],
        ),
        const SizedBox(height: 10),
        if (activeRequests.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No active floor assistance requests.',
                  style: AppTypography.bodyMedium(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
              ),
            ),
          )
        else
          ...activeRequests.map((req) {
            final isMutating = _mutatingItemIds.contains(req.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('assistance_card_${req.id}'),
                accentBorderLeft:
                    req.isAccepted ? AppColors.info : AppColors.warning,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              req.orderNumber ?? 'Service Order',
                              style: AppTypography.labelLarge(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (req.vehiclePlate != null &&
                                req.vehiclePlate!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.plateBackground,
                                  borderRadius: AppSpacing.roundedSmall,
                                  border: Border.all(
                                    color: AppColors.borderStrongDark,
                                  ),
                                ),
                                child: Text(
                                  req.vehiclePlate!,
                                  style: AppTypography.telemetrySmall(
                                    color: AppColors.plateText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (req.assignedBay != null &&
                                req.assignedBay!.isNotEmpty)
                              StatusBadge.info(req.assignedBay!),
                          ],
                        ),
                        req.isAccepted
                            ? StatusBadge.info('ACCEPTED')
                            : StatusBadge.warning('PENDING'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      req.taskTitle ?? 'Operation Task',
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Requested by: ${req.requesterName ?? 'Mechanic'}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Reason: ${req.reason}',
                      style: AppTypography.bodyMedium(color: textColor),
                    ),
                    if (req.helperName != null &&
                        req.helperName!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Assigned Helper: ${req.helperName}',
                        style: AppTypography.bodySmall(
                          color: AppColors.info,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: Key('btn_assign_helper_${req.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: isMutating
                              ? null
                              : () => _assignHelperForAssistance(req),
                          icon: const Icon(Icons.person_add_outlined, size: 16),
                          label: const Text('ASSIGN HELPER'),
                        ),
                        ElevatedButton.icon(
                          key: Key('btn_resolve_assistance_${req.id}'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: isMutating
                              ? null
                              : () => _resolveAssistanceRequest(req),
                          icon: const Icon(Icons.check_circle_outline, size: 16),
                          label: const Text('MARK RESOLVED'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  StatusBadge _severityBadge(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
      case 'critical':
        return StatusBadge.danger(severity.toUpperCase());
      case 'low':
        return StatusBadge.info(severity.toUpperCase());
      case 'medium':
      default:
        return StatusBadge.warning(severity.toUpperCase());
    }
  }

  Widget _buildAdditionalFindingsSection(bool isDark, Color textColor) {
    final activeFindings =
        _additionalFindings.where((f) => !f.isResolved).toList();
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      key: const Key('section_additional_findings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'ACTIVE ADDITIONAL FINDINGS (${activeFindings.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (activeFindings.isNotEmpty)
              StatusBadge.danger('${activeFindings.length} OPEN'),
          ],
        ),
        const SizedBox(height: 10),
        if (activeFindings.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Text(
                  'No active mid-repair additional findings.',
                  style: AppTypography.bodyMedium(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
              ),
            ),
          )
        else
          ...activeFindings.map((finding) {
            final isMutating = _mutatingItemIds.contains(finding.id);
            final isReviewed = finding.status == 'reviewed';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('finding_card_${finding.id}'),
                accentBorderLeft: isReviewed ? AppColors.info : AppColors.danger,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              finding.orderNumber ?? 'Service Order',
                              style: AppTypography.labelLarge(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (finding.vehiclePlate != null &&
                                finding.vehiclePlate!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.plateBackground,
                                  borderRadius: AppSpacing.roundedSmall,
                                  border: Border.all(
                                    color: AppColors.borderStrongDark,
                                  ),
                                ),
                                child: Text(
                                  finding.vehiclePlate!,
                                  style: AppTypography.telemetrySmall(
                                    color: AppColors.plateText,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            if (finding.assignedBay != null &&
                                finding.assignedBay!.isNotEmpty)
                              StatusBadge.info(finding.assignedBay!),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _severityBadge(finding.severity),
                            isReviewed
                                ? StatusBadge.info('REVIEWED')
                                : StatusBadge.warning(finding.status.toUpperCase()),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      finding.title,
                      style: AppTypography.labelLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${finding.taskTitle != null && finding.taskTitle!.isNotEmpty ? 'Task: ${finding.taskTitle} • ' : ''}Reported by: ${finding.reportedByName ?? 'Mechanic'}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      finding.description,
                      style: AppTypography.bodyMedium(color: textColor),
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!isReviewed)
                          OutlinedButton.icon(
                            key: Key('btn_review_finding_${finding.id}'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(44, 44),
                            ),
                            onPressed: isMutating
                                ? null
                                : () => _updateFindingStatus(
                                      finding,
                                      'reviewed',
                                    ),
                            icon: const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('MARK REVIEWED'),
                          ),
                        ElevatedButton.icon(
                          key: Key('btn_open_finding_review_${finding.id}'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            backgroundColor: AppColors.info,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _navigateToRoute(
                            '${RoutePaths.adminInspectionReview}?orderId=${finding.serviceOrderId}',
                          ),
                          icon: const Icon(Icons.fact_check_outlined, size: 16),
                          label: const Text('OPEN REVIEW / ESTIMATE'),
                        ),
                        OutlinedButton.icon(
                          key: Key('btn_dismiss_finding_${finding.id}'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: AppColors.danger,
                            side: const BorderSide(color: AppColors.danger),
                          ),
                          onPressed: isMutating
                              ? null
                              : () => _updateFindingStatus(finding, 'dismissed'),
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('DISMISS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }
}
