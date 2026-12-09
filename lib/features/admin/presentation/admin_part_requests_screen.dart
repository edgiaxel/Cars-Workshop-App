import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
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
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Part Requests Management Screen (UI-A13).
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

  Future<List<ServiceTaskPartConsumptionModel>> _fetchConsumptionsSafely() async {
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
    setState(() {
      _consumptions = loadedConsumptions;
    });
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
      builder: (ctx) => _CustomFulfillPartDialog(
        request: request,
        availableStock: availableStock,
      ),
    );

    if (confirmedQty != null && confirmedQty > 0 && mounted) {
      await _fulfillRequest(request, confirmedQty);
    }
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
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
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding:
                const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 960),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Status Filter Row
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
                            .map((r) => _buildRequestCard(r, isDark, textColor))
                            .toList(),
                      ),

                    const SizedBox(height: 24),
                    _buildConsumptionsSection(isDark, textColor),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestCard(
    PartRequestModel request,
    bool isDark,
    Color textColor,
  ) {
    final isTerminal = _isTerminalRequest(request);
    final availableStock = _availableStockByPartId[request.partId];
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final badgeColor = request.isPending
        ? AppColors.warning
        : request.isFulfilled
            ? AppColors.success
            : (request.isRejected || request.status == 'unavailable')
                ? AppColors.danger
                : AppColors.info;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: PitCard(
        key: Key('part_request_card_${request.id}'),
        accentBorderLeft: badgeColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.handyman_outlined,
                      size: 20,
                      color: AppColors.accentRed,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      request.partSku ?? 'PART',
                      style: AppTypography.labelLarge(color: AppColors.accentRed)
                          .copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                StatusBadge(
                  label: request.status.replaceAll('_', ' ').toUpperCase(),
                  color: badgeColor,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              request.partName ?? 'Requested Item',
              style: AppTypography.bodyMedium(color: textColor)
                  .copyWith(fontWeight: FontWeight.w600),
            ),
            if ((request.orderNumber != null &&
                    request.orderNumber!.isNotEmpty) ||
                (request.vehiclePlate != null &&
                    request.vehiclePlate!.isNotEmpty) ||
                (request.taskTitle != null &&
                    request.taskTitle!.isNotEmpty)) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (request.orderNumber != null &&
                      request.orderNumber!.isNotEmpty)
                    Text(
                      request.orderNumber!,
                      style: AppTypography.telemetrySmall(
                        color: AppColors.info,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (request.vehiclePlate != null &&
                      request.vehiclePlate!.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.plateBackground,
                        borderRadius: AppSpacing.roundedSmall,
                        border: Border.all(color: AppColors.borderStrongDark),
                      ),
                      child: Text(
                        request.vehiclePlate!,
                        style: AppTypography.telemetrySmall(
                          color: AppColors.plateText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (request.taskTitle != null &&
                      request.taskTitle!.isNotEmpty)
                    Text(
                      'Task: ${request.taskTitle!}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                Text(
                  'Requested: ${request.quantityRequested} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall(color: textColor),
                ),
                Text(
                  'Fulfilled: ${request.quantityFulfilled} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall(color: AppColors.success),
                ),
                Text(
                  'Remaining: ${request.remainingQuantity} ${request.partUnit ?? "pcs"}',
                  style: AppTypography.bodySmall().copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                  ),
                ),
                if (availableStock != null)
                  Text(
                    'In Stock: $availableStock ${request.partUnit ?? "pcs"}',
                    style: AppTypography.bodySmall(
                      color: availableStock > 0
                          ? AppColors.info
                          : AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            if (request.notes != null && request.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Note: ${request.notes!}',
                style: AppTypography.bodySmall(color: subtextColor),
              ),
            ],
            const Divider(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Tech: ${request.requestedByName ?? "Assigned Tech"}',
                  style: AppTypography.bodySmall(color: subtextColor),
                ),
                if (!isTerminal &&
                    (request.isPending || request.isPartiallyFulfilled))
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        key: Key('btn_reject_part_${request.id}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.accentRed,
                        ),
                        onPressed: () => _rejectRequest(request),
                        child: const Text('REJECT'),
                      ),
                      OutlinedButton(
                        key: Key('btn_custom_qty_part_${request.id}'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: () => _openCustomFulfillDialog(request),
                        child: const Text('CUSTOM QTY'),
                      ),
                      ElevatedButton(
                        key: Key('btn_issue_part_${request.id}'),
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: (availableStock != null &&
                                availableStock < request.remainingQuantity)
                            ? null
                            : () => _fulfillRequest(
                                  request,
                                  request.remainingQuantity,
                                ),
                        child: Text('ISSUE ${request.remainingQuantity}'),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConsumptionsSection(bool isDark, Color textColor) {
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Column(
      key: const Key('section_part_consumptions'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'RECORDED PART USAGE & RETURNS (${_consumptions.length})',
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_consumptions.isNotEmpty)
              StatusBadge.info('${_consumptions.length} ENTRIES'),
          ],
        ),
        const SizedBox(height: 10),
        if (_consumptions.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No part usage or return entries recorded yet.',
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
          ..._consumptions.map((entry) {
            final unit = entry.partUnit ?? 'pcs';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                key: Key('consumption_card_${entry.id}'),
                accentBorderLeft: entry.quantityReturned > 0
                    ? AppColors.warning
                    : AppColors.success,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              entry.partName ?? entry.partSku ?? 'Part',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (entry.partSku != null &&
                                entry.partSku!.isNotEmpty)
                              StatusBadge.info(entry.partSku!),
                          ],
                        ),
                        Text(
                          _formatTimestamp(entry.createdAt),
                          style: AppTypography.telemetrySmall(
                            color: subtextColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (entry.orderNumber != null &&
                            entry.orderNumber!.isNotEmpty)
                          Text(
                            entry.orderNumber!,
                            style: AppTypography.telemetrySmall(
                              color: AppColors.accentRed,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        if (entry.vehiclePlate != null &&
                            entry.vehiclePlate!.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.plateBackground,
                              borderRadius: AppSpacing.roundedSmall,
                              border:
                                  Border.all(color: AppColors.borderStrongDark),
                            ),
                            child: Text(
                              entry.vehiclePlate!,
                              style: AppTypography.telemetrySmall(
                                color: AppColors.plateText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        if (entry.taskTitle != null &&
                            entry.taskTitle!.isNotEmpty)
                          Text(
                            'Task: ${entry.taskTitle!}',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Issued: ${entry.quantityIssued} $unit',
                          style: AppTypography.bodySmall(color: subtextColor),
                        ),
                        Text(
                          'Consumed: ${entry.quantityConsumed} $unit',
                          style: AppTypography.bodySmall(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Returned: ${entry.quantityReturned} $unit',
                          style: AppTypography.bodySmall(
                            color: entry.quantityReturned > 0
                                ? AppColors.warning
                                : subtextColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Recorded by: ${entry.recordedByName ?? "Mechanic"}',
                      style: AppTypography.bodySmall(color: subtextColor),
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

class _CustomFulfillPartDialog extends StatefulWidget {
  const _CustomFulfillPartDialog({
    required this.request,
    required this.availableStock,
  });

  final PartRequestModel request;
  final int? availableStock;

  @override
  State<_CustomFulfillPartDialog> createState() =>
      _CustomFulfillPartDialogState();
}

class _CustomFulfillPartDialogState extends State<_CustomFulfillPartDialog> {
  late final TextEditingController _qtyController;

  int get _maxAllowed => widget.availableStock != null
      ? math.min(widget.request.remainingQuantity, widget.availableStock!)
      : widget.request.remainingQuantity;

  @override
  void initState() {
    super.initState();
    final initialQty =
        _maxAllowed > 0 ? _maxAllowed : widget.request.remainingQuantity;
    _qtyController = TextEditingController(text: initialQty.toString());
  }

  @override
  void dispose() {
    _qtyController.dispose();
    super.dispose();
  }

  String? _validateQty(String raw) {
    final qty = int.tryParse(raw.trim());
    if (qty == null || qty < 1) {
      return 'Enter a quantity between 1 and ${widget.request.remainingQuantity}.';
    }
    if (qty > widget.request.remainingQuantity) {
      return 'Cannot exceed remaining requested quantity (${widget.request.remainingQuantity}).';
    }
    if (widget.availableStock != null && qty > widget.availableStock!) {
      return 'Cannot exceed available warehouse stock (${widget.availableStock}).';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final errorText = _validateQty(_qtyController.text);
    final request = widget.request;
    final availableStock = widget.availableStock;

    return AlertDialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      title: Text(
        'FULFILL PART REQUEST',
        style: AppTypography.headlineSmall().copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Part: ${request.partName ?? request.partSku ?? "Selected Item"}',
              style: AppTypography.labelLarge().copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Requested by: ${request.requestedByName ?? "Mechanic"}',
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              availableStock != null
                  ? 'Allowed range: 1 to ${math.max(0, _maxAllowed)} (Remaining: ${request.remainingQuantity}, Available Stock: $availableStock)'
                  : 'Allowed range: 1 to ${request.remainingQuantity} ${request.partUnit ?? "pcs"}',
              style: AppTypography.bodySmall(
                color: (availableStock != null && availableStock <= 0)
                    ? AppColors.danger
                    : AppColors.info,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const Key('input_custom_fulfill_qty'),
              controller: _qtyController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Quantity to Issue (${request.partUnit ?? "pcs"})',
                border: const OutlineInputBorder(),
                errorText: errorText,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_custom_fulfill'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.success,
            foregroundColor: Colors.white,
          ),
          onPressed: errorText != null
              ? null
              : () {
                  final qty = int.tryParse(_qtyController.text.trim());
                  if (qty != null && _validateQty(_qtyController.text) == null) {
                    Navigator.pop(context, qty);
                  }
                },
          child: const Text('CONFIRM ISSUE'),
        ),
      ],
    );
  }
}
