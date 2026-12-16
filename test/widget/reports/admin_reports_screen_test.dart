import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/reports/data/reports_repository.dart';
import 'package:pitmate/features/reports/models/workshop_metrics_model.dart';
import 'package:pitmate/features/reports/presentation/admin_reports_screen.dart';

class FakeAuthNotifier extends AuthNotifier {
  FakeAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class FakeReportsRepository extends ReportsRepository {
  FakeReportsRepository({
    required this.daily,
    required this.monthly,
  });

  final WorkshopDailyMetrics daily;
  final WorkshopMonthlyMetrics monthly;
  DateTime? lastRequestedDailyDate;
  DateTime? lastRequestedMonthlyDate;

  @override
  Future<WorkshopDailyMetrics> fetchDailyMetrics([DateTime? date]) async {
    lastRequestedDailyDate = date;
    return daily;
  }

  @override
  Future<WorkshopMonthlyMetrics> fetchMonthlyMetrics([DateTime? month]) async {
    lastRequestedMonthlyDate = month;
    return monthly;
  }
}

void main() {
  const adminProfile = UserProfile(
    id: 'admin-1',
    role: UserRole.admin,
    fullName: 'Toto Wolf',
  );

  final sampleDaily = WorkshopDailyMetrics(
    reportDate: DateTime(2026, 11, 24),
    activeOrdersCount: 4,
    completedTodayCount: 2,
    totalBays: 5,
    baysOccupied: 1,
    bayOccupancyRate: 20.0,
    settledRevenueCents: 150000,
    outstandingReceivablesCents: 25000,
    completedOrders: const [
      CompletedOrderSummary(
        id: 'so-daily-1',
        orderNumber: 'SO-20261124-0001',
        status: 'closed',
        licensePlate: 'B 1234 PIT',
        vehicleLabel: 'Honda Civic',
        customerName: 'Axel Zeed',
        invoiceNumber: 'INV-20261124-0001',
        totalAmountCents: 150000,
        amountPaidCents: 150000,
      ),
    ],
  );

  final sampleMonthly = WorkshopMonthlyMetrics(
    monthStart: DateTime(2026, 11, 1),
    monthEnd: DateTime(2026, 11, 30),
    totalOrdersCompleted: 12,
    grossRevenueCents: 550000,
    partsCogsCents: 120000,
    laborRevenueCents: 350000,
    grossMarginCents: 430000,
    topConsumedParts: const [
      TopPartMetric(
        sku: 'OIL-5W30',
        name: 'Full Synthetic Engine Oil',
        unitsConsumed: 15,
        totalCogsCents: 45000,
      ),
    ],
    mechanicWorkload: const [
      MechanicWorkloadMetric(
        mechanicId: 'm-1',
        fullName: 'Lewis Hamilton',
        completedTasksCount: 8,
        totalIncentiveCents: 75000,
      ),
    ],
    completedOrders: const [
      CompletedOrderSummary(
        id: 'so-monthly-1',
        orderNumber: 'SO-20261124-0002',
        status: 'completed',
        licensePlate: 'B 9999 PIT',
        vehicleLabel: 'Toyota GR Yaris',
        customerName: 'Carlos Sainz',
        invoiceNumber: null,
        totalAmountCents: 0,
        amountPaidCents: 0,
      ),
    ],
  );

  testWidgets('AdminReportsScreen renders daily telemetry metrics, completed orders, date/month switchers, and handles tab switching',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = FakeReportsRepository(
      daily: sampleDaily,
      monthly: sampleMonthly,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(adminProfile)),
          ),
          reportsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminReportsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Verify Title and Telemetry
    expect(find.text('Workshop Reports & Analytics'), findsOneWidget);
    expect(find.text('FINANCIAL TELEMETRY'), findsOneWidget);

    // Verify Daily KPI values
    expect(find.text('ACTIVE SERVICE ORDERS'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('COMPLETED TODAY'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('20.0%'), findsOneWidget);
    expect(find.text('Rp 1.500'), findsOneWidget);
    expect(find.text('Rp 250'), findsOneWidget);
    expect(find.text('1 Bays Engaged'), findsOneWidget);
    expect(find.text('4 Bays Available'), findsOneWidget);

    // Verify Daily Completed Orders & Date Switcher
    expect(find.byKey(const Key('daily_completed_orders_section')), findsOneWidget);
    expect(find.text('COMPLETED & HANDED OVER ORDERS'), findsOneWidget);
    expect(find.text('SO-20261124-0001'), findsOneWidget);
    expect(find.text('B 1234 PIT'), findsOneWidget);
    expect(find.text('Invoice: INV-20261124-0001'), findsOneWidget);

    await tester.tap(find.byKey(const Key('btn_daily_prev_day')));
    await tester.pumpAndSettle();
    expect(fakeRepo.lastRequestedDailyDate, isNotNull);

    // Switch to Monthly tab
    await tester.tap(find.byKey(const Key('tab_monthly_reports')));
    await tester.pumpAndSettle();

    // Verify Monthly Financials & Breakdowns
    expect(find.text('MONTHLY FINANCIAL PERFORMANCE'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('Rp 5.500'), findsOneWidget);
    expect(find.text('Rp 1.200'), findsOneWidget);
    expect(find.text('Rp 3.500'), findsOneWidget);
    expect(find.text('Rp 4.300'), findsOneWidget);

    // Verify Top Consumed Parts & Mechanic Workload
    expect(find.text('Full Synthetic Engine Oil'), findsOneWidget);
    expect(find.text('SKU: OIL-5W30'), findsOneWidget);
    expect(find.text('15 units'), findsOneWidget);
    expect(find.text('COGS: Rp 450'), findsOneWidget);

    expect(find.text('Lewis Hamilton'), findsOneWidget);
    expect(find.text('8 operations completed'), findsOneWidget);
    expect(find.text('Rp 750'), findsOneWidget);

    // Verify Monthly Completed Orders & Month Switcher
    final monthlyCompletedFinder =
        find.byKey(const Key('monthly_completed_orders_section'));
    await tester.ensureVisible(monthlyCompletedFinder);
    await tester.pumpAndSettle();
    expect(find.text('SO-20261124-0002'), findsOneWidget);
    expect(find.text('B 9999 PIT'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('btn_monthly_prev_month')));
    await tester.tap(find.byKey(const Key('btn_monthly_prev_month')));
    await tester.pumpAndSettle();
    expect(fakeRepo.lastRequestedMonthlyDate, isNotNull);
  });

  testWidgets('AdminReportsScreen renders cleanly at 375px mobile width', (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = FakeReportsRepository(
      daily: WorkshopDailyMetrics(
        reportDate: DateTime(2026, 12, 1),
        activeOrdersCount: 1,
        completedTodayCount: 0,
        totalBays: 5,
        baysOccupied: 1,
        bayOccupancyRate: 20.0,
        settledRevenueCents: 0,
        outstandingReceivablesCents: 0,
      ),
      monthly: sampleMonthly,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(adminProfile)),
          ),
          reportsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminReportsScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();
    final emptyMsgFinder =
        find.textContaining('No completed or handed over service orders');
    await tester.scrollUntilVisible(
      emptyMsgFinder,
      200.0,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(emptyMsgFinder, findsOneWidget);
  });

  testWidgets(
      'renders 3-segment channel mix, payment settlement channel, and completed order channel filters at 1280px and 375px',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const channelBreakdown = ChannelBreakdown(
      walkIn: ChannelSegmentMetric(
        ordersCount: 3,
        completedOrdersCount: 2,
        settledRevenueCents: 30000000,
        averageTicketCents: 15000000,
      ),
      registeredAdmin: ChannelSegmentMetric(
        ordersCount: 2,
        completedOrdersCount: 1,
        settledRevenueCents: 20000000,
        averageTicketCents: 20000000,
      ),
      registeredApp: ChannelSegmentMetric(
        ordersCount: 5,
        completedOrdersCount: 4,
        settledRevenueCents: 50000000,
        averageTicketCents: 12500000,
      ),
    );

    const paymentMethods = [
      PaymentMethodChannelMetric(
        method: 'cash',
        count: 3,
        totalCents: 50000000,
        adminCounterCents: 50000000,
        customerAppCents: 0,
      ),
      PaymentMethodChannelMetric(
        method: 'qris',
        count: 4,
        totalCents: 50000000,
        adminCounterCents: 0,
        customerAppCents: 50000000,
      ),
    ];

    const approvals = ApprovalChannelSummary(
      adminCounterCount: 3,
      customerAppCount: 4,
    );

    final dailyWithChannels = WorkshopDailyMetrics(
      reportDate: DateTime(2026, 12, 16),
      activeOrdersCount: 3,
      completedTodayCount: 7,
      totalBays: 5,
      baysOccupied: 2,
      bayOccupancyRate: 40.0,
      settledRevenueCents: 100000000,
      outstandingReceivablesCents: 0,
      channelBreakdown: channelBreakdown,
      paymentMethodBreakdown: paymentMethods,
      approvalChannelSummary: approvals,
      completedOrders: const [
        CompletedOrderSummary(
          id: 'so-w1',
          orderNumber: 'SO-WALKIN-01',
          status: 'closed',
          licensePlate: 'B 1111 WLK',
          vehicleLabel: 'Toyota Avanza',
          customerName: 'Walk-in Guest',
          invoiceNumber: 'INV-WLK-01',
          totalAmountCents: 15000000,
          amountPaidCents: 15000000,
          transactionChannel: 'walk_in',
          paymentChannel: 'admin_counter',
        ),
        CompletedOrderSummary(
          id: 'so-a1',
          orderNumber: 'SO-APP-01',
          status: 'closed',
          licensePlate: 'B 2222 APP',
          vehicleLabel: 'Honda Civic',
          customerName: 'App Customer',
          invoiceNumber: 'INV-APP-01',
          totalAmountCents: 25000000,
          amountPaidCents: 25000000,
          transactionChannel: 'registered_app',
          paymentChannel: 'customer_app',
        ),
      ],
    );

    final monthlyWithChannels = WorkshopMonthlyMetrics(
      monthStart: DateTime(2026, 12, 1),
      monthEnd: DateTime(2026, 12, 31),
      totalOrdersCompleted: 7,
      grossRevenueCents: 100000000,
      partsCogsCents: 25000000,
      laborRevenueCents: 60000000,
      grossMarginCents: 75000000,
      channelBreakdown: channelBreakdown,
      paymentMethodBreakdown: paymentMethods,
      approvalChannelSummary: approvals,
      completedOrders: dailyWithChannels.completedOrders,
    );

    final fakeRepo = FakeReportsRepository(
      daily: dailyWithChannels,
      monthly: monthlyWithChannels,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(adminProfile)),
          ),
          reportsRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminReportsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('daily_channel_mix_card')), findsOneWidget);
    expect(find.byKey(const Key('channel_segment_walk_in')), findsOneWidget);
    expect(
      find.byKey(const Key('channel_segment_registered_admin')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('channel_segment_registered_app')),
      findsOneWidget,
    );
    expect(find.text('Walk-in (Admin Counter)'), findsOneWidget);
    expect(find.text('Registered (Admin Counter)'), findsOneWidget);
    expect(find.text('Registered (Customer App)'), findsOneWidget);
    expect(find.textContaining('3 approvals', findRichText: true), findsOneWidget);
    expect(find.textContaining('4 approvals', findRichText: true), findsOneWidget);

    expect(find.byKey(const Key('daily_payment_channel_card')), findsOneWidget);
    expect(find.text('CASH'), findsOneWidget);
    expect(find.text('QRIS'), findsOneWidget);

    // Filter completed orders by Walk-in chip
    final walkInFilter = find.byKey(const Key('chip_orders_filter_walk_in'));
    await tester.scrollUntilVisible(
      walkInFilter,
      200.0,
      scrollable: find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(walkInFilter);
    await tester.pumpAndSettle();

    expect(find.text('SO-WALKIN-01'), findsOneWidget);
    expect(find.text('SO-APP-01'), findsNothing);

    // Switch to Monthly tab and verify mobile layout has zero exceptions
    tester.view.physicalSize = const Size(375, 812);
    await tester.tap(find.byKey(const Key('tab_monthly_reports')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('monthly_channel_mix_card')), findsOneWidget);
    expect(
      find.byKey(const Key('monthly_payment_channel_card')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
