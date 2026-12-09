import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/features/mechanic/presentation/mechanic_home_screen.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';

class _FakeNotificationsNotifier extends NotificationsNotifier {
  @override
  NotificationsState build() => const NotificationsState();

  void emitRealtimeEvent() {
    state = state.copyWith(
      realtimeEventVersion: state.realtimeEventVersion + 1,
      lastEventType: 'INSERT',
    );
  }
}

class _FakeOpsRepo extends ServiceOperationsRepository {
  _FakeOpsRepo(this.tasks);
  final List<ServiceOrderTaskModel> tasks;
  int fetchCalls = 0;

  @override
  Future<List<ServiceOrderTaskModel>> fetchTasksForMechanic(
    String mechanicId,
  ) async {
    fetchCalls++;
    return tasks;
  }
}

void main() {
  final sampleInspections = [
    {
      'id': 'insp-1',
      'service_order_id': 'so-1',
      'mechanic_id': null,
      'status': 'assigned',
      'service_orders': null,
    },
  ];

  final sampleTasks = [
      ServiceOrderTaskModel(
        id: 'task-1',
        serviceOrderId: 'so-1',
        title: 'Front Brake Pad Replacement',
        description: 'Install replacement pad set and torque bolts',
        estimatedDurationMinutes: 45,
        priority: TaskPriority.high,
        status: TaskStatus.inProgress,
        assignedMechanicId: 'mech-lead',
        assignedMechanicName: 'Lead Budi',
        orderNumber: 'SO-202611-0001',
        vehiclePlate: 'B 9912 SPO',
        vehicleModel: 'Civic Type R',
        checklists: const [
          TaskChecklistModel(
            id: 'chk-1',
            taskId: 'task-1',
            itemDescription: 'Torque wheel lug nuts',
            isCompleted: true,
          ),
          TaskChecklistModel(
            id: 'chk-2',
            taskId: 'task-1',
            itemDescription: 'Verify brake fluid level',
            isCompleted: false,
          ),
        ],
        createdAt: DateTime(2026, 11, 20),
        updatedAt: DateTime(2026, 11, 20),
      ),
    ServiceOrderTaskModel(
      id: 'task-2',
      serviceOrderId: 'so-2',
      title: 'Oil & Filter Service',
      estimatedDurationMinutes: 30,
      status: TaskStatus.completed,
      orderNumber: 'SO-202611-0002',
      vehiclePlate: 'B 3021 RFS',
      createdAt: DateTime(2026, 11, 20),
      updatedAt: DateTime(2026, 11, 20),
    ),
  ];

  Widget buildMechanicScreen({
    List<Map<String, dynamic>>? inspections,
    List<ServiceOrderTaskModel>? tasks,
    String? mechanicIdOverride,
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: MechanicHomeScreen(
          initialInspections: inspections,
          initialTasks: tasks,
          mechanicIdOverride: mechanicIdOverride,
        ),
      ),
    );
  }

  group('MechanicHomeScreen', () {
    testWidgets('renders honest empty states when queue is empty', (tester) async {
      await tester.pumpWidget(
        buildMechanicScreen(inspections: const [], tasks: const []),
      );
      await tester.pumpAndSettle();

      expect(find.text('PENDING INSPECTIONS'), findsOneWidget);
      expect(find.text('ASSIGNED TASKS'), findsOneWidget);
      expect(find.text('IN PROGRESS'), findsOneWidget);
      expect(find.text('COMPLETED TASKS'), findsOneWidget);
      expect(find.text('No pending vehicle inspections queued right now.'), findsOneWidget);
      expect(find.text('No repair operations assigned to your bay yet.'), findsOneWidget);
    });

    testWidgets('renders unassigned inspection claim card, quick banner, priority, and checklist progress on 375px mobile', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        buildMechanicScreen(
          inspections: sampleInspections,
          tasks: sampleTasks,
          mechanicIdOverride: 'mech-helper',
        ),
      );
      await tester.pumpAndSettle();

      // Quick inspection banner
      expect(find.byKey(const Key('banner_pending_inspections')), findsOneWidget);
      final quickInspBtn = find.byKey(const Key('btn_quick_go_inspection'));
      expect(quickInspBtn, findsOneWidget);
      expect(tester.getSize(quickInspBtn).height, greaterThanOrEqualTo(44));

      expect(find.text('Pending Vehicle Inspection (Unassigned)'), findsOneWidget);
      expect(find.text('AWAITING CLAIM'), findsOneWidget);
      expect(find.text('CLAIM & INSPECT'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('btn_inspect_insp-1'))).height,
        greaterThanOrEqualTo(44),
      );

      // Tasks with priority, team helper info, checklist progress, and >=44px action buttons
      expect(find.text('Front Brake Pad Replacement'), findsOneWidget);
      expect(find.text('PRIORITY: HIGH'), findsOneWidget);
      expect(find.textContaining('1 / 2 checks done'), findsOneWidget);
      expect(find.textContaining('Team Support (Lead: Lead Budi)'), findsOneWidget);
      expect(find.text('Oil & Filter Service'), findsOneWidget);
      expect(find.text('OPEN WORKSPACE'), findsOneWidget);
      expect(find.text('VIEW WORKSPACE'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const Key('btn_open_task_task-1'))).height,
        greaterThanOrEqualTo(44),
      );
      expect(
        tester.getSize(find.byKey(const Key('btn_open_task_task-2'))).height,
        greaterThanOrEqualTo(44),
      );
      expect(find.text('UNASSIGNED (CLAIM)'), findsOneWidget);
      expect(find.byKey(const Key('section_active_operations')), findsOneWidget);
      expect(find.byKey(const Key('section_completed_operations')), findsOneWidget);
    });

    testWidgets(
      'separates active vs completed inspections and active vs completed operations with UNASSIGNED (CLAIM) vs ASSIGNED TO YOU badges on 375px mobile',
      (tester) async {
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final inspections = [
          {
            'id': 'insp-unassigned',
            'service_order_id': 'so-10',
            'mechanic_id': null,
            'status': 'assigned',
            'service_orders': null,
          },
          {
            'id': 'insp-mine',
            'service_order_id': 'so-11',
            'mechanic_id': 'mech-1',
            'status': 'in_progress',
            'service_orders': {
              'order_number': 'SO-202612-0011',
              'assigned_bay': 'Bay 01',
              'vehicles': {
                'license_plate': 'B 1122 PIT',
                'make': 'Honda',
                'model': 'Jazz',
              },
            },
          },
          {
            'id': 'insp-done',
            'service_order_id': 'so-12',
            'mechanic_id': 'mech-1',
            'status': 'completed',
            'summary': 'All brakes healthy',
            'service_orders': {
              'order_number': 'SO-202612-0012',
              'assigned_bay': 'Bay 02',
              'vehicles': {
                'license_plate': 'B 3344 PIT',
                'make': 'Toyota',
                'model': 'Yaris',
              },
            },
          },
        ];

        await tester.pumpWidget(
          buildMechanicScreen(
            inspections: inspections,
            tasks: sampleTasks,
            mechanicIdOverride: 'mech-1',
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('VEHICLE INSPECTIONS (2)'), findsOneWidget);
        expect(find.text('UNASSIGNED (CLAIM)'), findsOneWidget);
        expect(find.text('ASSIGNED TO YOU'), findsNWidgets(2));
        expect(find.text('CLAIM & INSPECT'), findsOneWidget);
        expect(find.text('CONTINUE INSPECTION'), findsOneWidget);
        expect(find.text('COMPLETED INSPECTIONS (1)'), findsOneWidget);
        expect(find.text('VIEW INSPECTION'), findsOneWidget);

        expect(find.text('ACTIVE REPAIR OPERATIONS (1)'), findsOneWidget);
        expect(find.text('COMPLETED OPERATIONS (1)'), findsOneWidget);

        // Collapsing COMPLETED OPERATIONS hides completed task while keeping active task
        await tester.ensureVisible(find.text('COMPLETED OPERATIONS (1)'));
        await tester.tap(find.text('COMPLETED OPERATIONS (1)'));
        await tester.pumpAndSettle();

        expect(find.text('Front Brake Pad Replacement'), findsOneWidget);
        expect(find.text('Oil & Filter Service'), findsNothing);
      },
    );

    testWidgets(
      'displays active template pills on inspection and task cards on 320px and silently refreshes on realtimeEventVersion',
      (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeNotif = _FakeNotificationsNotifier();
        final fakeOpsRepo = _FakeOpsRepo(sampleTasks);

        final inspections = [
          {
            'id': 'insp-tpl-1',
            'service_order_id': 'so-1',
            'mechanic_id': 'mech-1',
            'status': 'assigned',
            'template_name': 'Oil Change Service',
            'checklist_schema': [
              {'category': 'Oil & Engine', 'item_name': 'Engine Oil'},
              {'category': 'Oil & Engine', 'item_name': 'Oil Filter'},
              {'category': 'Oil & Engine', 'item_name': 'Drain Plug'},
            ],
            'service_orders': {
              'order_number': 'SO-202612-0099',
              'assigned_bay': 'Bay 01',
              'vehicles': {'license_plate': 'B 1122 PIT', 'make': 'Honda', 'model': 'Jazz'},
            },
          },
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              notificationsNotifierProvider.overrideWith(() => fakeNotif),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: MechanicHomeScreen(
                initialInspections: inspections,
                initialTasks: sampleTasks,
                operationsRepository: fakeOpsRepo,
                mechanicIdOverride: 'mech-1',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const Key('badge_inspection_template_insp-tpl-1')),
          findsOneWidget,
        );
        expect(find.text('Oil Change Service (3 checks)'), findsOneWidget);
        expect(
          find.byKey(const Key('badge_task_template_task-1')),
          findsOneWidget,
        );
        expect(find.text('Oil Change Service'), findsOneWidget);

        expect(fakeOpsRepo.fetchCalls, 0);
        fakeNotif.emitRealtimeEvent();
        await tester.pumpAndSettle();
        expect(fakeOpsRepo.fetchCalls, 1);
      },
    );
  });
}
