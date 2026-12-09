import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/features/bookings/presentation/screens/book_service_screen.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class _FakeBookServiceRepository extends BookingRepository {
  Map<String, dynamic>? lastCreatedPayload;
  int createCalls = 0;

  @override
  Future<BookingModel> createBooking(Map<String, dynamic> data) async {
    createCalls++;
    lastCreatedPayload = Map<String, dynamic>.from(data);
    return BookingModel(
      id: 'bk-new-1',
      customerId: data['customer_id'] as String? ?? 'cust-1',
      vehicleId: data['vehicle_id'] as String? ?? 'veh-1',
      bookingDate: DateTime.parse(data['booking_date'] as String),
      timeSlot: data['time_slot'] as String,
      serviceType: data['service_type'] as String,
      serviceTemplateId: data['service_template_id'] as String?,
      customerNotes: data['customer_notes'] as String?,
      status: BookingStatus.pending,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
  }
}

class _FakeServiceTemplateRepository implements IServiceTemplateRepository {
  _FakeServiceTemplateRepository([List<ServiceTemplateModel>? templates])
      : _templates = templates ?? _defaultTemplates;

  final List<ServiceTemplateModel> _templates;

  static final List<ServiceTemplateModel> _defaultTemplates = [
    ServiceTemplateModel(
      id: 'tpl-oil',
      code: 'TPL-OIL',
      name: 'Oil Change Service',
      templateKind: TemplateKind.template,
      category: 'oil',
      description: 'Synthetic oil & OEM oil filter service with leak check.',
      estimatedDurationMinutes: 30,
      baseLaborPriceCents: 15000000,
      inspectionItems: const [
        InspectionCheckItem(category: 'Oil & Engine', itemName: 'Engine Oil'),
        InspectionCheckItem(category: 'Oil & Engine', itemName: 'Oil Filter'),
        InspectionCheckItem(
          category: 'Oil & Engine',
          itemName: 'Drain Plug & Leak Check',
        ),
      ],
      defaultEstimateItems: const [
        TemplateEstimateLine(
          itemType: 'labor',
          description: 'Engine Oil & Filter Labor',
          unitPriceCents: 15000000,
        ),
        TemplateEstimateLine(
          itemType: 'part',
          description: 'Synthetic Oil 5W-30',
          unitPriceCents: 42000000,
        ),
        TemplateEstimateLine(
          itemType: 'part',
          description: 'OEM Oil Filter',
          unitPriceCents: 8500000,
        ),
      ],
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
    ServiceTemplateModel(
      id: 'tpl-brake',
      code: 'TPL-BRAKE',
      name: 'Brake Service',
      templateKind: TemplateKind.template,
      category: 'brakes',
      description: 'Front and rear pad, rotor, and brake fluid check.',
      estimatedDurationMinutes: 45,
      baseLaborPriceCents: 20000000,
      inspectionItems: const [
        InspectionCheckItem(category: 'Brakes', itemName: 'Front Brake Pads'),
        InspectionCheckItem(category: 'Brakes', itemName: 'Rear Brake Pads'),
        InspectionCheckItem(category: 'Brakes', itemName: 'Rotors & Calipers'),
        InspectionCheckItem(category: 'Brakes', itemName: 'Brake Fluid'),
      ],
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
    ServiceTemplateModel(
      id: 'pkg-tune',
      code: 'PKG-TUNEUP',
      name: 'Full Tune-Up Package',
      templateKind: TemplateKind.package,
      category: 'tune_up',
      description: 'Complete ignition, throttle body, fluids, and battery tune-up.',
      estimatedDurationMinutes: 90,
      baseLaborPriceCents: 45000000,
      inspectionItems: const [
        InspectionCheckItem(category: 'Powertrain', itemName: 'Engine Oil'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Spark Plugs'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Air Filter'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Throttle Body'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Fuel System'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Coolant'),
        InspectionCheckItem(category: 'Powertrain', itemName: 'Battery Health'),
      ],
      defaultEstimateItems: const [
        TemplateEstimateLine(
          itemType: 'package',
          description: 'Full Engine Tune-Up Package',
          unitPriceCents: 45000000,
        ),
        TemplateEstimateLine(
          itemType: 'part',
          description: 'Iridium Spark Plug Set',
          unitPriceCents: 50000000,
        ),
      ],
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 1),
    ),
  ];

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async {
    return Result.success(
      activeOnly ? _templates.where((t) => t.isActive).toList() : _templates,
    );
  }

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async {
    return Result.success(_templates.where((t) => t.id == id).firstOrNull);
  }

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
  }) {
    throw UnimplementedError();
  }

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) {
    throw UnimplementedError();
  }
}

void main() {
  const testVehicles = [
    VehicleOption(
      id: 'veh-1',
      licensePlate: 'B 9912 SPO',
      make: 'Honda',
      model: 'Civic Type R',
      year: 2023,
    ),
  ];

  Widget buildScreen({
    List<VehicleOption>? vehicles,
    _FakeBookServiceRepository? bookingRepository,
    IServiceTemplateRepository? templateRepository,
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: BookServiceScreen(
          initialVehicles: vehicles ?? testVehicles,
          initialCustomerId: 'cust-1',
          bookingRepository: bookingRepository ?? _FakeBookServiceRepository(),
          templateRepository:
              templateRepository ?? _FakeServiceTemplateRepository(),
        ),
      ),
    );
  }

  group('BookServiceScreen', () {
    testWidgets('renders live templates and packages with duration, check count, and IDR estimate', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      expect(find.text('SCHEDULE SERVICE VISIT'), findsOneWidget);
      expect(find.text('1. SELECT VEHICLE'), findsOneWidget);
      expect(find.text('2. DATE & ARRIVAL WINDOW'), findsOneWidget);
      expect(find.text('3. SERVICE TYPE'), findsOneWidget);
      expect(find.text('4. COMPLAINTS & SPECIFIC REQUESTS'), findsOneWidget);

      expect(find.byKey(const Key('book-service-vehicle-dropdown')), findsOneWidget);
      expect(find.byKey(const Key('book-service-date-picker')), findsOneWidget);
      expect(find.byKey(const Key('tab_booking_quick_templates')), findsOneWidget);
      expect(find.byKey(const Key('tab_booking_service_packages')), findsOneWidget);
      expect(find.byKey(const Key('tab_booking_custom_problem')), findsOneWidget);
      expect(find.byKey(const Key('book-service-complaints-input')), findsOneWidget);
      expect(find.byKey(const Key('submit-booking-button')), findsOneWidget);

      // Live quick templates rendered, legacy hardcoded options absent
      expect(find.text('Oil Change Service'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.text('3 checks'), findsOneWidget);
      expect(find.text('Rp 655.000'), findsOneWidget);
      expect(find.text('Brake Service'), findsOneWidget);
      expect(find.text('Periodic Service'), findsNothing);
      expect(find.text('Engine Diagnostics'), findsNothing);

      // Switch to Service Packages tab
      await tester.tap(find.byKey(const Key('tab_booking_service_packages')));
      await tester.pumpAndSettle();

      expect(find.text('Full Tune-Up Package'), findsOneWidget);
      expect(find.text('90 min'), findsOneWidget);
      expect(find.text('7 checks'), findsOneWidget);
      expect(find.text('Rp 950.000'), findsOneWidget);
    });

    testWidgets('shows honest empty state when customer has zero vehicles', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen(vehicles: const []));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No vehicles registered in your garage yet. Register a vehicle first to book a workshop visit.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('go-to-garage-button')), findsOneWidget);
      expect(find.text('REGISTER A VEHICLE'), findsOneWidget);
    });

    testWidgets('allows selecting time slot choice chip', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final slotChip = find.byKey(const Key('slot-chip-10:00 - 12:00'));
      await tester.ensureVisible(slotChip);
      await tester.pumpAndSettle();
      await tester.tap(slotChip);
      await tester.pumpAndSettle();

      final choiceChip = tester.widget<ChoiceChip>(slotChip);
      expect(choiceChip.selected, isTrue);
    });

    testWidgets('validates required complaints field before submitting', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(buildScreen());
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('submit-booking-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(find.text('Please describe the symptoms or reason for service'), findsOneWidget);
    });

    testWidgets('submits selected template service_template_id on 320px mobile with zero overflow', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(320, 760);
      addTearDown(tester.view.resetPhysicalSize);

      final bookingRepo = _FakeBookServiceRepository();
      await tester.pumpWidget(buildScreen(bookingRepository: bookingRepo));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      // Select Brake Service template card
      final brakeCard = find.byKey(const Key('service-template-card-tpl-brake'));
      await tester.ensureVisible(brakeCard);
      await tester.tap(brakeCard);
      await tester.pumpAndSettle();

      final complaintsField = find.byKey(const Key('book-service-complaints-input'));
      await tester.ensureVisible(complaintsField);
      await tester.enterText(complaintsField, 'Brake vibration during highway deceleration');
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('submit-booking-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(bookingRepo.createCalls, 1);
      expect(bookingRepo.lastCreatedPayload?['service_template_id'], 'tpl-brake');
      expect(bookingRepo.lastCreatedPayload?['service_type'], 'Brake Service');
      expect(find.text('Booking Confirmed'), findsOneWidget);
      expect(find.byKey(const Key('booking-success-ok-button')), findsOneWidget);
    });

    testWidgets('supports Custom Problem booking without service_template_id', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final bookingRepo = _FakeBookServiceRepository();
      await tester.pumpWidget(buildScreen(bookingRepository: bookingRepo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tab_booking_custom_problem')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('input_custom_service_title')),
        'Suspension Rattle',
      );
      await tester.enterText(
        find.byKey(const Key('book-service-complaints-input')),
        'Knocking sound over speed bumps on front left corner',
      );
      await tester.pumpAndSettle();

      final submitBtn = find.byKey(const Key('submit-booking-button'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(bookingRepo.createCalls, 1);
      expect(bookingRepo.lastCreatedPayload?['service_template_id'], isNull);
      expect(bookingRepo.lastCreatedPayload?['service_type'], 'Suspension Rattle');
      expect(find.text('Booking Confirmed'), findsOneWidget);
    });
  });
}
