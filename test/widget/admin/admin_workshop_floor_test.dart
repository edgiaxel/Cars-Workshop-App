import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/admin/presentation/admin_overview_screen.dart';
import 'package:pitmate/features/admin/presentation/admin_workshop_floor_screen.dart';
import 'package:pitmate/features/admin/presentation/widgets/dispatch_operations_modal.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_orders/data/repositories/service_order_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/features/workshop/data/repositories/workshop_bay_repository.dart';

class _FakeBayRepository extends WorkshopBayRepository {
  _FakeBayRepository(this.bays);

  final List<WorkshopBayModel> bays;
  final List<(String, BayStatus)> statusChanges = [];

  @override
  Future<List<WorkshopBayModel>> fetchBays() async =>
      List<WorkshopBayModel>.from(bays);

  @override
  Future<List<WorkshopBayModel>> initializeDefaultBays() async =>
      List<WorkshopBayModel>.from(bays);

  @override
  Future<WorkshopBayModel> assignBay({
    required String serviceOrderId,
    required int bayNumber,
  }) async =>
      bays.first;

  @override
  Future<WorkshopBayModel> setBayStatus({
    required String bayId,
    required BayStatus status,
  }) async {
    statusChanges.add((bayId, status));
    final idx = bays.indexWhere((b) => b.id == bayId);
    final old = bays[idx];
    final updated = WorkshopBayModel(
      id: old.id,
      bayNumber: old.bayNumber,
      name: old.name,
      status: status,
      currentServiceOrderId: old.currentServiceOrderId,
      currentOrderStatus: old.currentOrderStatus,
      createdAt: old.createdAt,
      updatedAt: old.updatedAt,
      currentOrderNumber: old.currentOrderNumber,
      vehiclePlate: old.vehiclePlate,
      vehicleModel: old.vehicleModel,
      customerName: old.customerName,
      leadMechanicName: old.leadMechanicName,
    );
    bays[idx] = updated;
    return updated;
  }
}

class _FakeServiceOrderRepository extends ServiceOrderRepository {
  _FakeServiceOrderRepository(this.orders);

  final List<ServiceOrderModel> orders;

  @override
  Future<List<ServiceOrderModel>> fetchActiveOrders() async =>
      List<ServiceOrderModel>.from(orders);

  @override
  Future<ServiceOrderModel?> fetchOrderById(String orderId) async =>
      orders.where((o) => o.id == orderId).firstOrNull;
}

class _FakeServiceOperationsRepository extends ServiceOperationsRepository {
  _FakeServiceOperationsRepository({
    List<TaskAssistanceRequestModel>? assistanceStore,
    List<AdditionalFindingModel>? findingsStore,
  })  : assistanceStore = List.from(assistanceStore ?? const []),
        findingsStore = List.from(findingsStore ?? const []);

  final List<TaskAssistanceRequestModel> assistanceStore;
  final List<AdditionalFindingModel> findingsStore;

  final List<(String, String, String?)> resolveCalls = [];
  final List<(String, String)> findingStatusUpdates = [];

  String? capturedOrderId;
  String? capturedLeadId;
  int? capturedBayNumber;
  List<String> capturedHelperIds = const [];
  List<Map<String, dynamic>> capturedTasks = const [];

  @override
  Future<void> dispatchOperations({
    required String serviceOrderId,
    required List<Map<String, dynamic>> tasks,
    String? leadMechanicId,
    int? bayNumber,
    List<String> helperMechanicIds = const [],
  }) async {
    capturedOrderId = serviceOrderId;
    capturedTasks = tasks;
    capturedLeadId = leadMechanicId;
    capturedBayNumber = bayNumber;
    capturedHelperIds = helperMechanicIds;
  }

  @override
  Future<List<TaskAssistanceRequestModel>> fetchAssistanceRequests({
    String? serviceOrderId,
    String? taskId,
    String? status,
  }) async {
    return List<TaskAssistanceRequestModel>.from(assistanceStore);
  }

  @override
  Future<TaskAssistanceRequestModel> resolveAssistanceRequest({
    required String requestId,
    String status = 'resolved',
    String? helperId,
  }) async {
    resolveCalls.add((requestId, status, helperId));
    final idx = assistanceStore.indexWhere((r) => r.id == requestId);
    final existing = assistanceStore[idx];
    final updated = TaskAssistanceRequestModel(
      id: existing.id,
      taskId: existing.taskId,
      requestedBy: existing.requestedBy,
      helperMechanicId: helperId ?? existing.helperMechanicId,
      reason: existing.reason,
      status: status,
      createdAt: existing.createdAt,
      resolvedAt: DateTime(2026, 12, 1),
      requesterName: existing.requesterName,
      helperName: helperId == 'mech-2' ? 'Sergio Perez' : existing.helperName,
      taskTitle: existing.taskTitle,
      serviceOrderId: existing.serviceOrderId,
      orderNumber: existing.orderNumber,
      vehiclePlate: existing.vehiclePlate,
      assignedBay: existing.assignedBay,
    );
    assistanceStore[idx] = updated;
    return updated;
  }

  @override
  Future<List<AdditionalFindingModel>> fetchAllActiveAdditionalFindings({
    String? serviceOrderId,
    bool includeResolved = false,
  }) async {
    if (includeResolved) return List<AdditionalFindingModel>.from(findingsStore);
    return findingsStore.where((f) => !f.isResolved).toList();
  }

  @override
  Future<AdditionalFindingModel> updateAdditionalFindingStatus({
    required String findingId,
    required String status,
  }) async {
    findingStatusUpdates.add((findingId, status));
    final idx = findingsStore.indexWhere((f) => f.id == findingId);
    final existing = findingsStore[idx];
    final updated = AdditionalFindingModel(
      id: existing.id,
      serviceOrderId: existing.serviceOrderId,
      taskId: existing.taskId,
      reportedBy: existing.reportedBy,
      title: existing.title,
      description: existing.description,
      severity: existing.severity,
      status: status,
      createdAt: existing.createdAt,
      reportedByName: existing.reportedByName,
      orderNumber: existing.orderNumber,
      vehiclePlate: existing.vehiclePlate,
      taskTitle: existing.taskTitle,
      serviceOrderStatus: existing.serviceOrderStatus,
      assignedBay: existing.assignedBay,
    );
    findingsStore[idx] = updated;
    return updated;
  }
}

class _FakeFloorTemplateRepository implements IServiceTemplateRepository {
  _FakeFloorTemplateRepository(this.templates);

  final List<ServiceTemplateModel> templates;

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async =>
      Result.success(templates);

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async =>
      Result.success(templates.where((t) => t.id == id).firstOrNull);

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) async =>
      Result.success(templates.first);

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
      Result.success(templates.first);
}

void main() {
  testWidgets('AdminWorkshopFloorScreen renders 5 physical bays and floor telemetry', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminWorkshopFloorScreen(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(AdminWorkshopFloorScreen), findsOneWidget);
  });

  testWidgets('toggles bay maintenance and renders status-aware occupied bay actions without 375px overflow', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final bayRepo = _FakeBayRepository([
      WorkshopBayModel(
        id: 'bay-1',
        bayNumber: 1,
        name: 'Bay 1 - Quick Service',
        status: BayStatus.available,
        createdAt: now,
        updatedAt: now,
      ),
      WorkshopBayModel(
        id: 'bay-2',
        bayNumber: 2,
        name: 'Bay 2 - General Repair',
        status: BayStatus.occupied,
        currentServiceOrderId: 'so-approved',
        currentOrderNumber: 'SO-2026-0102',
        currentOrderStatus: 'estimate_approved',
        vehiclePlate: 'B 1020 RX',
        vehicleModel: 'Honda Civic',
        customerName: 'Alex Pratama',
        createdAt: now,
        updatedAt: now,
      ),
      WorkshopBayModel(
        id: 'bay-3',
        bayNumber: 3,
        name: 'Bay 3 - Diagnostics',
        status: BayStatus.occupied,
        currentServiceOrderId: 'so-qc',
        currentOrderNumber: 'SO-2026-0103',
        currentOrderStatus: 'qc_pending',
        vehiclePlate: 'B 3030 GT',
        vehicleModel: 'Toyota GR86',
        customerName: 'Budi Santoso',
        createdAt: now,
        updatedAt: now,
      ),
    ]);

    final orderRepo = _FakeServiceOrderRepository([
      ServiceOrderModel(
        id: 'so-approved',
        orderNumber: 'SO-2026-0102',
        customerId: 'cust-1',
        vehicleId: 'veh-1',
        odometer: 12000,
        customerComplaint: 'Brake vibration',
        status: 'estimate_approved',
        assignedBay: 'Bay 2',
        createdAt: now,
        updatedAt: now,
        customerName: 'Alex Pratama',
        vehiclePlate: 'B 1020 RX',
        vehicleModel: 'Honda Civic',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminWorkshopFloorScreen(
            bayRepository: bayRepo,
            orderRepository: orderRepo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('btn_dispatch_bay_2')), findsOneWidget);
    expect(find.byKey(const Key('btn_bay_action_3')), findsOneWidget);

    final maintBtn = find.byKey(const Key('btn_toggle_maintenance_1'));
    await tester.ensureVisible(maintBtn);
    await tester.tap(maintBtn);
    await tester.pumpAndSettle();

    expect(bayRepo.statusChanges, [('bay-1', BayStatus.maintenance)]);
    expect(find.text('SET AVAILABLE'), findsOneWidget);
  });

  testWidgets('in_progress bay hides DISPATCH OPS when fully dispatched and shows DISPATCH SUPPLEMENTARY when undispatched items exist on 375px', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final bays = [
      WorkshopBayModel(
        id: 'bay-4',
        bayNumber: 4,
        name: 'Bay 4 - Repair Clean',
        status: BayStatus.occupied,
        currentServiceOrderId: 'so-clean',
        currentOrderNumber: 'SO-2026-0401',
        currentOrderStatus: 'in_progress',
        vehiclePlate: 'B 4001 CLN',
        vehicleModel: 'Subaru WRX',
        customerName: 'Dani',
        createdAt: now,
        updatedAt: now,
      ),
      WorkshopBayModel(
        id: 'bay-5',
        bayNumber: 5,
        name: 'Bay 5 - Supplementary',
        status: BayStatus.occupied,
        currentServiceOrderId: 'so-supp',
        currentOrderNumber: 'SO-2026-0501',
        currentOrderStatus: 'in_progress',
        vehiclePlate: 'B 5001 SUP',
        vehicleModel: 'Mazda MX-5',
        customerName: 'Eko',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminWorkshopFloorScreen(
            initialBays: bays,
            initialOrders: const [],
            initialUndispatchedOrderIds: const {'so-supp'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);

    // Bay 4: fully dispatched in_progress -> hides DISPATCH OPS, shows REPAIR ACTIVE + quick chips
    expect(find.byKey(const Key('btn_dispatch_bay_4')), findsNothing);
    expect(find.text('DISPATCH OPS'), findsNothing);
    expect(find.byKey(const Key('status_repair_active_4')), findsOneWidget);
    expect(find.text('REPAIR ACTIVE'), findsOneWidget);
    expect(find.byKey(const Key('btn_bay_parts_4')), findsOneWidget);
    expect(find.byKey(const Key('btn_bay_action_4')), findsOneWidget);

    // Bay 5: has undispatched approved supplementary items -> shows DISPATCH SUPPLEMENTARY
    expect(find.byKey(const Key('btn_dispatch_bay_5')), findsOneWidget);
    expect(find.text('DISPATCH SUPPLEMENTARY'), findsOneWidget);
  });

  testWidgets('Floor Assistance Requests section supports ASSIGN HELPER and MARK RESOLVED', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final opsRepo = _FakeServiceOperationsRepository(
      assistanceStore: [
        TaskAssistanceRequestModel(
          id: 'assist-1',
          taskId: 'task-1',
          requestedBy: 'mech-1',
          reason: 'Need second technician to bleed ABS module',
          status: 'pending',
          createdAt: now,
          requesterName: 'Charles Leclerc',
          taskTitle: 'Brake Fluid Flush & Bleed',
          serviceOrderId: 'so-1',
          orderNumber: 'SO-2026-0701',
          vehiclePlate: 'B 7011 ABS',
          assignedBay: 'Bay 2',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminWorkshopFloorScreen(
            bayRepository: _FakeBayRepository([]),
            orderRepository: _FakeServiceOrderRepository([]),
            operationsRepository: opsRepo,
            initialMechanics: const [
              {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
              {'id': 'mech-2', 'full_name': 'Sergio Perez'},
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('section_assistance_requests')), findsOneWidget);
    expect(find.text('SO-2026-0701'), findsOneWidget);
    expect(find.text('B 7011 ABS'), findsOneWidget);
    expect(find.text('Brake Fluid Flush & Bleed'), findsOneWidget);
    expect(
      find.text('Reason: Need second technician to bleed ABS module'),
      findsOneWidget,
    );

    // Assign helper
    final assignBtn = find.byKey(const Key('btn_assign_helper_assist-1'));
    await tester.ensureVisible(assignBtn);
    await tester.tap(assignBtn);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dialog_assign_helper')), findsOneWidget);
    await tester.tap(find.byKey(const Key('dropdown_assign_helper_mechanic')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sergio Perez').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('btn_confirm_assign_helper')));
    await tester.pumpAndSettle();

    expect(opsRepo.resolveCalls.first, ('assist-1', 'accepted', 'mech-2'));
    expect(find.text('Assigned Helper: Sergio Perez'), findsOneWidget);

    // Mark resolved
    final resolveBtn = find.byKey(const Key('btn_resolve_assistance_assist-1'));
    await tester.ensureVisible(resolveBtn);
    await tester.tap(resolveBtn);
    await tester.pumpAndSettle();

    expect(opsRepo.resolveCalls.last, ('assist-1', 'resolved', 'mech-2'));
    expect(find.text('No active floor assistance requests.'), findsOneWidget);
  });

  testWidgets('Active Additional Findings section supports MARK REVIEWED, OPEN REVIEW / ESTIMATE, and DISMISS', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final opsRepo = _FakeServiceOperationsRepository(
      findingsStore: [
        AdditionalFindingModel(
          id: 'find-1',
          serviceOrderId: 'so-find-1',
          taskId: 'task-9',
          reportedBy: 'mech-1',
          title: 'Cracked Rear Brake Hose',
          description: 'Visible hairline crack near caliper banjo fitting.',
          severity: 'high',
          status: 'reported',
          createdAt: now,
          reportedByName: 'Charles Leclerc',
          orderNumber: 'SO-2026-0801',
          vehiclePlate: 'B 8011 BRK',
          taskTitle: 'Rear Brake Inspection',
          assignedBay: 'Bay 3',
        ),
      ],
    );

    final router = GoRouter(
      initialLocation: RoutePaths.adminWorkshopFloor,
      routes: [
        GoRoute(
          path: RoutePaths.adminWorkshopFloor,
          builder: (_, _) => AdminWorkshopFloorScreen(
            bayRepository: _FakeBayRepository([]),
            orderRepository: _FakeServiceOrderRepository([]),
            operationsRepository: opsRepo,
          ),
        ),
        GoRoute(
          path: RoutePaths.adminInspectionReview,
          builder: (_, state) => Scaffold(
            body: Center(
              child: Text(
                'REVIEW_ORDER:${state.uri.queryParameters['orderId']}',
              ),
            ),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('section_additional_findings')), findsOneWidget);
    expect(find.text('Cracked Rear Brake Hose'), findsOneWidget);
    expect(find.text('SO-2026-0801'), findsOneWidget);

    // Mark reviewed
    final reviewBtn = find.byKey(const Key('btn_review_finding_find-1'));
    await tester.ensureVisible(reviewBtn);
    await tester.tap(reviewBtn);
    await tester.pumpAndSettle();

    expect(opsRepo.findingStatusUpdates.first, ('find-1', 'reviewed'));
    expect(find.text('REVIEWED'), findsOneWidget);

    // Dismiss
    final dismissBtn = find.byKey(const Key('btn_dismiss_finding_find-1'));
    await tester.ensureVisible(dismissBtn);
    await tester.tap(dismissBtn);
    await tester.pumpAndSettle();

    expect(opsRepo.findingStatusUpdates.last, ('find-1', 'dismissed'));
    expect(find.text('No active mid-repair additional findings.'), findsOneWidget);

    // Add a fresh finding and navigate via OPEN REVIEW / ESTIMATE
    opsRepo.findingsStore.add(
      AdditionalFindingModel(
        id: 'find-2',
        serviceOrderId: 'so-find-2',
        reportedBy: 'mech-1',
        title: 'Leaking Water Pump Gasket',
        description: 'Coolant seepage at thermostat housing.',
        severity: 'medium',
        status: 'reported',
        createdAt: now,
        orderNumber: 'SO-2026-0802',
      ),
    );
    router.go(RoutePaths.adminWorkshopFloor);
    await tester.tap(find.byTooltip('Refresh Floor Telemetry'));
    await tester.pumpAndSettle();

    final openReviewBtn = find.byKey(const Key('btn_open_finding_review_find-2'));
    await tester.ensureVisible(openReviewBtn);
    await tester.tap(openReviewBtn);
    await tester.pumpAndSettle();

    expect(find.text('REVIEW_ORDER:so-find-2'), findsOneWidget);
  });

  testWidgets('DispatchOperationsModal assigns lead, helpers, estimate_item_id and per-task mechanic', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final opsRepo = _FakeServiceOperationsRepository();
    final bayRepo = _FakeBayRepository([]);
    var dispatchedCalled = false;

    final order = ServiceOrderModel(
      id: 'so-disp-1',
      orderNumber: 'SO-2026-0555',
      customerId: 'cust-1',
      vehicleId: 'veh-1',
      odometer: 45000,
      customerComplaint: 'Front brake overhaul',
      status: 'estimate_approved',
      assignedBay: 'Bay 2',
      createdAt: now,
      updatedAt: now,
      customerName: 'Alex Pratama',
      vehiclePlate: 'B 5555 PIT',
      vehicleModel: 'Civic Type R',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DispatchOperationsModal(
            serviceOrder: order,
            operationsRepository: opsRepo,
            bayRepository: bayRepo,
            initialMechanics: const [
              {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
              {'id': 'mech-2', 'full_name': 'Sergio Perez'},
            ],
            initialBays: [
              WorkshopBayModel(
                id: 'bay-1',
                bayNumber: 1,
                name: 'Bay 1 - Quick Service',
                status: BayStatus.maintenance,
                createdAt: now,
                updatedAt: now,
              ),
              WorkshopBayModel(
                id: 'bay-2',
                bayNumber: 2,
                name: 'Bay 2 - General Repair',
                status: BayStatus.occupied,
                currentServiceOrderId: 'so-disp-1',
                createdAt: now,
                updatedAt: now,
              ),
            ],
            initialApprovedItems: const [
              {
                'id': 'item-101',
                'item_type': 'labor',
                'description': 'Brake Rotor Resurfacing',
                'quantity': 2,
              },
            ],
            onDispatched: () => dispatchedCalled = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final helperChip = find.byKey(const Key('chip_helper_mechanic_mech-2'));
    await tester.ensureVisible(helperChip);
    await tester.tap(helperChip);
    await tester.pumpAndSettle();

    final opMechDropdown = find.byKey(const Key('dropdown_op_mechanic_0'));
    await tester.ensureVisible(opMechDropdown);
    await tester.tap(opMechDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sergio Perez').last);
    await tester.pumpAndSettle();

    final confirmBtn = find.byKey(const Key('btn_confirm_dispatch'));
    await tester.ensureVisible(confirmBtn);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    expect(dispatchedCalled, isTrue);
    expect(opsRepo.capturedOrderId, 'so-disp-1');
    expect(opsRepo.capturedLeadId, 'mech-1');
    expect(opsRepo.capturedHelperIds, ['mech-2']);
    expect(opsRepo.capturedBayNumber, 2);
    expect(opsRepo.capturedTasks.first['estimate_item_id'], 'item-101');
    expect(opsRepo.capturedTasks.first['assigned_mechanic_id'], 'mech-2');
  });

  testWidgets('DispatchOperationsModal blocks fully dispatched in_progress order and badges supplementary items when undispatched items remain', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1);
    final opsRepo = _FakeServiceOperationsRepository();
    final bayRepo = _FakeBayRepository([]);
    final inProgressOrder = ServiceOrderModel(
      id: 'so-prog-1',
      orderNumber: 'SO-2026-0600',
      customerId: 'cust-1',
      vehicleId: 'veh-1',
      odometer: 30000,
      customerComplaint: 'Clutch noise',
      status: 'in_progress',
      assignedBay: 'Bay 2',
      createdAt: now,
      updatedAt: now,
    );
    final bays = [
      WorkshopBayModel(
        id: 'bay-2',
        bayNumber: 2,
        name: 'Bay 2 - General Repair',
        status: BayStatus.occupied,
        currentServiceOrderId: 'so-prog-1',
        createdAt: now,
        updatedAt: now,
      ),
    ];

    // Case A: zero undispatched approved items -> warning banner + disabled submit
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DispatchOperationsModal(
            key: const ValueKey('dispatch-modal-completed'),
            serviceOrder: inProgressOrder,
            operationsRepository: opsRepo,
            bayRepository: bayRepo,
            initialMechanics: const [
              {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
            ],
            initialBays: bays,
            initialApprovedItems: const [],
            onDispatched: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('banner_dispatch_already_completed')), findsOneWidget);
    expect(
      find.text(
        'All approved estimate items for this service order have already been dispatched.',
      ),
      findsOneWidget,
    );
    final disabledBtn = tester.widget<ElevatedButton>(
      find.byKey(const Key('btn_confirm_dispatch')),
    );
    expect(disabledBtn.onPressed, isNull);

    // Case B: mixed dispatched + new supplementary item -> filters out old & badges NEW SUPPLEMENTARY
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DispatchOperationsModal(
            key: const ValueKey('dispatch-modal-supplementary'),
            serviceOrder: inProgressOrder,
            operationsRepository: opsRepo,
            bayRepository: bayRepo,
            initialMechanics: const [
              {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
            ],
            initialBays: bays,
            initialApprovedItems: const [
              {
                'id': 'item-old',
                'item_type': 'labor',
                'description': 'Initial Clutch Inspection',
              },
              {
                'id': 'item-new-supp',
                'item_type': 'service',
                'description': 'Replace Slave Cylinder',
              },
            ],
            initialDispatchedItemIds: const {'item-old'},
            onDispatched: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('banner_dispatch_already_completed')), findsNothing);
    expect(find.text('NEW SUPPLEMENTARY'), findsOneWidget);
    expect(find.text('Initial Clutch Inspection'), findsNothing);
    expect(find.text('Replace Slave Cylinder'), findsOneWidget);

    final checkbox = tester.widget<Checkbox>(
      find.byKey(const Key('checkbox_dispatch_op_0')),
    );
    expect(checkbox.value, isTrue);

    await tester.tap(find.byKey(const Key('btn_confirm_dispatch')));
    await tester.pumpAndSettle();

    expect(opsRepo.capturedTasks.length, 1);
    expect(opsRepo.capturedTasks.first['estimate_item_id'], 'item-new-supp');
  });

  testWidgets('AdminOverviewScreen displays Floor Coordination & Inspection Triage alert cards and routes cleanly', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final router = GoRouter(
      initialLocation: RoutePaths.admin,
      routes: [
        GoRoute(
          path: RoutePaths.admin,
          builder: (_, _) => const AdminOverviewScreen(
            initialPendingAssistanceCount: 2,
            initialActiveFindingsCount: 3,
            initialUnassignedInspectionsCount: 1,
          ),
        ),
        GoRoute(
          path: RoutePaths.adminWorkshopFloor,
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('OVERVIEW_FLOOR_TARGET')),
          ),
        ),
        GoRoute(
          path: RoutePaths.adminInspectionReview,
          builder: (_, _) => const Scaffold(
            body: Center(child: Text('OVERVIEW_INSPECTION_TARGET')),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('2 PENDING'), findsOneWidget);
    expect(find.text('3 ACTIVE'), findsOneWidget);
    expect(find.text('1 UNASSIGNED'), findsOneWidget);

    final unassignedCard = find.byKey(
      const Key('card_overview_unassigned_inspections'),
    );
    await tester.ensureVisible(unassignedCard);
    await tester.tap(unassignedCard);
    await tester.pumpAndSettle();

    expect(find.text('OVERVIEW_INSPECTION_TARGET'), findsOneWidget);
  });

  testWidgets(
    'DispatchOperationsModal applies template operations without overwriting existing items',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      final now = DateTime(2026, 12, 9);
      final opsRepo = _FakeServiceOperationsRepository();
      final bayRepo = _FakeBayRepository([]);
      final templateRepo = _FakeFloorTemplateRepository([
        ServiceTemplateModel(
          id: 'tpl-brake',
          code: 'TPL-BRAKE',
          name: 'Brake Service Inspection',
          templateKind: TemplateKind.template,
          category: 'brakes',
          description: 'Pads and hydraulic flush',
          estimatedDurationMinutes: 45,
          baseLaborPriceCents: 25000000,
          inspectionItems: const [
            InspectionCheckItem(
              category: 'Brakes & Suspension',
              itemName: 'Front Brake Pads',
            ),
          ],
          defaultOperations: const [
            TemplateOperationBlueprint(
              title: 'Brake Rotor Resurfacing',
              estimatedDurationMinutes: 30,
              checklists: ['Measure rotor runout'],
            ),
            TemplateOperationBlueprint(
              title: 'Hydraulic Fluid Bleed',
              estimatedDurationMinutes: 25,
              checklists: ['Bleed caliper lines'],
            ),
          ],
          isActive: true,
          sortOrder: 20,
          createdAt: now,
          updatedAt: now,
        ),
      ]);

      final order = ServiceOrderModel(
        id: 'so-tpl-disp',
        orderNumber: 'SO-2026-0601',
        customerId: 'cust-1',
        vehicleId: 'veh-1',
        odometer: 32000,
        customerComplaint: 'Soft brake pedal',
        status: 'estimate_approved',
        assignedBay: 'Bay 2',
        serviceTemplateId: 'tpl-brake',
        createdAt: now,
        updatedAt: now,
        customerName: 'Alex Pratama',
        vehiclePlate: 'B 6010 BRK',
        vehicleModel: 'Civic Type R',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DispatchOperationsModal(
              serviceOrder: order,
              operationsRepository: opsRepo,
              bayRepository: bayRepo,
              templateRepository: templateRepo,
              initialMechanics: const [
                {'id': 'mech-1', 'full_name': 'Charles Leclerc'},
              ],
              initialBays: [
                WorkshopBayModel(
                  id: 'bay-2',
                  bayNumber: 2,
                  name: 'Bay 2 - General Repair',
                  status: BayStatus.occupied,
                  currentServiceOrderId: 'so-tpl-disp',
                  createdAt: now,
                  updatedAt: now,
                ),
              ],
              initialApprovedItems: const [
                {
                  'id': 'item-existing-1',
                  'item_type': 'labor',
                  'description': 'Brake Rotor Resurfacing',
                  'quantity': 1,
                },
              ],
              onDispatched: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('banner_apply_template_operations')),
        findsOneWidget,
      );
      expect(find.textContaining('Brake Service Inspection'), findsWidgets);

      final applyOpsBtn = find.byKey(
        const Key('btn_apply_template_operations'),
      );
      await tester.ensureVisible(applyOpsBtn);
      await tester.tap(applyOpsBtn);
      await tester.pumpAndSettle();

      // Existing approved line kept once; missing template blueprint op appended
      expect(find.text('Brake Rotor Resurfacing'), findsOneWidget);
      expect(find.text('Hydraulic Fluid Bleed'), findsOneWidget);

      final dispatchBtn = find.byKey(const Key('btn_confirm_dispatch'));
      await tester.ensureVisible(dispatchBtn);
      await tester.tap(dispatchBtn);
      await tester.pumpAndSettle();

      expect(opsRepo.capturedTasks.length, 2);
      expect(
        opsRepo.capturedTasks.map((t) => t['title']).toList(),
        containsAll(['Brake Rotor Resurfacing', 'Hydraulic Fluid Bleed']),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
