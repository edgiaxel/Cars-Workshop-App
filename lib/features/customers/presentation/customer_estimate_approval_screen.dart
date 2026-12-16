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
import 'package:pitmate/features/customers/presentation/widgets/estimate_approval_cards.dart';
import 'package:pitmate/features/customers/presentation/widgets/reject_estimate_dialog.dart';
import 'package:pitmate/features/estimates/data/models/estimate_authorization_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/features/estimates/data/repositories/estimate_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Customer Estimate Approval screen (Route: [RoutePaths.customerEstimateApproval]).
///
/// Loads the target estimate (or lists available customer estimates via
/// [CustomerPortalRepository]), displays itemized charges in [estimate_approval_cards.dart],
/// and records per-item approvals via [IEstimateRepository.authorizeEstimateItems].
class CustomerEstimateApprovalScreen extends ConsumerStatefulWidget {
  const CustomerEstimateApprovalScreen({
    super.key,
    this.estimateId,
    this.serviceOrderId,
    this.initialEstimate,
    this.initialItems,
    this.initialVehicleName,
    this.initialLicensePlate,
    this.initialOrderNumber,
  });

  final String? estimateId;
  final String? serviceOrderId;
  final EstimateModel? initialEstimate;
  final List<EstimateItemModel>? initialItems;
  final String? initialVehicleName;
  final String? initialLicensePlate;
  final String? initialOrderNumber;

  @override
  ConsumerState<CustomerEstimateApprovalScreen> createState() =>
      _CustomerEstimateApprovalScreenState();
}

class _CustomerEstimateApprovalScreenState extends ConsumerState<CustomerEstimateApprovalScreen> {
  static const String _workshopName = 'PitMate Performance Workshop';
  final _portalRepo = const CustomerPortalRepository();

  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  String _vehicleName = '';
  String _licensePlate = '';
  String _orderNumber = '';

  EstimateModel? _estimate;
  List<EstimateItemModel> _items = [];
  List<EstimateAuthorizationModel> _authorizations = [];
  List<Map<String, dynamic>> _availableEstimates = [];
  String? _selectedEstimateId;
  final Set<String> _selectedOptionalItemIds = {};
  double _workshopTaxPercent = 11.0;

  @override
  void initState() {
    super.initState();
    if (widget.initialEstimate != null) {
      _estimate = widget.initialEstimate;
      _items = widget.initialItems != null ? List.from(widget.initialItems!) : [];
      _vehicleName = widget.initialVehicleName ?? '';
      _licensePlate = widget.initialLicensePlate ?? '';
      _orderNumber = widget.initialOrderNumber ?? '';
      _syncOptionalSelection();
    } else {
      _loadLiveEstimate();
    }
  }

  void _syncOptionalSelection() {
    _selectedOptionalItemIds.clear();
    for (final item in _items) {
      if (item.isOptional && item.authorizationStatus != AuthorizationStatus.rejected) {
        _selectedOptionalItemIds.add(item.id);
      }
    }
  }

  Future<void> _loadLiveEstimate({String? overrideEstimateId}) async {
    final estId = overrideEstimateId ?? widget.estimateId;
    final orderId = overrideEstimateId == null ? widget.serviceOrderId : null;
    final client = CustomerPortalRepository.tryGetClient();

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      if (client != null) {
        _workshopTaxPercent = await _portalRepo.fetchWorkshopTaxPercent(client);
      }

      final repo = ref.read(estimateRepositoryProvider);
      EstimateModel? loadedEstimate;
      String? resolvedOrderId = orderId;

      if (estId != null && estId.isNotEmpty) {
        final res = await repo.fetchEstimateById(estId);
        res.when(
          success: (e) {
            loadedEstimate = e;
            resolvedOrderId ??= e?.serviceOrderId;
          },
          failure: (err) => _errorMessage = err.message,
        );
      } else if (orderId != null && orderId.isNotEmpty) {
        final res = await repo.fetchEstimateByOrderId(orderId);
        res.when(
          success: (e) => loadedEstimate = e,
          failure: (err) => _errorMessage = err.message,
        );
      } else if (client != null) {
        final identity = await _portalRepo.resolveCurrentCustomer(client);
        if (identity != null) {
          final candidates = await _portalRepo.fetchAvailableEstimates(client, identity.id);
          _availableEstimates = candidates;
          if (candidates.isNotEmpty) {
            final chosen = candidates.first;
            _selectedEstimateId = chosen['id'] as String;
            final parsed = CustomerPortalRepository.parseEstimateChoice(chosen);
            loadedEstimate = parsed.$1;
            resolvedOrderId = parsed.$2;
          }
        }
      }

      if (resolvedOrderId != null && resolvedOrderId!.isNotEmpty) {
        final orderRes = await repo.fetchServiceOrderSummary(resolvedOrderId!);
        orderRes.when(
          success: (orderData) {
            if (orderData != null) {
              final veh = orderData['vehicles'] as Map<String, dynamic>?;
              _orderNumber = (orderData['order_number'] as String?) ?? '';
              if (veh != null) {
                _vehicleName = '${veh['make'] ?? ''} ${veh['model'] ?? ''}'.trim();
                _licensePlate = (veh['license_plate'] as String?) ?? '';
              }
            }
          },
          failure: (err) => _errorMessage ??= err.message,
        );
      }

      if (loadedEstimate != null) {
        final itemsRes = await repo.fetchEstimateItems(loadedEstimate!.id);
        final authRes = await repo.fetchAuthorizations(loadedEstimate!.id);

        if (mounted) {
          setState(() {
            _estimate = loadedEstimate;
            _selectedEstimateId = loadedEstimate!.id;
            itemsRes.when(
              success: (items) {
                _items = items;
                _syncOptionalSelection();
              },
              failure: (err) => _errorMessage ??= err.message,
            );
            authRes.when(
              success: (auths) => _authorizations = auths,
              failure: (_) {},
            );
          });
        }
      } else if (mounted) {
        setState(() {
          _estimate = null;
          _items = [];
          _authorizations = [];
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int _sumByType(EstimateItemType type) =>
      _items.where((i) => i.itemType == type).fold<int>(0, (sum, i) => sum + i.totalPriceCents);

  Future<void> _handleApproveEstimate() async {
    final est = _estimate;
    if (est == null || est.status != EstimateStatus.sent) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'AUTHORIZE ESTIMATE',
          style: AppTypography.headlineSmall().copyWith(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'By confirming, you authorize PitMate to commence repairs as itemized for ${est.formattedTotal}.',
              style: AppTypography.bodyMedium(),
            ),
            const SizedBox(height: 12),
            Container(
              padding: AppSpacing.p12,
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.1),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_user, color: AppColors.success, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Your authorization will be recorded in the workshop audit ledger.',
                      style: AppTypography.bodySmall(color: AppColors.success),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_dialog_approve'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirm Authorization'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    final approvedIds = <String>[];
    final rejectedIds = <String>[];
    for (final item in _items) {
      if (item.id.isEmpty) continue;
      if (!item.isOptional || _selectedOptionalItemIds.contains(item.id)) {
        approvedIds.add(item.id);
      } else {
        rejectedIds.add(item.id);
      }
    }

    await _submitDecision(
      estimateId: est.id,
      approvedItemIds: approvedIds,
      rejectedItemIds: rejectedIds,
      notes: 'Customer approved estimate via portal',
      successMessage: 'Estimate authorized successfully. Repair work is now queued.',
      snackBarMessage: 'Estimate authorized! Workshop notified.',
    );
  }

  Future<void> _handleRejectEstimate() async {
    final est = _estimate;
    if (est == null || est.status != EstimateStatus.sent) return;

    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const RejectEstimateDialog(),
    );
    if (reason == null) return;

    final allIds = _items.map((i) => i.id).where((id) => id.isNotEmpty).toList();
    await _submitDecision(
      estimateId: est.id,
      approvedItemIds: const [],
      rejectedItemIds: allIds,
      notes: reason.isNotEmpty ? reason : 'Customer rejected repair estimate',
      successMessage: 'Estimate declined. Service advisor notified.',
    );
  }

  /// Sends approved/rejected item IDs to the backend so invoicing bills only approved work.
  Future<void> _submitDecision({
    required String estimateId,
    required List<String> approvedItemIds,
    required List<String> rejectedItemIds,
    required String notes,
    required String successMessage,
    String? snackBarMessage,
  }) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final repo = ref.read(estimateRepositoryProvider);
      final result = await repo.authorizeEstimateItems(
        estimateId,
        approvedItemIds: approvedItemIds,
        rejectedItemIds: rejectedItemIds,
        notes: notes,
      );

      if (!mounted) return;
      await result.when(
        success: (updated) async {
          final authRes = await repo.fetchAuthorizations(updated.id);
          final itemsRes = await repo.fetchEstimateItems(updated.id);
          if (!mounted) return;
          setState(() {
            _estimate = updated;
            _successMessage = successMessage;
            authRes.when(success: (auths) => _authorizations = auths, failure: (_) {});
            itemsRes.when(success: (items) => _items = items, failure: (_) {});
          });
          if (snackBarMessage != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(snackBarMessage), backgroundColor: AppColors.success),
            );
          }
        },
        failure: (err) {
          setState(() => _errorMessage = err.message);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(err.message), backgroundColor: AppColors.danger),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceAll('Exception: ', '');
        setState(() => _errorMessage = msg);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _resolveTaxPercentLabel(EstimateModel est) {
    final taxable = est.subtotalCents - est.discountCents;
    var pct = _workshopTaxPercent;
    if (taxable > 0 && est.taxCents > 0) {
      pct = (est.taxCents * 100.0) / taxable;
    }
    if ((pct - pct.roundToDouble()).abs() < 0.05) {
      return pct.round().toString();
    }
    return pct.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Estimate Review',
      userName: userName,
      userSubtitle: 'Customer Member',
      showBackButton: true,
      onBack: () => context.canPop() ? context.pop() : context.go(RoutePaths.customerGarage),
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      navItems: RoleNavigation.customerNavItems,
      currentIndex: 3,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        index,
        currentIndex: 3,
      ),
      telemetryNotice: _estimate != null ? 'ESTIMATE: ${_estimate!.revisionLabel.toUpperCase()}' : null,
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Estimates',
          onPressed: () => _loadLiveEstimate(overrideEstimateId: _selectedEstimateId),
        ),
      ],
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                key: Key('customer_estimate_loading'),
                color: AppColors.racingRed,
              ),
            )
          : _estimate == null
              ? _buildEmptyState(isDark, textColor, mutedColor)
              : SingleChildScrollView(
                  padding: MediaQuery.sizeOf(context).width < 600 ? AppSpacing.p16 : AppSpacing.p24,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_availableEstimates.length > 1) ...[
                        _buildEstimateSelector(),
                        const SizedBox(height: 16),
                      ],
                      EstimateHeaderCard(
                        estimate: _estimate!,
                        vehicleName: _vehicleName,
                        licensePlate: _licensePlate,
                        orderNumber: _orderNumber,
                        workshopName: _workshopName,
                      ),
                      const SizedBox(height: 16),
                      EstimateStatusBanners(
                        estimate: _estimate!,
                        authorizations: _authorizations,
                      ),
                      if (_errorMessage != null) ...[
                        _buildFeedbackBanner(_errorMessage!, AppColors.danger),
                        const SizedBox(height: 16),
                      ],
                      if (_successMessage != null) ...[
                        _buildFeedbackBanner(_successMessage!, AppColors.success),
                        const SizedBox(height: 16),
                      ],
                      EstimateCostBreakdownRow(
                        partsTotalCents: _sumByType(EstimateItemType.part),
                        laborTotalCents: _sumByType(EstimateItemType.labor),
                        packagesTotalCents: _sumByType(EstimateItemType.package),
                      ),
                      const SizedBox(height: 16),
                      EstimateItemizedTableCard(
                        items: _items,
                        selectedOptionalIds: _selectedOptionalItemIds,
                        canAuthorize: _estimate?.status == EstimateStatus.sent,
                        onToggleOptional: (id, selected) {
                          setState(() {
                            if (selected) {
                              _selectedOptionalItemIds.add(id);
                            } else {
                              _selectedOptionalItemIds.remove(id);
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      if (_estimate!.notes != null && _estimate!.notes!.isNotEmpty) ...[
                        _buildWorkshopNotesCard(textColor, mutedColor),
                        const SizedBox(height: 16),
                      ],
                      EstimateGrandTotalCard(
                        estimate: _estimate!,
                        taxPercentLabel: _resolveTaxPercentLabel(_estimate!),
                      ),
                      const SizedBox(height: 24),
                      if (_estimate!.status == EstimateStatus.sent) ...[
                        EstimateDecisionBar(
                          isBusy: _isLoading,
                          onApprove: _handleApproveEstimate,
                          onReject: _handleRejectEstimate,
                        ),
                        const SizedBox(height: 24),
                      ],
                    ],
                  ),
                ),
    );
  }

  Widget _buildEstimateSelector() {
    return DropdownButtonFormField<String>(
      key: const Key('customer_estimate_selector'),
      isExpanded: true,
      initialValue: _selectedEstimateId,
      decoration: const InputDecoration(
        labelText: 'Select Estimate',
        prefixIcon: Icon(Icons.description_outlined),
      ),
      items: _availableEstimates.map((row) {
        final so = row['service_orders'] as Map<String, dynamic>?;
        final veh = so?['vehicles'] as Map<String, dynamic>?;
        final plate = veh?['license_plate'] ?? '';
        final orderNum = so?['order_number'] ?? '';
        final rev = row['revision_number'] ?? 1;
        final status = row['status'] ?? '';
        return DropdownMenuItem<String>(
          value: row['id'] as String,
          child: Text('$orderNum ($plate) - Rev $rev [$status]'),
        );
      }).toList(),
      onChanged: (val) {
        if (val != null) _loadLiveEstimate(overrideEstimateId: val);
      },
    );
  }

  Widget _buildFeedbackBanner(String message, Color color) {
    return Container(
      padding: AppSpacing.p12,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(message, style: AppTypography.bodyMedium(color: color)),
    );
  }

  Widget _buildWorkshopNotesCard(Color textColor, Color mutedColor) {
    return PitCard(
      padding: AppSpacing.p16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.note_alt_outlined, size: 16, color: AppColors.racingRed),
              const SizedBox(width: 6),
              Text(
                'WORKSHOP ADVISOR NOTES',
                style: AppTypography.labelMedium(color: textColor, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_estimate!.notes!, style: AppTypography.bodyMedium(color: mutedColor)),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, Color textColor, Color mutedColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: PitCard(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.request_quote_outlined,
                  size: 56,
                  color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
                ),
                const SizedBox(height: 16),
                Text(
                  'No Repair Estimates Yet',
                  style: AppTypography.headlineSmall(color: textColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage ??
                      'When a mechanic finishes inspecting your vehicle and the workshop advisor sends a repair quote, it will appear here for your review.',
                  style: AppTypography.bodyMedium(color: mutedColor),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => context.go(RoutePaths.customerTracking),
                      icon: const Icon(Icons.track_changes, size: 18),
                      label: const Text('LIVE TRACKING'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    ),
                    ElevatedButton.icon(
                      onPressed: () => context.go(RoutePaths.bookService),
                      icon: const Icon(Icons.calendar_month, size: 18),
                      label: const Text('BOOK SERVICE'),
                      style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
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
}
