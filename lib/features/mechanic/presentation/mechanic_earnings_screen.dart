import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/mechanic_earnings_cards.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Mechanic Personal Earnings & Incentive Ledger screen (Route: [RoutePaths.mechanicEarnings]).
///
/// Loads compensation profile, task allocations, and payroll adjustments via
/// [MechanicCompensationRepository] and renders cards from [mechanic_earnings_cards.dart].
class MechanicEarningsScreen extends ConsumerStatefulWidget {
  const MechanicEarningsScreen({
    super.key,
    this.compensationRepository,
    this.mechanicIdOverride,
  });

  final MechanicCompensationRepository? compensationRepository;
  final String? mechanicIdOverride;

  @override
  ConsumerState<MechanicEarningsScreen> createState() => _MechanicEarningsScreenState();
}

class _MechanicEarningsScreenState extends ConsumerState<MechanicEarningsScreen> {
  late final MechanicCompensationRepository _compRepo =
      widget.compensationRepository ?? MechanicCompensationRepository();

  bool _isLoading = true;
  String? _errorMessage;
  MechanicCompensationProfile? _profile;
  List<MechanicEarningAllocation> _allocations = [];
  List<MechanicPayrollAdjustment> _adjustments = [];

  String get _mechanicId {
    if (widget.mechanicIdOverride != null && widget.mechanicIdOverride!.isNotEmpty) {
      return widget.mechanicIdOverride!;
    }
    final auth = ref.read(authNotifierProvider);
    return auth is AuthAuthenticated ? auth.userProfile.id : '';
  }

  @override
  void initState() {
    super.initState();
    _loadEarnings();
  }

  Future<void> _loadEarnings() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final mechanicId = _mechanicId;
    if (mechanicId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final profiles = await _compRepo.fetchProfiles();
      final myProfile = profiles.firstWhere(
        (p) => p.mechanicId == mechanicId,
        orElse: () => MechanicCompensationProfile(
          mechanicId: mechanicId,
          baseSalaryCents: 0,
          incentivePercentage: 0.0,
          defaultLeadSharePercentage: 0.0,
          updatedAt: DateTime.now(),
          isConfigured: false,
        ),
      );

      final allocations = await _compRepo.fetchAllocationsForMechanic(mechanicId);
      final adjustments = await _compRepo.fetchAdjustments(mechanicId);

      if (mounted) {
        setState(() {
          _profile = myProfile;
          _allocations = allocations;
          _adjustments = adjustments;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load earnings data: $e';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedText = isDark ? AppColors.textMutedDark : AppColors.textMutedLight;
    final auth = ref.watch(authNotifierProvider);
    final authName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final isProfileConfigured = _profile?.isConfigured ?? true;
    final baseSalary =
        (_profile != null && _profile!.isConfigured) ? _profile!.baseSalaryCents : 0;
    final totalIncentives = _allocations.fold<int>(0, (sum, a) => sum + a.allocatedCents);
    final netAdjustments = _adjustments.fold<int>(
      0,
      (sum, a) => sum + (a.isDeduction ? -a.amountCents : a.amountCents),
    );
    final estimatedTotal = baseSalary + totalIncentives + netAdjustments;

    return ResponsiveRoleScaffold(
      roleTitle: 'Mechanic Compensation',
      userName: _profile?.mechanicName ?? authName,
      userSubtitle: 'Senior Pit Technician',
      currentIndex: 3,
      showBackButton: true,
      onBack: () => context.go(RoutePaths.mechanic),
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.mechanicNavItems,
        index,
        currentIndex: 3,
      ),
      navItems: RoleNavigation.mechanicNavItems,
      telemetryNotice: 'MONTHLY ESTIMATED: ${CurrencyFormatter.formatIdr(estimatedTotal)}',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh Earnings',
          onPressed: _loadEarnings,
        ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorState(textColor)
              : SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_profile != null && !isProfileConfigured) ...[
                            _buildUnconfiguredBanner(textColor),
                            const SizedBox(height: 16),
                          ],
                          MechanicEarningsHeroCard(
                            estimatedTotalCents: estimatedTotal,
                            isProfileConfigured: isProfileConfigured,
                            incentivePercentage: _profile?.incentivePercentage ?? 0.0,
                          ),
                          const SizedBox(height: 16),
                          MechanicEarningsMetricsRow(
                            isProfileConfigured: isProfileConfigured,
                            baseSalaryCents: baseSalary,
                            totalIncentivesCents: totalIncentives,
                            netAdjustmentsCents: netAdjustments,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            'OPERATION INCENTIVES LEDGER',
                            style: AppTypography.labelLarge(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          if (_allocations.isEmpty)
                            _buildEmptySectionCard(
                              'No completed operation incentives accrued yet this billing period.',
                              mutedText,
                            )
                          else
                            ..._allocations.map((a) => MechanicAllocationCard(allocation: a)),
                          const SizedBox(height: 24),
                          Text(
                            'AUDITED PAYROLL ADJUSTMENTS',
                            style: AppTypography.labelLarge(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          if (_adjustments.isEmpty)
                            _buildEmptySectionCard(
                              'No adjustments recorded this period.',
                              mutedText,
                            )
                          else
                            ..._adjustments.map((adj) => MechanicAdjustmentCard(adjustment: adj)),
                        ],
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _buildErrorState(Color textColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: PitCard(
          accentBorderLeft: AppColors.danger,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 40),
              const SizedBox(height: 8),
              Text(_errorMessage!, textAlign: TextAlign.center, style: AppTypography.bodyMedium(color: textColor)),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _loadEarnings,
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUnconfiguredBanner(Color textColor) {
    return PitCard(
      key: const Key('banner_profile_unconfigured'),
      accentBorderLeft: AppColors.warning,
      color: AppColors.warning.withValues(alpha: 0.12),
      borderColor: AppColors.warning.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: AppColors.warning, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Compensation profile not configured yet by Admin. Earned incentives and adjustments appear below; base salary will update once configured.',
              style: AppTypography.bodySmall(color: textColor, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptySectionCard(String message, Color mutedText) {
    return PitCard(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Text(message, style: TextStyle(color: mutedText)),
      ),
    );
  }
}
