import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/errors/app_exception.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/admin/presentation/admin_bookings_screen.dart';
import 'package:pitmate/features/admin/presentation/widgets/customer_intake_modal.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_orders/data/repositories/service_order_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class _FakeAdminBookingRepository extends BookingRepository {
  _FakeAdminBookingRepository(
    this.store, {
    this.customersWithVehicles = const [],
  });

  final List<BookingModel> store;
  final List<Map<String, dynamic>> customersWithVehicles;
  Map<String, dynamic>? createdBookingPayload;
  int fetchCalls = 0;

  @override
  Future<List<BookingModel>> fetchAdminBookings({BookingStatus? status}) async {
    fetchCalls++;
    if (status == null) return List.from(store);
    return store.where((b) => b.status == status).toList();
  }

  @override
  Future<List<Map<String, dynamic>>> fetchCustomersWithVehicles() async =>
      List<Map<String, dynamic>>.from(customersWithVehicles);

  @override
  Future<BookingModel> createBooking(Map<String, dynamic> data) async {
    createdBookingPayload = data;
    final created = BookingModel(
      id: 'bk-new-1',
      customerId: data['customer_id'] as String,
      vehicleId: data['vehicle_id'] as String,
      bookingDate: DateTime.parse(data['booking_date'] as String),
      timeSlot: data['time_slot'] as String,
      serviceType: data['service_type'] as String,
      customerNotes: data['customer_notes'] as String?,
      adminNotes: data['admin_notes'] as String?,
      status: BookingStatus.fromString(data['status'] as String?),
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
      customerName: 'Alex Pratama',
      vehiclePlate: 'B 9912 SPO',
      vehicleMake: 'Honda',
      vehicleModel: 'Civic Type R',
    );
    store.insert(0, created);
    return created;
  }

  @override
  Future<BookingModel> updateBookingStatus(
    String bookingId,
    BookingStatus status, {
    String? adminNotes,
  }) async {
    final idx = store.indexWhere((b) => b.id == bookingId);
    final updated = store[idx].copyWith(status: status, adminNotes: adminNotes);
    store[idx] = updated;
    return updated;
  }
}

class _FakeIntakeServiceOrderRepository extends ServiceOrderRepository {
  String? capturedCustomerId;
  String? capturedVehicleId;
  String? capturedBookingId;
  String? capturedMechanicId;
  int? capturedOdometer;
  String? capturedServiceTemplateId;
  String? capturedWorkflowMode;
  List<Map<String, dynamic>>? capturedCustomChecklist;

  @override
  Future<ServiceOrderModel> createIntake({
    required String customerId,
    required String vehicleId,
    required int odometer,
    required String customerComplaint,
    String intakeType = 'walk_in',
    String? bookingId,
    String? fuelLevel,
    String? initialNotes,
    String assignedBay = 'Bay 01',
    String? mechanicId,
    String? serviceTemplateId,
    String workflowMode = 'scoped',
    List<Map<String, dynamic>>? customChecklist,
  }) async {
    capturedCustomerId = customerId;
    capturedVehicleId = vehicleId;
    capturedBookingId = bookingId;
    capturedMechanicId = mechanicId;
    capturedOdometer = odometer;
    capturedServiceTemplateId = serviceTemplateId;
    capturedWorkflowMode = workflowMode;
    capturedCustomChecklist = customChecklist;

    return ServiceOrderModel(
      id: 'so-intake-1',
      orderNumber: 'SO-2026-0991',
      customerId: customerId,
      vehicleId: vehicleId,
      bookingId: bookingId,
      intakeType: intakeType,
      odometer: odometer,
      customerComplaint: customerComplaint,
      fuelLevel: fuelLevel,
      initialNotes: initialNotes,
      status: 'inspection_pending',
      assignedBay: assignedBay,
      serviceTemplateId: serviceTemplateId,
      workflowMode: workflowMode,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    );
  }
}

void main() {
  List<BookingModel> buildSampleBookings() => [
        BookingModel(
          id: 'bk-adm-01',
          customerId: 'cust-1',
          vehicleId: 'veh-1',
          bookingDate: DateTime(2026, 11, 25),
          timeSlot: '08:00 - 10:00',
          serviceType: 'Periodic Service',
          customerNotes: 'Routine inspection',
          status: BookingStatus.confirmed,
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
          customerName: 'Axel Zeed',
          customerPhone: '+62 812-0000-0001',
          vehiclePlate: 'B 2044 RFS',
          vehicleMake: 'Toyota',
          vehicleModel: 'GR Yaris',
        ),
        BookingModel(
          id: 'bk-adm-02',
          customerId: 'cust-2',
          vehicleId: 'veh-2',
          bookingDate: DateTime(2026, 11, 26),
          timeSlot: '10:00 - 12:00',
          serviceType: 'Brake Service',
          customerNotes: 'Brake check',
          status: BookingStatus.pending,
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
          customerName: 'Bambang Soediro',
          customerPhone: '+62 812-0000-0002',
          vehiclePlate: 'B 9912 SPO',
          vehicleMake: 'Honda',
          vehicleModel: 'Civic RS',
        ),
        BookingModel(
          id: 'bk-adm-03',
          customerId: 'cust-3',
          vehicleId: 'veh-3',
          bookingDate: DateTime(2026, 11, 27),
          timeSlot: '13:00 - 15:00',
          serviceType: 'Engine Diagnostics',
          status: BookingStatus.checked_in,
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
          customerName: 'Rian Hidayat',
          customerPhone: '+62 812-0000-0003',
          vehiclePlate: 'B 3021 RFS',
          vehicleMake: 'BMW',
          vehicleModel: '320i',
        ),
      ];

  Widget buildScreen() {
    final samples = buildSampleBookings();
    final repo = _FakeAdminBookingRepository(samples);
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminBookingsScreen(
          initialBookings: samples,
          bookingRepository: repo,
        ),
      ),
    );
  }

  group('AdminBookingsScreen', () {
    testWidgets('displays KPI summary tiles and booking cards', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      expect(find.text('TOTAL BOOKINGS'), findsOneWidget);
      expect(find.text('PENDING REVIEW'), findsWidgets);
      expect(find.text('CONFIRMED'), findsWidgets);
      expect(find.text('CHECKED IN'), findsWidgets);

      expect(find.text('Axel Zeed'), findsOneWidget);
      expect(find.text('Bambang Soediro'), findsOneWidget);
      expect(find.text('Rian Hidayat'), findsOneWidget);
    });

    testWidgets('filters booking cards via search input', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final searchField = find.byKey(const Key('admin-booking-search-input'));
      await tester.enterText(searchField, 'Bambang');
      await tester.pumpAndSettle();

      expect(find.text('Bambang Soediro'), findsOneWidget);
      expect(find.text('Axel Zeed'), findsNothing);
    });

    testWidgets('approves pending booking and updates status to confirmed', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final approveBtn = find.byKey(const Key('approve-booking-btn-bk-adm-02'));
      await tester.ensureVisible(approveBtn);
      await tester.pumpAndSettle();
      await tester.tap(approveBtn);
      await tester.pumpAndSettle();

      expect(find.text('Booking for Bambang Soediro confirmed.'), findsOneWidget);
      expect(find.byKey(const Key('intake-checkin-btn-bk-adm-02')), findsOneWidget);
    });

    testWidgets('verify-before-intake guard blocks intake on pending and rescheduled bookings until confirmed', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookings = [
        ...buildSampleBookings(),
        BookingModel(
          id: 'bk-adm-04',
          customerId: 'cust-4',
          vehicleId: 'veh-4',
          bookingDate: DateTime(2026, 11, 28),
          timeSlot: '15:00 - 17:00',
          serviceType: 'Oil Service',
          status: BookingStatus.rescheduled,
          createdAt: DateTime(2026, 11, 20),
          updatedAt: DateTime(2026, 11, 20),
          customerName: 'Dina Kusuma',
          customerPhone: '+62 812-0000-0004',
          vehiclePlate: 'B 4411 KSM',
          vehicleMake: 'Mazda',
          vehicleModel: 'CX-5',
        ),
      ];
      final repo = _FakeAdminBookingRepository(bookings);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminBookingsScreen(
              initialBookings: bookings,
              bookingRepository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Confirmed booking exposes INTAKE CHECK-IN
      expect(find.byKey(const Key('intake-checkin-btn-bk-adm-01')), findsOneWidget);

      // Pending and rescheduled bookings hide INTAKE CHECK-IN and show hint + Verify / Confirm
      expect(find.byKey(const Key('intake-checkin-btn-bk-adm-02')), findsNothing);
      expect(find.byKey(const Key('intake-checkin-btn-bk-adm-04')), findsNothing);
      expect(find.byKey(const Key('verify-before-intake-hint-bk-adm-02')), findsOneWidget);
      expect(find.byKey(const Key('verify-before-intake-hint-bk-adm-04')), findsOneWidget);
      expect(find.text('Verify booking before check-in'), findsNWidgets(2));
      expect(find.text('VERIFY / CONFIRM'), findsNWidgets(2));
    });

    testWidgets('checked_in booking hides Confirm/Reject/Intake and navigates to Workshop Floor on VIEW FLOOR', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookings = buildSampleBookings();
      final repo = _FakeAdminBookingRepository(bookings);
      final router = GoRouter(
        initialLocation: RoutePaths.adminBookings,
        routes: [
          GoRoute(
            path: RoutePaths.adminBookings,
            builder: (_, _) => AdminBookingsScreen(
              initialBookings: bookings,
              bookingRepository: repo,
            ),
          ),
          GoRoute(
            path: RoutePaths.adminWorkshopFloor,
            builder: (_, _) => const Scaffold(
              body: Center(child: Text('FLOOR_ROUTE_TARGET')),
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp.router(
            theme: AppTheme.lightTheme,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('approve-booking-btn-bk-adm-03')), findsNothing);
      expect(find.byKey(const Key('reject-booking-btn-bk-adm-03')), findsNothing);
      expect(find.byKey(const Key('reschedule-booking-btn-bk-adm-03')), findsNothing);
      expect(find.byKey(const Key('intake-checkin-btn-bk-adm-03')), findsNothing);

      final viewFloorBtn = find.byKey(const Key('view-floor-btn-bk-adm-03'));
      expect(viewFloorBtn, findsOneWidget);
      await tester.ensureVisible(viewFloorBtn);
      await tester.tap(viewFloorBtn);
      await tester.pumpAndSettle();

      expect(find.text('FLOOR_ROUTE_TARGET'), findsOneWidget);
    });

    testWidgets('rejects booking with specified reason', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final rejectBtn = find.byKey(const Key('reject-booking-btn-bk-adm-02'));
      await tester.ensureVisible(rejectBtn);
      await tester.pumpAndSettle();
      await tester.tap(rejectBtn);
      await tester.pumpAndSettle();

      expect(find.text('Reject Booking Request'), findsOneWidget);
      final reasonField = find.byKey(const Key('reject-reason-input'));
      await tester.enterText(reasonField, 'Workshop at maximum bay capacity');
      await tester.pumpAndSettle();

      final confirmRejectBtn = find.byKey(const Key('confirm-reject-booking-button'));
      await tester.tap(confirmRejectBtn);
      await tester.pumpAndSettle();

      expect(find.text('Booking rejected.'), findsOneWidget);
    });

    testWidgets('opens Customer Intake Modal when tapping intake check-in', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final intakeBtn = find.byKey(const Key('intake-checkin-btn-bk-adm-01'));
      await tester.ensureVisible(intakeBtn);
      await tester.pumpAndSettle();
      await tester.tap(intakeBtn);
      await tester.pumpAndSettle();

      expect(find.text('BOOKING INTAKE CHECK-IN'), findsOneWidget);
      expect(find.byKey(const Key('intake-mechanic-dropdown')), findsOneWidget);
      expect(find.byKey(const Key('submit-intake-button')), findsOneWidget);
    });

    testWidgets('CustomerIntakeModal assigns inspection mechanic and blocks unconfirmed booking', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookings = buildSampleBookings();
      final pendingBooking = bookings[1];
      final confirmedBooking = bookings[0];
      final fakeOrderRepo = _FakeIntakeServiceOrderRepository();

      // Part 1: Pending booking is blocked inside modal
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CustomerIntakeModal(
              key: const ValueKey('intake-modal-pending'),
              booking: pendingBooking,
              serviceOrderRepository: fakeOrderRepo,
              initialCustomers: const [],
              initialMechanics: const [
                {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('intake-booking-unverified-banner')), findsOneWidget);
      final blockedSubmit = tester.widget<ElevatedButton>(
        find.byKey(const Key('submit-intake-button')),
      );
      expect(blockedSubmit.onPressed, isNull);

      // Part 2: Confirmed booking allows selecting mechanicId and forwards it to createIntake
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CustomerIntakeModal(
              key: const ValueKey('intake-modal-confirmed'),
              booking: confirmedBooking,
              serviceOrderRepository: fakeOrderRepo,
              initialCustomers: const [],
              initialMechanics: const [
                {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
                {'id': 'mech-2', 'full_name': 'Carlos Sainz'},
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('intake-odometer-input')), '24500');
      final mechDropdown = find.byKey(const Key('intake-mechanic-dropdown'));
      await tester.ensureVisible(mechDropdown);
      await tester.tap(mechDropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Carlos Sainz').last);
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('submit-intake-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeOrderRepo.capturedBookingId, confirmedBooking.id);
      expect(fakeOrderRepo.capturedMechanicId, 'mech-2');
      expect(fakeOrderRepo.capturedOdometer, 24500);
    });

    testWidgets('opens Walk-in Intake Modal via action button', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final newIntakeBtn = find.byKey(const Key('admin-new-walkin-intake-btn'));
      await tester.ensureVisible(newIntakeBtn);
      await tester.pumpAndSettle();
      await tester.tap(newIntakeBtn);
      await tester.pumpAndSettle();

      expect(find.text('WORKSHOP VEHICLE INTAKE'), findsOneWidget);
      expect(find.byKey(const Key('intake-mode-registered')), findsOneWidget);
      expect(find.byKey(const Key('intake-mode-walk-in')), findsOneWidget);
      expect(find.byKey(const Key('intake-mechanic-dropdown')), findsOneWidget);
    });

    testWidgets('Admin NEW BOOKING sheet creates booking for existing customer and auto-loads vehicles', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookings = buildSampleBookings();
      final repo = _FakeAdminBookingRepository(
        bookings,
        customersWithVehicles: [
          {
            'id': 'cust-existing-1',
            'full_name': 'Alex Pratama',
            'phone_number': '+62 812-9988-7766',
            'email': 'alex@pitmate.id',
            'vehicles': [
              {
                'id': 'veh-existing-1',
                'license_plate': 'B 9912 SPO',
                'make': 'Honda',
                'model': 'Civic Type R',
              },
            ],
          },
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminBookingsScreen(
              bookingRepository: repo,
              initialBookings: bookings,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_admin_new_booking')));
      await tester.pumpAndSettle();

      expect(find.text('SCHEDULE NEW BOOKING'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('admin-new-booking-customer-notes')),
        'Scheduled 40k km fluid flush',
      );
      await tester.enterText(
        find.byKey(const Key('admin-new-booking-admin-notes')),
        'VIP morning bay',
      );

      final submitBtn =
          find.byKey(const Key('submit-admin-new-booking-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repo.createdBookingPayload?['customer_id'], 'cust-existing-1');
      expect(repo.createdBookingPayload?['vehicle_id'], 'veh-existing-1');
      expect(repo.createdBookingPayload?['status'], 'confirmed');
      expect(
        repo.createdBookingPayload?['customer_notes'],
        'Scheduled 40k km fluid flush',
      );
    });

    testWidgets('AdminBookingsScreen renders cleanly without overflow on 375px mobile', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(375, 812);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('btn_admin_new_booking')), findsOneWidget);
    });

    testWidgets('M10: displays booking serviceTemplateName pill and preselects template in intake modal', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 1);
      final tplRepo = _FakeIntakeTemplateRepository([
        ServiceTemplateModel(
          id: 'tpl-oil-1',
          code: 'TPL-OIL',
          name: 'Oil Change Service',
          templateKind: TemplateKind.template,
          category: 'oil',
          estimatedDurationMinutes: 30,
          baseLaborPriceCents: 15000000,
          inspectionItems: const [
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Engine Oil'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Oil Filter'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Drain Plug'),
          ],
          createdAt: now,
          updatedAt: now,
        ),
        ServiceTemplateModel(
          id: 'tpl-full-1',
          code: 'TPL-FULL-INSPECT',
          name: 'Full Multi-Point Inspection (5 Categories)',
          templateKind: TemplateKind.template,
          category: 'full_inspection',
          estimatedDurationMinutes: 45,
          baseLaborPriceCents: 15000000,
          inspectionItems: List.generate(
            17,
            (i) => InspectionCheckItem(
              category: 'Cat ${i % 5}',
              itemName: 'Check $i',
            ),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      ]);

      final bookings = [
        buildSampleBookings().first.copyWith(
              serviceTemplateId: 'tpl-oil-1',
              serviceTemplateName: 'Oil Change Service',
            ),
      ];
      final repo = _FakeAdminBookingRepository(bookings);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminBookingsScreen(
              initialBookings: bookings,
              bookingRepository: repo,
              templateRepository: tplRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('booking-template-pill-bk-adm-01')),
        findsOneWidget,
      );
      expect(find.text('OIL CHANGE SERVICE'), findsOneWidget);

      await tester.tap(find.byKey(const Key('intake-checkin-btn-bk-adm-01')));
      await tester.pumpAndSettle();

      expect(
        find.text('Oil Change Service - 3 checks - 30 min'),
        findsOneWidget,
      );
    });

    testWidgets('M10: CustomerIntakeModal supports templates, Full 17-Point, custom checklist, and error fallback', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1200);
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 1);
      final tplRepo = _FakeIntakeTemplateRepository([
        ServiceTemplateModel(
          id: 'tpl-oil-1',
          code: 'TPL-OIL',
          name: 'Oil Change Service',
          templateKind: TemplateKind.template,
          category: 'oil',
          estimatedDurationMinutes: 30,
          baseLaborPriceCents: 15000000,
          inspectionItems: const [
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Engine Oil'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Oil Filter'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Drain Plug'),
          ],
          createdAt: now,
          updatedAt: now,
        ),
        ServiceTemplateModel(
          id: 'tpl-full-1',
          code: 'TPL-FULL-INSPECT',
          name: 'Full Multi-Point Inspection (5 Categories)',
          templateKind: TemplateKind.template,
          category: 'full_inspection',
          estimatedDurationMinutes: 45,
          baseLaborPriceCents: 15000000,
          inspectionItems: List.generate(
            17,
            (i) => InspectionCheckItem(
              category: 'Cat ${i % 5}',
              itemName: 'Check $i',
            ),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      ]);
      final fakeOrderRepo = _FakeIntakeServiceOrderRepository();
      final customers = [
        const CustomerLookupItem(
          id: 'cust-1',
          fullName: 'Axel Zeed',
          phoneNumber: '+62 812-0000-0001',
          vehicles: [
            VehicleLookupItem(
              id: 'veh-1',
              licensePlate: 'B 2044 RFS',
              make: 'Toyota',
              model: 'GR Yaris',
              year: 2024,
              mileage: 12000,
            ),
          ],
        ),
      ];

      // 1. Custom checklist submission
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CustomerIntakeModal(
              key: const ValueKey('intake-m10-custom'),
              serviceOrderRepository: fakeOrderRepo,
              templateRepository: tplRepo,
              initialCustomers: customers,
              initialMechanics: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('intake-scope-custom')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('intake-custom-check-category-0')),
        'Exhaust',
      );
      await tester.enterText(
        find.byKey(const Key('intake-custom-check-name-0')),
        'Catalytic Converter',
      );
      await tester.enterText(
        find.byKey(const Key('intake-complaint-input')),
        'Rattle under exhaust',
      );

      final submitBtn = find.byKey(const Key('submit-intake-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(fakeOrderRepo.capturedWorkflowMode, 'custom');
      expect(fakeOrderRepo.capturedServiceTemplateId, isNull);
      expect(fakeOrderRepo.capturedCustomChecklist?.length, 1);
      expect(
        fakeOrderRepo.capturedCustomChecklist?.first['item_name'],
        'Catalytic Converter',
      );

      // 2. Repository error state + retry
      final failingTplRepo = _FakeIntakeTemplateRepository(
        const [],
        shouldFail: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: CustomerIntakeModal(
              key: const ValueKey('intake-m10-error'),
              serviceOrderRepository: fakeOrderRepo,
              templateRepository: failingTplRepo,
              initialCustomers: customers,
              initialMechanics: const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('intake-templates-error')), findsOneWidget);
      expect(find.byKey(const Key('intake-templates-retry-btn')), findsOneWidget);
    });

    testWidgets('M10: AdminBookingsScreen silently refreshes on realtimeEventVersion change', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookings = buildSampleBookings();
      final repo = _FakeAdminBookingRepository(bookings);
      final notifier = _TestBookingsNotificationsNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            notificationsNotifierProvider.overrideWith(() => notifier),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminBookingsScreen(
              initialBookings: bookings,
              bookingRepository: repo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repo.fetchCalls, 0);

      repo.store.add(
        bookings.first.copyWith(
          id: 'bk-live-99',
          customerName: 'Live Realtime Customer',
        ),
      );
      notifier.bumpRealtime();
      await tester.pumpAndSettle();

      expect(repo.fetchCalls, 1);
      expect(find.text('Live Realtime Customer'), findsOneWidget);
    });
  });
}

class _TestBookingsNotificationsNotifier extends NotificationsNotifier {
  @override
  NotificationsState build() => const NotificationsState();

  void bumpRealtime() {
    state = state.copyWith(
      realtimeEventVersion: state.realtimeEventVersion + 1,
    );
  }
}

class _FakeIntakeTemplateRepository implements IServiceTemplateRepository {
  _FakeIntakeTemplateRepository(this.templates, {this.shouldFail = false});

  final List<ServiceTemplateModel> templates;
  final bool shouldFail;

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async {
    if (shouldFail) {
      return const Result.failure(NetworkException('Catalog offline'));
    }
    return Result.success(templates);
  }

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async {
    return Result.success(templates.where((t) => t.id == id).firstOrNull);
  }

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) async =>
      throw UnimplementedError();

  @override
  Future<Result<ServiceTemplateModel>> upsertTemplate({
    String? id,
    String? code,
    required String name,
    TemplateKind templateKind = TemplateKind.template,
    String category = 'general',
    String? description,
    int estimatedDurationMinutes = 60,
    int baseLaborPriceCents = 0,
    required List<InspectionCheckItem> inspectionItems,
    List<TemplateEstimateLine> defaultEstimateItems = const [],
    List<TemplateOperationBlueprint> defaultOperations = const [],
    List<TemplateQcItem> defaultQcItems = const [],
    bool isActive = true,
    int sortOrder = 100,
  }) async =>
      throw UnimplementedError();
}
