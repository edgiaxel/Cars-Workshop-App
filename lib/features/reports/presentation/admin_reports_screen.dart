import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/reports/data/reports_repository.dart';
import 'package:pitmate/features/reports/models/workshop_metrics_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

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
      currentIndex: 11,
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor =
        isDark ? AppColors.borderDark : AppColors.borderLight;
    final surfaceColor =
        isDark ? AppColors.surfaceDark : AppColors.surfaceLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Reports & Analytics',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 11,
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
          // Subheader with Tabs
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

          // Tab content
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.error_outline,
                                color: AppColors.danger,
                                size: 48,
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'Failed to Load Workshop Analytics',
                                style: AppTypography.headlineSmall(
                                  color: textColor,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: AppTypography.bodyMedium(
                                  color: subtextColor,
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: _loadMetrics,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.accentRed,
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(140, 44),
                                ),
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : TabBarView(
                        controller: _tabController,
                        children: [
                          _buildDailyTab(context),
                          _buildMonthlyTab(context),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyTab(BuildContext context) {
    final daily = _dailyMetrics;
    if (daily == null) {
      return const Center(child: Text('No daily data available'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor =
        isDark ? AppColors.borderDark : AppColors.borderLight;

    return RefreshIndicator(
      onRefresh: _loadMetrics,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIVE WORKSHOP OVERVIEW',
                    style: AppTypography.telemetrySmall(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Date: ${_formatDateLabel(daily.reportDate)} (WIB)',
                    style: AppTypography.bodySmall(color: subtextColor),
                  ),
                ],
              ),
              _buildPeriodSwitcher(
                prevKey: const Key('btn_daily_prev_day'),
                resetKey: const Key('btn_daily_today'),
                nextKey: const Key('btn_daily_next_day'),
                resetLabel: 'Today',
                borderColor: borderColor,
                onPrev: () => _updateDailyDate(
                  _selectedDate.subtract(const Duration(days: 1)),
                ),
                onReset: () => _updateDailyDate(_jakartaToday()),
                onNext: () => _updateDailyDate(
                  _selectedDate.add(const Duration(days: 1)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = constraints.maxWidth < 520
                  ? constraints.maxWidth
                  : 240.0;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'ACTIVE SERVICE ORDERS',
                    value: '${daily.activeOrdersCount}',
                    subtitle: 'In intake, repair or QC',
                    icon: Icons.directions_car,
                    accentColor: AppColors.info,
                    cardKey: 'card_active_orders',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'COMPLETED TODAY',
                    value: '${daily.completedTodayCount}',
                    subtitle: 'Ready for delivery or closed',
                    icon: Icons.check_circle_outline,
                    accentColor: AppColors.success,
                    cardKey: 'card_completed_today',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'BAY OCCUPANCY',
                    value: '${daily.bayOccupancyRate.toStringAsFixed(1)}%',
                    subtitle: '${daily.baysOccupied} of ${daily.totalBays} active bays',
                    icon: Icons.garage,
                    accentColor: daily.bayOccupancyRate > 80.0
                        ? AppColors.warning
                        : AppColors.accentRed,
                    cardKey: 'card_bay_occupancy',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'SETTLED REVENUE TODAY',
                    value: CurrencyFormatter.formatIdr(daily.settledRevenueCents),
                    subtitle: 'Cash, Card, QRIS settled',
                    icon: Icons.payments_outlined,
                    accentColor: AppColors.success,
                    cardKey: 'card_settled_revenue',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 20),

          PitCard(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_outlined,
                        color: AppColors.warning,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL OUTSTANDING RECEIVABLES',
                            style: AppTypography.telemetrySmall(
                              color: subtextColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            CurrencyFormatter.formatIdr(
                              daily.outstandingReceivablesCents,
                            ),
                            key: const Key('text_outstanding_receivables'),
                            style: AppTypography.headlineMedium(
                              color: textColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Issued invoices pending full settlement from customers',
                            style: AppTypography.bodySmall(color: subtextColor),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const StatusBadge(
                  label: 'Pending Settlement',
                  type: StatusBadgeType.warning,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          PitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BAY CAPACITY & OCCUPANCY METRIC',
                  style: AppTypography.telemetrySmall(
                    color: subtextColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: (daily.totalBays > 0)
                        ? (daily.baysOccupied / daily.totalBays).clamp(0.0, 1.0)
                        : 0.0,
                    minHeight: 12,
                    backgroundColor: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      daily.bayOccupancyRate > 80.0
                          ? AppColors.warning
                          : AppColors.accentRed,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        '${daily.baysOccupied} Bays Engaged',
                        style: AppTypography.bodySmall(
                          color: textColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${daily.totalBays - daily.baysOccupied} Bays Available',
                        style: AppTypography.bodySmall(
                          color: AppColors.success,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _buildCompletedOrdersSection(
            context,
            daily.completedOrders,
            sectionKey: const Key('daily_completed_orders_section'),
            emptyMessage:
                'No completed or handed over service orders recorded for ${_formatDateLabel(daily.reportDate)}.',
          ),
        ],
      ),
    );
  }

  Widget _buildMonthlyTab(BuildContext context) {
    final monthly = _monthlyMetrics;
    if (monthly == null) {
      return const Center(child: Text('No monthly data available'));
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor =
        isDark ? AppColors.borderDark : AppColors.borderLight;

    return RefreshIndicator(
      onRefresh: _loadMetrics,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'MONTHLY FINANCIAL PERFORMANCE',
                    style: AppTypography.telemetrySmall(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${_formatMonthLabel(_selectedMonth)} (${_formatDateLabel(monthly.monthStart)} to ${_formatDateLabel(monthly.monthEnd)})',
                    style: AppTypography.bodySmall(color: subtextColor),
                  ),
                ],
              ),
              _buildPeriodSwitcher(
                prevKey: const Key('btn_monthly_prev_month'),
                resetKey: const Key('btn_monthly_current_month'),
                nextKey: const Key('btn_monthly_next_month'),
                resetLabel: 'Current Month',
                borderColor: borderColor,
                onPrev: () => _updateMonthlyDate(
                  DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1),
                ),
                onReset: () {
                  final today = _jakartaToday();
                  _updateMonthlyDate(DateTime(today.year, today.month, 1));
                },
                onNext: () => _updateMonthlyDate(
                  DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          LayoutBuilder(
            builder: (context, constraints) {
              final cardWidth = constraints.maxWidth < 520
                  ? constraints.maxWidth
                  : 240.0;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'ORDERS COMPLETED',
                    value: '${monthly.totalOrdersCompleted}',
                    subtitle: 'Delivered in selected month',
                    icon: Icons.task_alt,
                    accentColor: AppColors.info,
                    cardKey: 'card_monthly_completed',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'GROSS SETTLED REVENUE',
                    value: CurrencyFormatter.formatIdr(monthly.grossRevenueCents),
                    subtitle: 'Total settled payments',
                    icon: Icons.monetization_on_outlined,
                    accentColor: AppColors.success,
                    cardKey: 'card_gross_revenue',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'PARTS COGS CONSUMED',
                    value: CurrencyFormatter.formatIdr(monthly.partsCogsCents),
                    subtitle: 'Direct inventory cost',
                    icon: Icons.inventory_2_outlined,
                    accentColor: AppColors.warning,
                    cardKey: 'card_parts_cogs',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'LABOR REVENUE',
                    value: CurrencyFormatter.formatIdr(monthly.laborRevenueCents),
                    subtitle: 'Service operations total',
                    icon: Icons.handyman_outlined,
                    accentColor: AppColors.accentRed,
                    cardKey: 'card_labor_revenue',
                  ),
                  _buildMetricCard(
                    context,
                    width: cardWidth,
                    title: 'GROSS MARGIN',
                    value: CurrencyFormatter.formatIdr(monthly.grossMarginCents),
                    subtitle:
                        'Margin Rate: ${monthly.grossMarginPercentage.toStringAsFixed(1)}%',
                    icon: Icons.trending_up,
                    accentColor: AppColors.success,
                    cardKey: 'card_gross_margin',
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          PitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.star_outline,
                      color: AppColors.accentRed,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'TOP CONSUMED PARTS (BY VOLUME & COGS)',
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (monthly.topConsumedParts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'No parts consumption recorded for this period',
                        style: AppTypography.bodyMedium(color: subtextColor),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: monthly.topConsumedParts.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 16, color: borderColor),
                    itemBuilder: (context, index) {
                      final item = monthly.topConsumedParts[index];
                      return Row(
                        children: [
                          Container(
                            width: 28,
                            height: 28,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppColors.accentRed.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${index + 1}',
                              style: AppTypography.labelMedium(
                                color: AppColors.accentRed,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: AppTypography.labelLarge(
                                    color: textColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'SKU: ${item.sku}',
                                  style: AppTypography.bodySmall(
                                    color: subtextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                '${item.unitsConsumed} units',
                                style: AppTypography.labelMedium(
                                  color: textColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'COGS: ${CurrencyFormatter.formatIdr(item.totalCogsCents)}',
                                style: AppTypography.bodySmall(
                                  color: subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          PitCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.engineering_outlined,
                      color: AppColors.accentRed,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'MECHANIC WORKLOAD & INCENTIVE ALLOCATION',
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (monthly.mechanicWorkload.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'No mechanic workload recorded for this period',
                        style: AppTypography.bodyMedium(color: subtextColor),
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: monthly.mechanicWorkload.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 16, color: borderColor),
                    itemBuilder: (context, index) {
                      final item = monthly.mechanicWorkload[index];
                      return Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: isDark
                                ? AppColors.surfaceElevatedDark
                                : AppColors.surfaceElevatedLight,
                            child: Text(
                              item.fullName.isNotEmpty
                                  ? item.fullName[0].toUpperCase()
                                  : 'M',
                              style: TextStyle(
                                color: textColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.fullName,
                                  style: AppTypography.labelLarge(
                                    color: textColor,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${item.completedTasksCount} operations completed',
                                  style: AppTypography.bodySmall(
                                    color: subtextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              CurrencyFormatter.formatIdr(
                                item.totalIncentiveCents,
                              ),
                              style: AppTypography.labelMedium(
                                color: AppColors.success,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          _buildCompletedOrdersSection(
            context,
            monthly.completedOrders,
            sectionKey: const Key('monthly_completed_orders_section'),
            emptyMessage:
                'No completed or handed over service orders recorded for ${_formatMonthLabel(_selectedMonth)}.',
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodSwitcher({
    required Key prevKey,
    required Key resetKey,
    required Key nextKey,
    required String resetLabel,
    required Color borderColor,
    required VoidCallback onPrev,
    required VoidCallback onReset,
    required VoidCallback onNext,
  }) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        OutlinedButton(
          key: prevKey,
          onPressed: onPrev,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            side: BorderSide(color: borderColor),
          ),
          child: const Icon(Icons.chevron_left, size: 20),
        ),
        OutlinedButton(
          key: resetKey,
          onPressed: onReset,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            side: BorderSide(color: borderColor),
          ),
          child: Text(resetLabel),
        ),
        OutlinedButton(
          key: nextKey,
          onPressed: onNext,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            side: BorderSide(color: borderColor),
          ),
          child: const Icon(Icons.chevron_right, size: 20),
        ),
      ],
    );
  }

  Widget _buildCompletedOrdersSection(
    BuildContext context,
    List<CompletedOrderSummary> orders, {
    required Key sectionKey,
    required String emptyMessage,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final borderColor =
        isDark ? AppColors.borderDark : AppColors.borderLight;

    return PitCard(
      key: sectionKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.assignment_turned_in_outlined,
                    color: AppColors.accentRed,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'COMPLETED & HANDED OVER ORDERS',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label: '${orders.length} ORDERS',
                type: orders.isNotEmpty
                    ? StatusBadgeType.success
                    : StatusBadgeType.neutral,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (orders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.inbox_outlined,
                      size: 36,
                      color: subtextColor,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      emptyMessage,
                      style: AppTypography.bodyMedium(color: subtextColor),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: orders.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 18, color: borderColor),
              itemBuilder: (context, index) {
                final order = orders[index];
                final isFullyPaid = order.hasInvoice &&
                    order.amountPaidCents >= order.totalAmountCents;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          order.orderNumber,
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.plateBackground,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            order.licensePlate,
                            style: AppTypography.telemetrySmall(
                              color: AppColors.plateText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        StatusBadge(
                          label: order.status.toUpperCase(),
                          type: order.isClosed
                              ? StatusBadgeType.success
                              : StatusBadgeType.info,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${order.vehicleLabel} • Customer: ${order.customerName}',
                      style: AppTypography.bodySmall(color: subtextColor),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          order.hasInvoice
                              ? 'Invoice: ${order.invoiceNumber}'
                              : 'Invoice: Not issued yet',
                          style: AppTypography.telemetrySmall(
                            color: order.hasInvoice
                                ? textColor
                                : AppColors.warning,
                          ),
                        ),
                        if (order.hasInvoice)
                          Text(
                            'Paid ${CurrencyFormatter.formatIdr(order.amountPaidCents)} / ${CurrencyFormatter.formatIdr(order.totalAmountCents)}',
                            style: AppTypography.telemetrySmall(
                              color: isFullyPaid
                                  ? AppColors.success
                                  : AppColors.warning,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildMetricCard(
    BuildContext context, {
    double width = 240,
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accentColor,
    required String cardKey,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return SizedBox(
      width: width,
      child: PitCard(
        key: Key(cardKey),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.telemetrySmall(
                      color: subtextColor,
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Icon(icon, color: accentColor, size: 20),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: AppTypography.headlineMedium(
                color: textColor,
              ),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: AppTypography.bodySmall(color: subtextColor),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
