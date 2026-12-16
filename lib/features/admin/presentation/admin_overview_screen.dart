import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_overview_cards.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/features/workshop/data/repositories/workshop_bay_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Workshop Overview Screen backed by live Supabase telemetry.
///
/// Data flow: `_loadOverviewData` queries bays, active service orders, pending
/// bookings, part requests, assistance alerts, active findings, and unassigned
/// inspections, then renders the modular cards in `admin_overview_cards.dart`.
class AdminOverviewScreen extends ConsumerStatefulWidget {
  const AdminOverviewScreen({
    super.key,
    this.initialPendingAssistanceCount,
    this.initialActiveFindingsCount,
    this.initialUnassignedInspectionsCount,
  });

  final int? initialPendingAssistanceCount;
  final int? initialActiveFindingsCount;
  final int? initialUnassignedInspectionsCount;

  @override
  ConsumerState<AdminOverviewScreen> createState() =>
      _AdminOverviewScreenState();
}

class _AdminOverviewScreenState extends ConsumerState<AdminOverviewScreen> {
  final _bayRepo = WorkshopBayRepository();

  bool _isLoading = false;
  String? _errorMessage;
  List<WorkshopBayModel> _bays = [];
  int _activeOrdersCount = 0;
  int _inProgressCount = 0;
  int _awaitingAuthCount = 0;
  int _qcPendingCount = 0;
  int _pendingBookingsCount = 0;
  int _pendingPartRequestsCount = 0;
  int _pendingAssistanceCount = 0;
  int _activeFindingsCount = 0;
  int _unassignedInspectionsCount = 0;

  @override
  void initState() {
    super.initState();
    _pendingAssistanceCount = widget.initialPendingAssistanceCount ?? 0;
    _activeFindingsCount = widget.initialActiveFindingsCount ?? 0;
    _unassignedInspectionsCount = widget.initialUnassignedInspectionsCount ?? 0;
    _loadOverviewData();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<int> _safeCountQuery(Future<List<dynamic>> Function() run) async {
    try {
      final res = await run();
      return res.length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _loadOverviewData({bool silent = false}) async {
    final client = _tryGetClient();
    if (client == null) {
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
      final ordersRes = await client
          .from('service_orders')
          .select('id, status')
          .not('status', 'in', '("closed","cancelled")');
      final bookingsRes = await client
          .from('bookings')
          .select('id')
          .eq('status', 'pending');
      final partReqRes = await client
          .from('part_requests')
          .select('id')
          .eq('status', 'pending');

      final pendingAssistance = await _safeCountQuery(() async {
        final r = await client
            .from('task_assistance_requests')
            .select('id')
            .eq('status', 'pending');
        return r as List;
      });
      final activeFindings = await _safeCountQuery(() async {
        final r = await client
            .from('service_order_additional_findings')
            .select('id')
            .inFilter('status', ['reported', 'reviewed']);
        return r as List;
      });
      final unassignedInspections = await _safeCountQuery(() async {
        final r = await client
            .from('inspections')
            .select('id')
            .isFilter('mechanic_id', null)
            .inFilter('status', ['assigned', 'in_progress']);
        return r as List;
      });

      final orders = (ordersRes as List).cast<Map<String, dynamic>>();
      final inProgress = orders
          .where(
            (o) =>
                o['status'] == 'in_progress' ||
                o['status'] == 'estimate_approved',
          )
          .length;
      final awaitingAuth =
          orders.where((o) => o['status'] == 'estimate_pending').length;
      final qcPending = orders.where((o) => o['status'] == 'qc_pending').length;

      if (mounted) {
        setState(() {
          _bays = bays;
          _activeOrdersCount = orders.length;
          _inProgressCount = inProgress;
          _awaitingAuthCount = awaitingAuth;
          _qcPendingCount = qcPending;
          _pendingBookingsCount = (bookingsRes as List).length;
          _pendingPartRequestsCount = (partReqRes as List).length;
          _pendingAssistanceCount = pendingAssistance;
          _activeFindingsCount = activeFindings;
          _unassignedInspectionsCount = unassignedInspections;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _navigateToRoute(String route) {
    if (GoRouter.maybeOf(context) != null) {
      context.go(route);
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _loadOverviewData(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final occupiedBays = _bays.where((b) => b.isOccupied).toList();
    final totalBays = _bays.length;
    final pct =
        totalBays > 0 ? ((occupiedBays.length / totalBays) * 100).round() : 0;
    final telemetryNotice = totalBays == 0
        ? '0 BAYS CONFIGURED'
        : '${occupiedBays.length}/$totalBays BAYS ACTIVE ($pct%)';

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Dispatch',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 0,
      onNavIndexChanged: _onNavChanged,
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
          onPressed: _loadOverviewData,
          tooltip: 'Refresh Overview',
        ),
        IconButton(
          icon: const Icon(Icons.people_alt_outlined, size: 20),
          onPressed: () => context.go(RoutePaths.adminCustomers),
          tooltip: 'Manage Customers',
        ),
      ],
      body: RefreshIndicator(
        onRefresh: _loadOverviewData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null) ...[
                    PitCard(
                      accentBorderLeft: AppColors.danger,
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline, color: AppColors.danger),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: AppTypography.bodySmall(
                                color: AppColors.danger,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: _loadOverviewData,
                            child: const Text('RETRY'),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  AdminOverviewNavBanner(
                    icon: Icons.garage_outlined,
                    accentColor: AppColors.accentRed,
                    title: 'WORKSHOP FLOOR & BAY DISPATCH CONSOLE',
                    subtitle:
                        'Monitor $totalBays physical bays, detect occupancy conflicts, and dispatch approved operations.',
                    onTap: () => context.go(RoutePaths.adminWorkshopFloor),
                  ),
                  const SizedBox(height: 12),
                  AdminOverviewNavBanner(
                    icon: Icons.group_add_outlined,
                    accentColor: AppColors.accentRed,
                    title: 'CUSTOMER REGISTRY & WALK-IN INTAKE',
                    subtitle:
                        'Register walk-in guest vehicles, manage client accounts, or review $_pendingBookingsCount pending bookings.',
                    onTap: () => context.go(RoutePaths.adminCustomers),
                  ),
                  const SizedBox(height: 12),
                  AdminOverviewNavBanner(
                    key: const Key('card_admin_nav_estimates'),
                    icon: Icons.fact_check_outlined,
                    accentColor: AppColors.warning,
                    title: 'ESTIMATES & COUNTER APPROVALS',
                    subtitle:
                        'Build estimates, approve at counter for walk-in or registered customers, and manage $_awaitingAuthCount pending authorization.',
                    onTap: () => context.go(RoutePaths.adminEstimateBuilder),
                  ),
                  const SizedBox(height: 12),
                  AdminOverviewNavBanner(
                    key: const Key('card_admin_nav_inventory'),
                    icon: Icons.inventory_2_outlined,
                    accentColor: AppColors.info,
                    title: 'INVENTORY & SPARE PARTS CATALOG',
                    subtitle:
                        'Manage stock levels, receive shipments, audit movements, and record adjustments.',
                    onTap: () => context.go(RoutePaths.adminInventory),
                  ),
                  const SizedBox(height: 12),
                  AdminOverviewSecondaryShortcuts(
                    pendingPartRequestsCount: _pendingPartRequestsCount,
                    onOpenPartRequests: () =>
                        context.go(RoutePaths.adminPartRequests),
                    onOpenCompensation: () =>
                        context.go(RoutePaths.adminCompensation),
                  ),
                  const SizedBox(height: 18),
                  if (_isLoading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: CircularProgressIndicator(
                          color: AppColors.accentRed,
                        ),
                      ),
                    )
                  else ...[
                    AdminOverviewKpiStrip(
                      activeOrdersCount: _activeOrdersCount,
                      inProgressCount: _inProgressCount,
                      awaitingAuthCount: _awaitingAuthCount,
                      qcPendingCount: _qcPendingCount,
                      onTapAwaitingAuth: () =>
                          context.go(RoutePaths.adminEstimateBuilder),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'FLOOR COORDINATION & INSPECTION TRIAGE',
                      style: AppTypography.headlineSmall(color: textColor),
                    ),
                    const SizedBox(height: 10),
                    AdminOverviewTriageRow(
                      pendingAssistanceCount: _pendingAssistanceCount,
                      activeFindingsCount: _activeFindingsCount,
                      unassignedInspectionsCount: _unassignedInspectionsCount,
                      onOpenFloor: () =>
                          _navigateToRoute(RoutePaths.adminWorkshopFloor),
                      onOpenInspectionReview: () =>
                          _navigateToRoute(RoutePaths.adminInspectionReview),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'ACTIVE SHOP BAYS',
                      style: AppTypography.headlineSmall(color: textColor),
                    ),
                    const SizedBox(height: 10),
                    if (occupiedBays.isEmpty)
                      AdminOverviewEmptyBaysCard(
                        totalBays: totalBays,
                        onOpenFloor: () =>
                            context.go(RoutePaths.adminWorkshopFloor),
                      )
                    else
                      ...occupiedBays.map(
                        (bay) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: AdminOverviewOccupiedBayCard(bay: bay),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
