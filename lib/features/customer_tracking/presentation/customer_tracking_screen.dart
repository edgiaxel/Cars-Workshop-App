import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/customer_tracking/data/customer_tracking_repository.dart';
import 'package:pitmate/features/customer_tracking/models/customer_tracking_model.dart';
import 'package:pitmate/features/customer_tracking/presentation/widgets/tracking_cards.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

final customerTrackingRepositoryProvider = Provider<CustomerTrackingRepository>((ref) {
  return CustomerTrackingRepository();
});

/// Customer Live Vehicle Tracking screen (Route: [RoutePaths.customerTracking]).
///
/// Fetches live tracking telemetry and order history from [CustomerTrackingRepository],
/// refreshes on realtime notification events, and composes cards from [tracking_cards.dart].
class CustomerTrackingScreen extends ConsumerStatefulWidget {
  const CustomerTrackingScreen({super.key, this.serviceOrderId});

  final String? serviceOrderId;

  @override
  ConsumerState<CustomerTrackingScreen> createState() => _CustomerTrackingScreenState();
}

class _CustomerTrackingScreenState extends ConsumerState<CustomerTrackingScreen> {
  bool _isLoading = true;
  CustomerTrackingSummary _summary = const CustomerTrackingSummary(hasActiveOrder: false);
  List<CustomerServiceOrderHistoryItem> _allOrders = [];
  String? _selectedOrderId;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedOrderId = widget.serviceOrderId;
    _loadTrackingData();
  }

  Future<void> _loadTrackingData({
    String? overrideOrderId,
    bool silent = false,
  }) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        if (overrideOrderId != null) _selectedOrderId = overrideOrderId;
      });
    } else if (overrideOrderId != null) {
      _selectedOrderId = overrideOrderId;
    }

    try {
      final repo = ref.read(customerTrackingRepositoryProvider);
      final customerId = await repo.getCurrentCustomerId();

      if (customerId != null) {
        final targetOrderId = overrideOrderId ?? _selectedOrderId ?? widget.serviceOrderId;
        final results = await Future.wait([
          repo.fetchTrackingSummary(customerId: customerId, orderId: targetOrderId),
          repo.fetchCustomerServiceHistory(customerId),
        ]);
        final summary = results[0] as CustomerTrackingSummary;
        final history = results[1] as List<CustomerServiceOrderHistoryItem>;

        if (mounted) {
          setState(() {
            _summary = summary;
            _allOrders = history;
            _selectedOrderId = summary.orderId ?? targetOrderId;
            _isLoading = false;
          });
        }
      } else if (mounted) {
        setState(() {
          _summary = const CustomerTrackingSummary(hasActiveOrder: false);
          _allOrders = [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auto-refresh quietly when a realtime workshop event arrives.
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) {
          _loadTrackingData(overrideOrderId: _selectedOrderId, silent: true);
        }
      },
    );

    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Live Vehicle Tracking',
      userName: userName,
      userSubtitle: 'Verified Customer',
      currentIndex: 5,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        index,
        currentIndex: 5,
      ),
      navItems: RoleNavigation.customerNavItems,
      telemetryNotice: _summary.hasActiveOrder ? 'ACTIVE WORKSHOP TELEMETRY' : null,
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('refresh_tracking_button'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Tracking',
          onPressed: _loadTrackingData,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorState(textColor, subtextColor)
              : RefreshIndicator(
                  onRefresh: () => _loadTrackingData(overrideOrderId: _selectedOrderId),
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_allOrders.length > 1) ...[
                          TrackingMultiOrderSelector(
                            orders: _allOrders,
                            selectedOrderId: _selectedOrderId ?? _summary.orderId,
                            onSelectOrder: (id) => _loadTrackingData(overrideOrderId: id),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (!_summary.hasActiveOrder)
                          _buildNoActiveOrderState(textColor, subtextColor)
                        else ...[
                          TrackingVehicleHeaderCard(summary: _summary),
                          const SizedBox(height: 16),
                          if (_summary.status == 'estimate_approved' ||
                              _summary.status == 'completed') ...[
                            TrackingStageGuidanceBanner(status: _summary.status),
                            const SizedBox(height: 16),
                          ],
                          TrackingLifecycleStepperCard(summary: _summary),
                          const SizedBox(height: 16),
                          if (_summary.invoiceId != null || _summary.currentStageIndex >= 6) ...[
                            TrackingInvoiceActionCard(summary: _summary),
                            const SizedBox(height: 16),
                          ],
                          if (_summary.hasPendingEstimate ||
                              _summary.currentStageIndex == 3 ||
                              _summary.status == 'estimate_pending') ...[
                            TrackingEstimateActionCard(summary: _summary),
                            const SizedBox(height: 16),
                          ],
                          if (_summary.tasks.isNotEmpty) ...[
                            TrackingTasksCard(tasks: _summary.tasks),
                            const SizedBox(height: 16),
                          ],
                          if (_summary.findings.isNotEmpty) ...[
                            TrackingFindingsCard(findings: _summary.findings),
                            const SizedBox(height: 16),
                          ],
                        ],
                        const SizedBox(height: 8),
                        TrackingCompletedHistoryCard(
                          allOrders: _allOrders,
                          onInspectOrder: (id) => _loadTrackingData(overrideOrderId: id),
                        ),
                      ],
                    ),
                  ),
                ),
    );
  }

  Widget _buildErrorState(Color textColor, Color subtextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: AppColors.danger),
            const SizedBox(height: 12),
            Text('Unable to load tracking', style: AppTypography.headlineSmall(color: textColor)),
            const SizedBox(height: 6),
            Text(_errorMessage!, style: AppTypography.bodySmall(color: subtextColor)),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadTrackingData, child: const Text('Try Again')),
          ],
        ),
      ),
    );
  }

  Widget _buildNoActiveOrderState(Color textColor, Color subtextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.garage_outlined, size: 64, color: AppColors.accentRed),
            ),
            const SizedBox(height: 20),
            Text(
              'No Vehicle Currently in Service',
              style: AppTypography.headlineMedium(color: textColor),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'All previous repairs are completed and delivered. When you check in for a booking, live progress telemetry will appear here.',
              style: AppTypography.bodyMedium(color: subtextColor),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => context.go(RoutePaths.bookService),
              icon: const Icon(Icons.add_circle_outline, size: 18),
              label: const Text('Book Workshop Service'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 48),
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedMedium),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
