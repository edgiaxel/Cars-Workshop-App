import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/mechanic/data/models/mechanic_compensation_model.dart';
import 'package:pitmate/features/mechanic/data/repositories/mechanic_compensation_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Mechanic Compensation & Payroll Screen (UI-A17).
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
      if (mounted) {
        setState(() => _isLoading = false);
      }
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
      final profiles = results[0] as List<MechanicCompensationProfile>;
      final allocations = results[1] as List<MechanicEarningAllocation>;
      final adjustments = results[2] as List<MechanicPayrollAdjustment>;
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _allocations = allocations;
          _adjustments = adjustments;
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
      if (mounted) {
        setState(() => _payingEarningIds.remove(alloc.earningId));
      }
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(context, RoleNavigation.adminNavItems, index, currentIndex: 7);
  }

  String _formatRp(int cents) => CurrencyFormatter.formatIdr(cents);

  Future<void> _openEditProfileDialog(MechanicCompensationProfile profile) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    // Database stores cents (BIGINT); form accepts whole IDR and converts * 100 on save.
    final salaryController = TextEditingController(
      text: (profile.baseSalaryCents ~/ 100).toString(),
    );
    final incentiveController = TextEditingController(text: profile.incentivePercentage.toStringAsFixed(1));
    final splitController = TextEditingController(text: profile.defaultLeadSharePercentage.toStringAsFixed(1));

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor:
              isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          title: Text(
            'CONFIGURE COMPENSATION',
            style: AppTypography.headlineSmall(
              color:
                  isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mechanic: ${profile.mechanicName ?? profile.mechanicId}'),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_base_salary'),
                  controller: salaryController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Base Salary (Rp)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_incentive_percentage'),
                  controller: incentiveController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Standard Incentive (% of Labor)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('input_lead_split_percentage'),
                  controller: splitController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Default Lead Split (%)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_save_compensation_profile'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(44, 44),
              ),
              onPressed: () async {
                final salary = int.tryParse(salaryController.text.trim()) ?? -1;
                final incentive =
                    double.tryParse(incentiveController.text.trim()) ?? -1;
                final split =
                    double.tryParse(splitController.text.trim()) ?? -1;

                if (salary < 0 || incentive < 0 || split < 0 || split > 100) {
                  showPitErrorDialog(
                    ctx,
                    title: 'INVALID INPUT',
                    message:
                        'Values must be non-negative, and split must be between 0% and 100%.',
                  );
                  return;
                }

                Navigator.pop(ctx);
                try {
                  await _compRepo.updateProfile(
                    mechanicId: profile.mechanicId,
                    baseSalaryCents: salary * 100,
                    incentivePercentage: incentive,
                    defaultLeadSharePercentage: split,
                  );
                  await _loadData();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content:
                            Text('Compensation profile updated successfully.'),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    showPitErrorDialog(
                      context,
                      title: 'UPDATE FAILED',
                      message: e.toString().replaceAll('Exception: ', ''),
                    );
                  }
                }
              },
              child: const Text('SAVE SETTINGS'),
            ),
          ],
        ),
      );
    } finally {
      salaryController.dispose();
      incentiveController.dispose();
      splitController.dispose();
    }
  }

  Future<void> _openAdjustmentDialog(String mechanicId, String mechanicName) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String selectedType = 'bonus';
    final amountController = TextEditingController();
    final reasonController = TextEditingController();

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (_, setDialogState) => AlertDialog(
            backgroundColor:
                isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
            title: Text(
              'RECORD PAYROLL ADJUSTMENT',
              style: AppTypography.headlineSmall(
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Mechanic: $mechanicName'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedType,
                    dropdownColor:
                        isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
                    decoration: const InputDecoration(
                      labelText: 'Adjustment Type',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'bonus',
                        child: Text('Performance Bonus (+)'),
                      ),
                      DropdownMenuItem(
                        value: 'deduction',
                        child: Text('Deduction / Tool Charge (-)'),
                      ),
                      DropdownMenuItem(
                        value: 'adjustment',
                        child: Text('Correction / Audit Adjustment'),
                      ),
                    ],
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedType = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('input_adjustment_amount'),
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Adjustment Amount (Rp)',
                      hintText: '250000',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('input_adjustment_reason'),
                    controller: reasonController,
                    decoration: const InputDecoration(
                      labelText: 'Mandatory Audit Reason',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                key: const Key('btn_confirm_adjustment'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 44),
                ),
                onPressed: () async {
                  final amount = int.tryParse(amountController.text.trim()) ?? 0;
                  final reason = reasonController.text.trim();

                  if (amount <= 0 || reason.isEmpty) {
                    showPitErrorDialog(
                      ctx,
                      title: 'VALIDATION ERROR',
                      message:
                          'Amount must be positive and audit reason is strictly required.',
                    );
                    return;
                  }

                  Navigator.pop(ctx);
                  try {
                    await _compRepo.adjustCompensation(
                      mechanicId: mechanicId,
                      amountCents: amount * 100,
                      type: selectedType,
                      reason: reason,
                    );
                    await _loadData();
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content:
                              Text('Payroll adjustment recorded and audited.'),
                          backgroundColor: AppColors.success,
                        ),
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      showPitErrorDialog(
                        context,
                        title: 'ADJUSTMENT FAILED',
                        message: e.toString().replaceAll('Exception: ', ''),
                      );
                    }
                  }
                },
                child: const Text('RECORD ADJUSTMENT'),
              ),
            ],
          ),
        ),
      );
    } finally {
      amountController.dispose();
      reasonController.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

    final totalBaseSalary = _profiles.fold<int>(0, (sum, p) => sum + p.baseSalaryCents);
    final totalOperationIncentives =
        _allocations.fold<int>(0, (sum, a) => sum + a.allocatedCents);
    final totalAdjustments = _adjustments.fold<int>(0, (sum, a) => sum + (a.isDeduction ? -a.amountCents : a.amountCents));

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

                          // 1. Metric Telemetry Cards
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _buildMetricCard(
                                'TOTAL BASE PAYROLL',
                                _formatRp(totalBaseSalary),
                                AppColors.info,
                                isNarrow,
                              ),
                              _buildMetricCard(
                                'OPERATION INCENTIVES',
                                _formatRp(totalOperationIncentives),
                                AppColors.warning,
                                isNarrow,
                              ),
                              _buildMetricCard(
                                'NET ADJUSTMENTS',
                                _formatRp(totalAdjustments),
                                totalAdjustments >= 0 ? AppColors.success : AppColors.accentRed,
                                isNarrow,
                              ),
                              _buildMetricCard(
                                'ACTIVE MECHANICS',
                                '${_profiles.length}',
                                AppColors.accentRed,
                                isNarrow,
                              ),
                            ],
                          ),
                          const SizedBox(height: 24),

                          // 2. Profiles Section
                          Text(
                            'TECHNICIAN COMPENSATION PROFILES',
                            style: AppTypography.labelLarge(
                              color: textColor,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          if (_profiles.isEmpty)
                            PitCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text('No mechanic profiles found.', style: TextStyle(color: textColor)),
                              ),
                            )
                          else
                            ..._profiles.map((profile) {
                              final shortId = profile.mechanicId.length > 8
                                  ? profile.mechanicId.substring(0, 8)
                                  : profile.mechanicId;
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: PitCard(
                                  accentBorderLeft: profile.isConfigured
                                      ? null
                                      : AppColors.warning,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: double.infinity,
                                        child: Wrap(
                                          spacing: 12,
                                          runSpacing: 10,
                                          alignment:
                                              WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    Text(
                                                      profile.mechanicName ??
                                                          'Technician $shortId',
                                                      style: AppTypography
                                                          .headlineSmall(
                                                        color: textColor,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    if (!profile.isConfigured)
                                                      const StatusBadge(
                                                        label: 'NOT CONFIGURED',
                                                        type: StatusBadgeType
                                                            .warning,
                                                      ),
                                                  ],
                                                ),
                                                Text(
                                                  profile.mechanicEmail ??
                                                      'Active Mechanic',
                                                  style: AppTypography.bodySmall(
                                                    color: isDark
                                                        ? AppColors
                                                            .textSecondaryDark
                                                        : AppColors
                                                            .textSecondaryLight,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Wrap(
                                              spacing: 8,
                                              runSpacing: 8,
                                              children: [
                                                OutlinedButton.icon(
                                                  key: Key(
                                                    'btn_configure_comp_${profile.mechanicId}',
                                                  ),
                                                  style: OutlinedButton.styleFrom(
                                                    minimumSize:
                                                        const Size(44, 44),
                                                  ),
                                                  icon: const Icon(
                                                    Icons.settings,
                                                    size: 14,
                                                  ),
                                                  label: Text(
                                                    profile.isConfigured
                                                        ? 'EDIT COMP'
                                                        : 'CONFIGURE',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      _openEditProfileDialog(
                                                    profile,
                                                  ),
                                                ),
                                                ElevatedButton.icon(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        AppColors.accentRed,
                                                    foregroundColor:
                                                        Colors.white,
                                                    minimumSize:
                                                        const Size(44, 44),
                                                  ),
                                                  icon: const Icon(
                                                    Icons.add_circle_outline,
                                                    size: 14,
                                                  ),
                                                  label: const Text(
                                                    'ADJUST',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                  onPressed: () =>
                                                      _openAdjustmentDialog(
                                                    profile.mechanicId,
                                                    profile.mechanicName ??
                                                        'Technician',
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      const Divider(height: 1),
                                      const SizedBox(height: 12),
                                      Wrap(
                                        spacing: 24,
                                        runSpacing: 12,
                                        children: [
                                          _buildDetailCell(
                                            'BASE SALARY',
                                            _formatRp(profile.baseSalaryCents),
                                            textColor,
                                            isDark,
                                          ),
                                          _buildDetailCell(
                                            'INCENTIVE RATE',
                                            '${profile.incentivePercentage}% of labor',
                                            textColor,
                                            isDark,
                                          ),
                                          _buildDetailCell(
                                            'LEAD SPLIT',
                                            '${profile.defaultLeadSharePercentage}% default',
                                            textColor,
                                            isDark,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          const SizedBox(height: 24),

                          // 3. Accrued & Approved Operation Incentives
                          Text(
                            'ACCRUED & APPROVED OPERATION INCENTIVES',
                            style: AppTypography.labelLarge(
                              color: textColor,
                            ).copyWith(fontWeight: FontWeight.w700),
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
                            ..._allocations.map((alloc) {
                              final rawStatus =
                                  (alloc.earningStatus ?? 'accrued').trim();
                              final normalizedStatus = rawStatus.toLowerCase();
                              final isPaid = normalizedStatus == 'paid';
                              final isApproved = normalizedStatus == 'approved';
                              final StatusBadgeType badgeType;
                              final Color accentColor;
                              if (isPaid) {
                                badgeType = StatusBadgeType.success;
                                accentColor = AppColors.success;
                              } else if (isApproved) {
                                badgeType = StatusBadgeType.info;
                                accentColor = AppColors.info;
                              } else {
                                badgeType = StatusBadgeType.warning;
                                accentColor = AppColors.warning;
                              }
                              final isPaying =
                                  _payingEarningIds.contains(alloc.earningId);
                              final roleLabel = alloc.isLead
                                  ? 'LEAD (${alloc.sharePercentage.toStringAsFixed(0)}%)'
                                  : 'HELPER (${alloc.sharePercentage.toStringAsFixed(0)}%)';

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: PitCard(
                                  accentBorderLeft: accentColor,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: double.infinity,
                                        child: Wrap(
                                          spacing: 12,
                                          runSpacing: 8,
                                          alignment:
                                              WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Wrap(
                                                  spacing: 8,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment
                                                          .center,
                                                  children: [
                                                    Text(
                                                      alloc.orderNumber ??
                                                          'Service Order',
                                                      style: AppTypography
                                                          .telemetrySmall(
                                                        color:
                                                            AppColors.accentRed,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    StatusBadge(
                                                      label: rawStatus
                                                          .toUpperCase(),
                                                      type: badgeType,
                                                    ),
                                                    StatusBadge(
                                                      label: roleLabel,
                                                      type: StatusBadgeType
                                                          .neutral,
                                                    ),
                                                  ],
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  alloc.taskTitle ??
                                                      'Operation Incentive',
                                                  style: AppTypography.bodyLarge(
                                                    color: textColor,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                Text(
                                                  'Technician: ${alloc.mechanicName ?? alloc.mechanicId}',
                                                  style: AppTypography.bodySmall(
                                                    color: isDark
                                                        ? AppColors
                                                            .textSecondaryDark
                                                        : AppColors
                                                            .textSecondaryLight,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Wrap(
                                              spacing: 12,
                                              runSpacing: 8,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  CurrencyFormatter.formatIdr(
                                                    alloc.allocatedCents,
                                                  ),
                                                  style: AppTypography
                                                      .telemetryMedium(
                                                    color: accentColor,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                if (!isPaid)
                                                  ElevatedButton.icon(
                                                    key: Key(
                                                      'btn_mark_earning_paid_${alloc.earningId}',
                                                    ),
                                                    onPressed: isPaying
                                                        ? null
                                                        : () => _markEarningPaid(
                                                              alloc,
                                                            ),
                                                    style: ElevatedButton
                                                        .styleFrom(
                                                      backgroundColor:
                                                          AppColors.success,
                                                      foregroundColor:
                                                          Colors.white,
                                                      minimumSize:
                                                          const Size(44, 44),
                                                    ),
                                                    icon: isPaying
                                                        ? const SizedBox(
                                                            width: 14,
                                                            height: 14,
                                                            child:
                                                                CircularProgressIndicator(
                                                              strokeWidth: 2,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          )
                                                        : const Icon(
                                                            Icons
                                                                .check_circle_outline,
                                                            size: 16,
                                                          ),
                                                    label: const Text(
                                                      'MARK PAID',
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          const SizedBox(height: 24),

                          // 4. Audit Ledger for Payroll Adjustments
                          Text(
                            'AUDITED PAYROLL ADJUSTMENTS',
                            style: AppTypography.labelLarge(
                              color: textColor,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 12),
                          if (_adjustments.isEmpty)
                            PitCard(
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Text('No payroll adjustments recorded.', style: TextStyle(color: textColor)),
                              ),
                            )
                          else
                            ..._adjustments.map((a) => Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: PitCard(
                                    accentBorderLeft: a.isDeduction ? AppColors.accentRed : AppColors.success,
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: Wrap(
                                        spacing: 12,
                                        runSpacing: 8,
                                        alignment: WrapAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 4,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    a.mechanicName ??
                                                        'Technician',
                                                    style: AppTypography
                                                        .labelMedium(
                                                      color: textColor,
                                                    ).copyWith(
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                  StatusBadge(
                                                    label: a.adjustmentType
                                                        .toUpperCase(),
                                                    color: a.isDeduction
                                                        ? AppColors.accentRed
                                                        : AppColors.success,
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                'Reason: ${a.reason}',
                                                style: AppTypography.bodySmall(
                                                  color: isDark
                                                      ? AppColors
                                                          .textSecondaryDark
                                                      : AppColors
                                                          .textSecondaryLight,
                                                ),
                                              ),
                                            ],
                                          ),
                                          Text(
                                            '${a.isDeduction ? "-" : "+"}${_formatRp(a.amountCents)}',
                                            style: AppTypography.telemetryMedium(
                                              color: a.isDeduction
                                                  ? AppColors.accentRed
                                                  : AppColors.success,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                )),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildMetricCard(String label, String value, Color accent, bool isNarrow) {
    return SizedBox(
      width: isNarrow ? double.infinity : 280,
      child: PitCard(
        accentBorderLeft: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: AppTypography.telemetrySmall(
                color: accent,
                fontWeight: FontWeight.w700,
              ).copyWith(fontSize: 11),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              style: AppTypography.headlineSmall().copyWith(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailCell(String label, String value, Color textColor, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 10,
            letterSpacing: 0.8,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: AppTypography.telemetrySmall(color: textColor, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}
