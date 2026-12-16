import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_part_request_cards.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Part Requests Management Screen for fulfilling floor part requests
/// and auditing recorded part usage & returns.
///
/// Data flow: `_loadRequests` fetches pending/all part requests, live available
/// balances from `inventory_balances`, and consumption logs via
/// `PartOperationsRepository`, then renders cards from `admin_part_request_cards.dart`.
class AdminPartRequestsScreen extends ConsumerStatefulWidget {
  const AdminPartRequestsScreen({
    super.key,
    this.partOperationsRepository,
    this.initialRequests,
    this.initialConsumptions,
    this.consumptionsLoaderOverride,
    this.initialAvailableStockByPartId,
  });

  final PartOperationsRepository? partOperationsRepository;
  final List<PartRequestModel>? initialRequests;
  final List<ServiceTaskPartConsumptionModel>? initialConsumptions;
  final Future<List<ServiceTaskPartConsumptionModel>> Function()?
      consumptionsLoaderOverride;
  final Map<String, int>? initialAvailableStockByPartId;

  @override
  ConsumerState<AdminPartRequestsScreen> createState() =>
      _AdminPartRequestsScreenState();
}

class _AdminPartRequestsScreenState
    extends ConsumerState<AdminPartRequestsScreen> {
  late final PartOperationsRepository _opsRepo;
  bool _isLoading = true;
  List<PartRequestModel> _requests = [];
  List<ServiceTaskPartConsumptionModel> _consumptions = [];
  Map<String, int> _availableStockByPartId = {};
  String _statusFilter = 'pending';

  @override
  void initState() {
    super.initState();
    _opsRepo = widget.partOperationsRepository ?? PartOperationsRepository();
    if (widget.initialAvailableStockByPartId != null) {
      _availableStockByPartId = Map<String, int>.from(
        widget.initialAvailableStockByPartId!,
      );
    }
    if (widget.initialConsumptions != null) {
      _consumptions = List<ServiceTaskPartConsumptionModel>.from(
        widget.initialConsumptions!,
      );
    }
    if (widget.initialRequests != null) {
      _requests = _applyFilter(widget.initialRequests!);
      _isLoading = false;
      if (widget.consumptionsLoaderOverride != null ||
          widget.partOperationsRepository != null ||
          _tryGetClient() != null) {
        _loadConsumptionsOnly();
      }
    } else {
      _loadRequests();
    }
  }

  List<PartRequestModel> _applyFilter(List<PartRequestModel> items) {
    if (_statusFilter == 'all') return List<PartRequestModel>.from(items);
    return items.where((r) => r.status == _statusFilter).toList();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool _isTerminalRequest(PartRequestModel request) {
    return request.status == 'fulfilled' ||
        request.status == 'rejected' ||
        request.status == 'unavailable' ||
        request.remainingQuantity <= 0;
  }

  Future<List<ServiceTaskPartConsumptionModel>>
      _fetchConsumptionsSafely() async {
    if (widget.consumptionsLoaderOverride != null) {
      try {
        return await widget.consumptionsLoaderOverride!();
      } catch (_) {
        return List<ServiceTaskPartConsumptionModel>.from(_consumptions);
      }
    }
    if (widget.partOperationsRepository != null || _tryGetClient() != null) {
      try {
        return await _opsRepo.fetchAllConsumptions();
      } catch (_) {
        return List<ServiceTaskPartConsumptionModel>.from(_consumptions);
      }
    }
    return List<ServiceTaskPartConsumptionModel>.from(
      widget.initialConsumptions ?? _consumptions,
    );
  }

  Future<void> _loadConsumptionsOnly() async {
    final loadedConsumptions = await _fetchConsumptionsSafely();
    if (!mounted) return;
    setState(() => _consumptions = loadedConsumptions);
  }

  Future<void> _loadRequests() async {
    final client = _tryGetClient();

    if (widget.partOperationsRepository == null && client == null) {
      final loadedConsumptions = await _fetchConsumptionsSafely();
      if (!mounted) return;
      setState(() {
        if (widget.initialRequests != null) {
          _requests = _applyFilter(widget.initialRequests!);
        }
        _consumptions = loadedConsumptions;
        _isLoading = false;
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      final reqs = await _opsRepo.fetchRequests(status: _statusFilter);
      final stockMap = Map<String, int>.from(
        widget.initialAvailableStockByPartId ?? const {},
      );
      if (client != null) {
        try {
          final balRes = await client
              .from('inventory_balances')
              .select('part_id, quantity_available');
          for (final row in (balRes as List)) {
            final map = row as Map<String, dynamic>;
            final partId = map['part_id'] as String?;
            final available = (map['quantity_available'] as num?)?.toInt();
            if (partId != null && available != null) {
              stockMap[partId] = available;
            }
          }
        } catch (_) {}
      }
      final consumptions = await _fetchConsumptionsSafely();

      if (mounted) {
        setState(() {
          _requests = reqs;
          _availableStockByPartId = stockMap;
          _consumptions = consumptions;
          _isLoading = false;
        });
      }
    } catch (_) {
      final consumptions = await _fetchConsumptionsSafely();
      if (mounted) {
        setState(() {
          _requests = [];
          _consumptions = consumptions;
          _isLoading = false;
        });
      }
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 6,
    );
  }

  Future<void> _fulfillRequest(PartRequestModel request, int qty) async {
    if (_isTerminalRequest(request)) return;
    if (qty < 1 || qty > request.remainingQuantity) return;

    try {
      await _opsRepo.fulfillRequest(
        requestId: request.id,
        quantityToFulfill: qty,
      );
      await _loadRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Issued $qty units of ${request.partSku ?? "part"} to floor.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      showPitErrorDialog(
        context,
        title: 'FULFILLMENT FAILED',
        message: e.toString().replaceAll('Exception: ', ''),
        hint:
            'Check warehouse on-hand stock and safety reserve quantities before issuing.',
      );
    }
  }

  Future<void> _rejectRequest(PartRequestModel request) async {
    if (_isTerminalRequest(request)) return;
    try {
      await _opsRepo.rejectRequest(
        requestId: request.id,
        reason: 'Rejected by admin',
      );
      await _loadRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Rejected request for ${request.partSku ?? "part"}.',
            ),
            backgroundColor: AppColors.warning,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      showPitErrorDialog(
        context,
        title: 'REJECT FAILED',
        message: e.toString().replaceAll('Exception: ', ''),
      );
    }
  }

  Future<void> _openCustomFulfillDialog(PartRequestModel request) async {
    if (_isTerminalRequest(request)) return;
    final availableStock = _availableStockByPartId[request.partId];

    final confirmedQty = await showDialog<int>(
      context: context,
      builder: (_) => CustomFulfillPartDialog(
        request: request,
        availableStock: availableStock,
      ),
    );

    if (confirmedQty != null && confirmedQty > 0 && mounted) {
      await _fulfillRequest(request, confirmedQty);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _requests.where((r) => r.isPending).length;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Floor Part Coordination',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 6,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: '$pendingCount PENDING FLOOR REQUESTS',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh Requests',
          onPressed: _loadRequests,
        ),
      ],
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'FILTER:',
                      style: AppTypography.labelLarge()
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                    ChoiceChip(
                      label: const Text('PENDING'),
                      selected: _statusFilter == 'pending',
                      onSelected: (val) {
                        if (val) {
                          setState(() => _statusFilter = 'pending');
                          _loadRequests();
                        }
                      },
                    ),
                    ChoiceChip(
                      label: const Text('ALL REQUESTS'),
                      selected: _statusFilter == 'all',
                      onSelected: (val) {
                        if (val) {
                          setState(() => _statusFilter = 'all');
                          _loadRequests();
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40.0),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_requests.isEmpty)
                  PitCard(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 36.0),
                      child: Center(
                        child: Column(
                          children: [
                            const Icon(
                              Icons.done_all,
                              size: 48,
                              color: AppColors.success,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'No pending floor requests at this time.',
                              style: AppTypography.headlineSmall(),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  Column(
                    children: _requests
                        .map(
                          (r) => AdminPartRequestCard(
                            request: r,
                            isTerminal: _isTerminalRequest(r),
                            availableStock: _availableStockByPartId[r.partId],
                            onReject: () => _rejectRequest(r),
                            onCustomQty: () => _openCustomFulfillDialog(r),
                            onIssueFullRemaining: () =>
                                _fulfillRequest(r, r.remainingQuantity),
                          ),
                        )
                        .toList(),
                  ),
                const SizedBox(height: 24),
                AdminPartConsumptionsSection(consumptions: _consumptions),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
