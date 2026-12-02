import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/reminders/data/reminder_repository.dart';
import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:pitmate/features/reminders/presentation/admin_reminders_screen.dart';
import 'package:pitmate/features/reminders/presentation/customer_reminders_screen.dart';

class FakeAuthNotifier extends AuthNotifier {
  FakeAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class FakeAdminReminderRepository extends ReminderRepository {
  FakeAdminReminderRepository({required this.reminders});

  final List<MaintenanceReminder> reminders;
  bool createCalled = false;
  String? lastCreatedTitle;
  String? lastCreatedType;
  bool generateCalled = false;
  String? lastGeneratedOrderId;

  @override
  Future<List<MaintenanceReminder>> fetchAdminReminders({String? status}) async {
    if (status == null || status == 'all') return reminders;
    return reminders.where((r) => r.status == status).toList();
  }

  @override
  Future<int> processDueReminders() async => 2;

  @override
  Future<List<ReminderCustomerOption>> fetchCustomersWithVehicles() async {
    return const [
      ReminderCustomerOption(
        id: 'cust-1',
        fullName: 'Axel Zeed',
        phoneNumber: '+6281111111',
        vehicles: [
          ReminderVehicleOption(
            id: 'veh-1',
            make: 'Toyota',
            model: 'GR Yaris',
            licensePlate: 'B 1234 TOY',
            mileageKm: 12000,
          ),
        ],
      ),
    ];
  }

  @override
  Future<MaintenanceReminder> createMaintenanceReminder({
    required String customerId,
    required String vehicleId,
    required String reminderType,
    required String title,
    DateTime? dueDate,
    int? dueMileage,
    String? notes,
    String? serviceOrderId,
  }) async {
    createCalled = true;
    lastCreatedTitle = title;
    lastCreatedType = reminderType;
    final created = MaintenanceReminder(
      id: 'rem-created-1',
      customerId: customerId,
      vehicleId: vehicleId,
      reminderType: reminderType,
      title: title,
      description: notes,
      dueDate: dueDate,
      dueOdometerKm: dueMileage,
      vehicleMake: 'Toyota',
      vehicleModel: 'GR Yaris',
      licensePlate: 'B 1234 TOY',
      customerName: 'Axel Zeed',
      status: 'pending',
    );
    reminders.insert(0, created);
    return created;
  }

  @override
  Future<List<ReminderOrderOption>> fetchCompletedOrdersForReminders() async {
    return const [
      ReminderOrderOption(
        id: 'so-done-1',
        orderNumber: 'SO-20261201-0001',
        status: 'closed',
        customerName: 'Axel Zeed',
        vehicleLabel: 'Toyota GR Yaris',
        licensePlate: 'B 1234 TOY',
      ),
    ];
  }

  @override
  Future<int> generateServiceOrderReminders(String serviceOrderId) async {
    generateCalled = true;
    lastGeneratedOrderId = serviceOrderId;
    return 2;
  }
}

void main() {
  const adminProfile = UserProfile(
    id: 'admin-1',
    role: UserRole.admin,
    fullName: 'Toto Wolf',
  );

  final sampleReminders = [
    MaintenanceReminder(
      id: 'rem-1',
      customerId: 'cust-1',
      vehicleId: 'veh-1',
      reminderType: 'scheduled_date',
      title: '6-Month Routine Health Check',
      dueDate: DateTime.now().add(const Duration(days: 30)),
      vehicleMake: 'Toyota',
      vehicleModel: 'GR Yaris',
      licensePlate: 'B 1234 TOY',
      customerName: 'Axel Zeed',
      status: 'pending',
    ),
    MaintenanceReminder(
      id: 'rem-2',
      customerId: 'cust-2',
      vehicleId: 'veh-2',
      reminderType: 'mileage_odometer',
      title: 'Periodic 15,000 KM Service',
      dueOdometerKm: 15000,
      vehicleMake: 'Honda',
      vehicleModel: 'Civic Type R',
      licensePlate: 'B 5678 CIV',
      customerName: 'Aston Martin',
      status: 'notified',
    ),
  ];

  testWidgets('AdminRemindersScreen renders queue, filter chips, and triggers process due action',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = FakeAdminReminderRepository(reminders: sampleReminders);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(adminProfile)),
          ),
          reminderRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminRemindersScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Service Reminders Queue'), findsOneWidget);
    expect(find.text('2 QUEUED REMINDERS'), findsOneWidget);
    expect(find.text('Process Due'), findsOneWidget);
    expect(find.text('6-Month Routine Health Check'), findsOneWidget);
    expect(find.text('Periodic 15,000 KM Service'), findsOneWidget);

    // Tap Pending chip filter
    await tester.tap(find.byKey(const Key('chip_pending')));
    await tester.pumpAndSettle();

    expect(find.text('6-Month Routine Health Check'), findsOneWidget);
    expect(find.text('Periodic 15,000 KM Service'), findsNothing);

    // Tap Process Due button
    await tester.tap(find.byKey(const Key('process_due_reminders_button')));
    await tester.pumpAndSettle();

    expect(find.text('Processed due reminders: 2 customer notifications emitted'), findsOneWidget);
  });

  testWidgets('AdminRemindersScreen creates manual reminder via NEW REMINDER dialog and triggers GENERATE FROM ORDER',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fakeRepo = FakeAdminReminderRepository(reminders: List.from(sampleReminders));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authNotifierProvider.overrideWith(
            () => FakeAuthNotifier(const AuthAuthenticated(adminProfile)),
          ),
          reminderRepositoryProvider.overrideWithValue(fakeRepo),
        ],
        child: const MaterialApp(
          home: AdminRemindersScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    // Open NEW REMINDER dialog
    await tester.tap(find.byKey(const Key('btn_admin_new_reminder')));
    await tester.pumpAndSettle();

    expect(find.text('NEW MAINTENANCE REMINDER'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('input_reminder_title')),
      'Seasonal AC & Filter Check',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('btn_submit_new_reminder')));
    await tester.pumpAndSettle();

    expect(fakeRepo.createCalled, isTrue);
    expect(fakeRepo.lastCreatedTitle, 'Seasonal AC & Filter Check');
    expect(fakeRepo.lastCreatedType, 'scheduled_date');
    expect(find.text('Seasonal AC & Filter Check'), findsOneWidget);

    // Open GENERATE FROM ORDER dialog
    await tester.tap(find.byKey(const Key('btn_admin_generate_from_order')));
    await tester.pumpAndSettle();

    expect(find.text('GENERATE REMINDERS FROM ORDER'), findsOneWidget);
    await tester.tap(find.byKey(const Key('btn_confirm_generate_from_order')));
    await tester.pumpAndSettle();

    expect(fakeRepo.generateCalled, isTrue);
    expect(fakeRepo.lastGeneratedOrderId, 'so-done-1');
  });
}
