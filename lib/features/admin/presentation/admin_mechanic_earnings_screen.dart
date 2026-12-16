import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_mechanic_earnings_cards.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Mechanic Compensation & Payroll Screen.
///
/// Data flow: `_loadData` loads mechanic base salary profiles, accrued/approved
/// operation incentive allocations, and audited payroll adjustments via
/// `MechanicCompensationRepository`, delegating cards and dialogs to
/// `admin_mechanic_earnings_cards.dart`.
class AdminMechanicEarningsScreen extends ConsumerStatefulWidget {
  const AdminMechanicEarningsScreen({
    super.key,
    this.repository,
  });

  final MechanicCompensationRepository? repository;

  @override
  ConsumerState<AdminMechanicEarningsScreen> createState() =>
      _AdminMechanicEarningsScreenState();
}

class _AdminMechanicEarningsScreenState
    extends ConsumerState<AdminMechanicEarningsScreen> {
  late final MechanicCompensationRepository _compRepo =
      widget.repository ?? MechanicCompensationRepository();

  bool _isLoading = true;
  String? _errorMessage;
  List<MechanicCompensationProfile> _profiles = [];
  List<MechanicEarningAllocation> _allocations = [];
  List<MechanicPayrollAdjustment> _adjustments = [];
  final Set<String> _payingEarningIds = {};

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.repository == null && _tryGetClient() == null) {
      _isLoading = false;
      return;
    }
    _loadData();
  }

  Future<void> _loadData() async {
    if (widget.repository == null && _tryGetClient() == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final results = await Future.wait([
        _compRepo.fetchProfiles(),
        _compRepo.fetchAllEarningAllocations(),
        _compRepo.fetchAdjustments(),
      ]);
      if (mounted) {
        setState(() {
          _profiles = results[0] as List<MechanicCompensationProfile>;
          _allocations = results[1] as List<MechanicEarningAllocation>;
          _adjustments = results[2] as List<MechanicPayrollAdjustment>;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _profiles = [];
          _allocations = [];
          _adjustments = [];
          _errorMessage =
              'Failed to load mechanic compensation data: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _markEarningPaid(MechanicEarningAllocation alloc) async {
    if (_payingEarningIds.contains(alloc.earningId)) return;
    setState(() => _payingEarningIds.add(alloc.earningId));

    try {
      await _compRepo.markEarningPaid(alloc.earningId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Marked earning for ${alloc.orderNumber ?? alloc.taskTitle ?? alloc.earningId} as PAID.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
      await _loadData();
    } catch (e) {
      if (mounted) {
        showPitErrorDialog(
          context,
          title: 'PAYOUT UPDATE FAILED',
          message: e.toString().replaceAll('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _payingEarningIds.remove(alloc.earningId));
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 7,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final totalBaseSalary =
        _profiles.fold<int>(0, (sum, p) => sum + p.baseSalaryCents);
    final totalOperationIncentives =
        _allocations.fold<int>(0, (sum, a) => sum + a.allocatedCents);
    final totalAdjustments = _adjustments.fold<int>(
      0,
      (sum, a) => sum + (a.isDeduction ? -a.amountCents : a.amountCents),
    );

    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Mechanic Compensation',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 7,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: '${_profiles.length} ACTIVE TECHNICIANS',
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Payroll',
          onPressed: _loadData,
        ),
      ],
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 700;

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 18.0,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_errorMessage != null) ...[
                            PitCard(
                              accentBorderLeft: AppColors.danger,
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 8,
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    _errorMessage!,
                                    style: AppTypography.bodySmall(
                                      color: AppColors.danger,
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: _loadData,
                                    style: OutlinedButton.styleFrom(
                                      minimumSize: const Size(44, 44),
                                    ),
                                    child: const Text('RETRY'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          AdminCompensationMetricsRow(
                            totalBaseSalaryCents: totalBaseSalary,
                            totalOperationIncentivesCents:
                                totalOperationIncentives,
                            totalAdjustmentsCents: totalAdjustments,
                            activeMechanicsCount: _profiles.length,
                            isNarrow: isNarrow,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'TECHNICIAN COMPENSATION PROFILES',
                            style: AppTypography.labelLarge(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          if (_profiles.isEmpty)
                            PitCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text(
                                  'No mechanic profiles found.',
                                  style: TextStyle(color: textColor),
                                ),
                              ),
                            )
                          else
                            ..._profiles.map(
                              (profile) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: AdminMechanicProfileCard(
                                  profile: profile,
                                  onConfigure: () =>
                                      showEditCompensationProfileDialog(
                                    context: context,
                                    profile: profile,
                                    repository: _compRepo,
                                    onSaved: _loadData,
                                  ),
                                  onAdjust: () => showPayrollAdjustmentDialog(
                                    context: context,
                                    mechanicId: profile.mechanicId,
                                    mechanicName:
                                        profile.mechanicName ?? 'Technician',
                                    repository: _compRepo,
                                    onRecorded: _loadData,
                                  ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                          Text(
                            'ACCRUED & APPROVED OPERATION INCENTIVES',
                            style: AppTypography.labelLarge(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          if (_allocations.isEmpty)
                            PitCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text(
                                  'No operation incentive allocations recorded yet.',
                                  style: TextStyle(color: textColor),
                                ),
                              ),
                            )
                          else
                            ..._allocations.map(
                              (alloc) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: AdminEarningAllocationCard(
                                  allocation: alloc,
                                  isPaying: _payingEarningIds
                                      .contains(alloc.earningId),
                                  onMarkPaid: () => _markEarningPaid(alloc),
                                ),
                              ),
                            ),
                          const SizedBox(height: 24),
                          Text(
                            'AUDITED PAYROLL ADJUSTMENTS',
                            style: AppTypography.labelLarge(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          if (_adjustments.isEmpty)
                            PitCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text(
                                  'No payroll adjustments recorded.',
                                  style: TextStyle(color: textColor),
                                ),
                              ),
                            )
                          else
                            ..._adjustments.map(
                              (a) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: AdminPayrollAdjustmentCard(
                                  adjustment: a,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
