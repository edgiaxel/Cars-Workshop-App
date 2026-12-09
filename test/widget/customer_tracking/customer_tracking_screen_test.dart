import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/customer_tracking/data/customer_tracking_repository.dart';
import 'package:pitmate/features/customer_tracking/models/customer_tracking_model.dart';
import 'package:pitmate/features/customer_tracking/presentation/customer_tracking_screen.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';

class _FakeTrackingNotificationsNotifier extends NotificationsNotifier {
  @override
  NotificationsState build() => const NotificationsState();

  void emitRealtimeEvent() {
    state = state.copyWith(
      realtimeEventVersion: state.realtimeEventVersion + 1,
      lastEventType: 'INSERT',
    );
  }
}

class FakeAuthNotifier extends AuthNotifier {
  FakeAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class FakeCustomerTrackingRepository extends CustomerTrackingRepository {
  FakeCustomerTrackingRepository(
    this._summary, {
    this.historyOrders = const [],
    this.summariesByOrderId = const {},
  });

  final CustomerTrackingSummary _summary;
  final List<CustomerServiceOrderHistoryItem> historyOrders;
  final Map<String, CustomerTrackingSummary> summariesByOrderId;
  String? lastFetchedOrderId;
  int fetchSummaryCalls = 0;

  @override
  Future<String?> getCurrentCustomerId() async => 'cust-101';

  @override
  Future<CustomerTrackingSummary> fetchTrackingSummary({
    required String customerId,
    String? orderId,
  }) async {
    fetchSummaryCalls++;
    lastFetchedOrderId = orderId;
    if (orderId != null && summariesByOrderId.containsKey(orderId)) {
      return summariesByOrderId[orderId]!;
    }
    return _summary;
  }

  @override
  Future<List<CustomerServiceOrderHistoryItem>> fetchCustomerServiceHistory(
    String customerId,
  ) async {
    return historyOrders;
  }
}

void main() {
  const testProfile = UserProfile(
    id: 'user-1',
    role: UserRole.customer,
    fullName: 'Axel Zeed',
  );

  testWidgets('CustomerTrackingScreen renders empty state when no active order',
      (tester) async {
    final fakeRepo = FakeCustomerTrackingRepository(
      const CustomerTrackingSummary(hasActiveOrder: false),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          customerTrackingRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: CustomerTrackingScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('No Vehicle Currently in Service'), findsOneWidget);
    expect(find.text('Book Workshop Service'), findsOneWidget);
  });

  testWidgets('CustomerTrackingScreen renders vehicle header, 8-stage stepper, and tasks',
      (tester) async {
    final activeSummary = CustomerTrackingSummary(
      hasActiveOrder: true,
      orderId: 'so-1',
      orderNumber: 'SO-2026-0001',
      status: 'in_progress',
      currentStageIndex: 4,
      vehicleMake: 'Toyota',
      vehicleModel: 'GR Yaris',
      licensePlate: 'B 1234 TOY',
      mileageKm: 10450,
      timeline: const [
        TrackingTimelineStage(stage: 'Booking Confirmed', completed: true, active: false),
        TrackingTimelineStage(stage: 'Vehicle Intake & Bay Arrival', completed: true, active: false),
        TrackingTimelineStage(stage: 'Multi-Point Inspection', completed: true, active: false),
        TrackingTimelineStage(stage: 'Estimate & Authorization', completed: true, active: false),
        TrackingTimelineStage(stage: 'Active Workshop Repair', completed: false, active: true),
        TrackingTimelineStage(stage: 'Quality Control Inspection', completed: false, active: false),
        TrackingTimelineStage(stage: 'Ready for Delivery & Invoice', completed: false, active: false),
        TrackingTimelineStage(stage: 'Delivered & Order Closed', completed: false, active: false),
      ],
      tasks: const [
        TrackingTaskItem(id: 't-1', taskName: 'Motul 300V Oil Service', status: 'completed'),
      ],
      findings: const [
        TrackingFindingItem(
          id: 'f-1',
          category: 'Brakes',
          itemName: 'Front Brake Pads',
          severity: 'high',
          description: 'Pad thickness below 3mm',
        ),
      ],
      invoiceId: 'inv-1',
      totalAmountCents: 150000000,
      outstandingBalanceCents: 150000000,
    );

    final fakeRepo = FakeCustomerTrackingRepository(activeSummary);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          customerTrackingRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: CustomerTrackingScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Toyota GR Yaris'), findsOneWidget);
    expect(find.text('B 1234 TOY'), findsOneWidget);
    expect(find.text('Service Workflow Progress'), findsOneWidget);
    expect(find.text('Stage 5 of 8'), findsOneWidget);
    expect(find.text('Active Workshop Repair'), findsOneWidget);
    expect(find.text('Motul 300V Oil Service'), findsOneWidget);
    expect(find.text('Front Brake Pads'), findsOneWidget);
    expect(find.text('Invoice Ready for Payment'), findsOneWidget);
    expect(find.text('Pay Now'), findsOneWidget);
    expect(find.byKey(const Key('completed_service_history_section')), findsOneWidget);
  });

  testWidgets('CustomerTrackingScreen renders multi-order selector and COMPLETED SERVICE HISTORY even without active order on 375px',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final history = [
      CustomerServiceOrderHistoryItem(
        id: 'so-closed-1',
        orderNumber: 'SO-20261120-0001',
        status: 'closed',
        odometer: 15000,
        createdAt: DateTime(2026, 11, 20),
        updatedAt: DateTime(2026, 11, 20),
        vehicleMake: 'Toyota',
        vehicleModel: 'GR Yaris',
        licensePlate: 'B 1234 TOY',
        invoiceId: 'inv-closed-1',
        invoiceNumber: 'INV-20261120-0001',
        invoiceStatus: 'paid',
        totalAmountCents: 150000000,
        amountPaidCents: 150000000,
        outstandingBalanceCents: 0,
      ),
      CustomerServiceOrderHistoryItem(
        id: 'so-closed-2',
        orderNumber: 'SO-20261110-0002',
        status: 'completed',
        odometer: 14000,
        createdAt: DateTime(2026, 11, 10),
        updatedAt: DateTime(2026, 11, 10),
        vehicleMake: 'Honda',
        vehicleModel: 'Civic RS',
        licensePlate: 'B 777 HON',
      ),
    ];

    final secondSummary = CustomerTrackingSummary(
      hasActiveOrder: true,
      orderId: 'so-closed-2',
      orderNumber: 'SO-20261110-0002',
      status: 'completed',
      currentStageIndex: 6,
      vehicleMake: 'Honda',
      vehicleModel: 'Civic RS',
      licensePlate: 'B 777 HON',
    );

    final fakeRepo = FakeCustomerTrackingRepository(
      const CustomerTrackingSummary(hasActiveOrder: false),
      historyOrders: history,
      summariesByOrderId: {'so-closed-2': secondSummary},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          customerTrackingRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: CustomerTrackingScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('tracking_multi_order_selector')), findsOneWidget);
    expect(find.text('No Vehicle Currently in Service'), findsOneWidget);
    expect(find.text('COMPLETED SERVICE HISTORY'), findsOneWidget);
    expect(find.text('SO-20261120-0001'), findsOneWidget);
    expect(find.text('SO-20261110-0002'), findsOneWidget);
    expect(find.byKey(const Key('btn_history_view_invoice_so-closed-1')), findsOneWidget);

    // Inspect second order
    final inspectBtn = find.byKey(const Key('btn_history_inspect_so-closed-2'));
    await tester.ensureVisible(inspectBtn);
    await tester.tap(inspectBtn);
    await tester.pumpAndSettle();

    expect(fakeRepo.lastFetchedOrderId, 'so-closed-2');
    expect(find.text('Honda Civic RS'), findsOneWidget);
  });

  testWidgets(
      'CustomerTrackingScreen shows template badges on active & history cards on 320px and silently refreshes on realtimeEventVersion',
      (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeNotif = _FakeTrackingNotificationsNotifier();
    final activeSummary = CustomerTrackingSummary(
      hasActiveOrder: true,
      orderId: 'so-tpl-1',
      orderNumber: 'SO-2026-0901',
      status: 'in_progress',
      serviceTemplateId: 'tpl-oil',
      serviceTemplateName: 'Oil Change Service',
      currentStageIndex: 4,
      vehicleMake: 'Toyota',
      vehicleModel: 'GR Yaris',
      licensePlate: 'B 1234 TOY',
      mileageKm: 10450,
      invoiceId: 'inv-1',
      totalAmountCents: 65500000,
      outstandingBalanceCents: 65500000,
    );

    final history = [
      CustomerServiceOrderHistoryItem(
        id: 'so-hist-1',
        orderNumber: 'SO-2026-0800',
        status: 'closed',
        odometer: 9000,
        serviceTemplateName: 'Full Tune-Up Package',
        createdAt: DateTime(2026, 11, 20),
        updatedAt: DateTime(2026, 11, 20),
        vehicleMake: 'Toyota',
        vehicleModel: 'GR Yaris',
        licensePlate: 'B 1234 TOY',
      ),
    ];

    final fakeRepo = FakeCustomerTrackingRepository(
      activeSummary,
      historyOrders: history,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(testProfile)),
          ),
          customerTrackingRepositoryProvider.overrideWithValue(fakeRepo),
          notificationsNotifierProvider.overrideWith(() => fakeNotif),
        ],
        child: const MaterialApp(
          home: CustomerTrackingScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('badge_tracking_service_template')), findsOneWidget);
    expect(find.text('Oil Change Service'), findsOneWidget);
    expect(find.byKey(const Key('badge_history_template_so-hist-1')), findsOneWidget);
    expect(find.text('Full Tune-Up Package'), findsOneWidget);
    expect(fakeRepo.fetchSummaryCalls, 1);

    fakeNotif.emitRealtimeEvent();
    await tester.pumpAndSettle();
    expect(fakeRepo.fetchSummaryCalls, 2);
  });
}
