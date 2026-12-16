import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/reports/data/reports_repository.dart';
import 'package:pitmate/features/reports/models/workshop_metrics_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

import 'widgets/admin_reports_cards.dart';

/// Workshop Reports & Analytics screen displaying daily operations and monthly financials.
///
/// Data flow:
/// - Loads [WorkshopDailyMetrics] and [WorkshopMonthlyMetrics] via [reportsRepositoryProvider].
/// - Defaults to current WIB (UTC+7) day and month.
/// - Tab views live in [admin_reports_cards.dart] ([AdminReportsDailyTab], [AdminReportsMonthlyTab]).
class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  String? _errorMessage;

  WorkshopDailyMetrics? _dailyMetrics;
  WorkshopMonthlyMetrics? _monthlyMetrics;

  late DateTime _selectedDate;
  late DateTime _selectedMonth;

  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  DateTime _jakartaToday() {
    final wib = DateTime.now().toUtc().add(const Duration(hours: 7));
    return DateTime(wib.year, wib.month, wib.day);
  }

  @override
  void initState() {
    super.initState();
    final today = _jakartaToday();
    _selectedDate = today;
    _selectedMonth = DateTime(today.year, today.month, 1);
    _tabController = TabController(length: 2, vsync: this);
    _loadMetrics();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadMetrics() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(reportsRepositoryProvider);
      final daily = await repo.fetchDailyMetrics(_selectedDate);
      final monthly = await repo.fetchMonthlyMetrics(_selectedMonth);

      if (mounted) {
        setState(() {
          _dailyMetrics = daily;
          _monthlyMetrics = monthly;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateDailyDate(DateTime date) async {
    setState(() {
      _selectedDate = DateTime(date.year, date.month, date.day);
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final repo = ref.read(reportsRepositoryProvider);
      final daily = await repo.fetchDailyMetrics(_selectedDate);
      if (mounted) {
        setState(() {
          _dailyMetrics = daily;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _updateMonthlyDate(DateTime month) async {
    setState(() {
      _selectedMonth = DateTime(month.year, month.month, 1);
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final repo = ref.read(reportsRepositoryProvider);
      final monthly = await repo.fetchMonthlyMetrics(_selectedMonth);
      if (mounted) {
        setState(() {
          _monthlyMetrics = monthly;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  String _formatDateLabel(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatMonthLabel(DateTime month) {
    final name = _monthNames[(month.month - 1).clamp(0, 11)];
    return '$name ${month.year}';
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 12,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final surfaceColor =
        isDark ? AppColors.surfaceDark : AppColors.surfaceLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Reports & Analytics',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 12,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: 'FINANCIAL TELEMETRY',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('refresh_reports_button'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Analytics',
          onPressed: _loadMetrics,
        ),
      ],
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: surfaceColor,
              border: Border(bottom: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TabBar(
                    controller: _tabController,
                    labelColor: AppColors.accentRed,
                    unselectedLabelColor: subtextColor,
                    indicatorColor: AppColors.accentRed,
                    indicatorWeight: 3,
                    labelStyle: AppTypography.labelLarge(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: AppTypography.labelLarge(
                      color: subtextColor,
                      fontWeight: FontWeight.w500,
                    ),
                    tabs: const [
                      Tab(
                        key: Key('tab_daily_reports'),
                        text: 'Daily Operations',
                      ),
                      Tab(
                        key: Key('tab_monthly_reports'),
                        text: 'Monthly Financials',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? AdminReportsErrorCard(
                        message: _errorMessage!,
                        onRetry: _loadMetrics,
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          AdminReportsDailyTab(
                            metrics: _dailyMetrics,
                            dateLabel: _dailyMetrics == null
                                ? _formatDateLabel(_selectedDate)
                                : _formatDateLabel(_dailyMetrics!.reportDate),
                            onRefresh: _loadMetrics,
                            onPrevDay: () => _updateDailyDate(
                              _selectedDate.subtract(const Duration(days: 1)),
                            ),
                            onToday: () => _updateDailyDate(_jakartaToday()),
                            onNextDay: () => _updateDailyDate(
                              _selectedDate.add(const Duration(days: 1)),
                            ),
                          ),
                          AdminReportsMonthlyTab(
                            metrics: _monthlyMetrics,
                            monthLabel: _formatMonthLabel(_selectedMonth),
                            monthRangeLabel: _monthlyMetrics == null
                                ? _formatMonthLabel(_selectedMonth)
                                : '${_formatMonthLabel(_selectedMonth)} (${_formatDateLabel(_monthlyMetrics!.monthStart)} to ${_formatDateLabel(_monthlyMetrics!.monthEnd)})',
                            onRefresh: _loadMetrics,
                            onPrevMonth: () => _updateMonthlyDate(
                              DateTime(_selectedMonth.year,
                                  _selectedMonth.month - 1, 1),
                            ),
                            onCurrentMonth: () {
                              final today = _jakartaToday();
                              _updateMonthlyDate(
                                  DateTime(today.year, today.month, 1));
                            },
                            onNextMonth: () => _updateMonthlyDate(
                              DateTime(_selectedMonth.year,
                                  _selectedMonth.month + 1, 1),
                            ),
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}
