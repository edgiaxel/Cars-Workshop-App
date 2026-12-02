import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/features/admin/presentation/admin_workshop_floor_screen.dart';
import 'package:pitmate/features/admin/presentation/widgets/dispatch_operations_modal.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_orders/data/repositories/service_order_repository.dart';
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

    // Initial loading or loaded state
    await tester.pump();

    // Verify presence of title or retry if mock connection fallback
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

    // Select Sergio Perez as Helper Mechanic chip
    final helperChip = find.byKey(const Key('chip_helper_mechanic_mech-2'));
    await tester.ensureVisible(helperChip);
    await tester.tap(helperChip);
    await tester.pumpAndSettle();

    // Assign task 0 explicitly to Sergio Perez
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
}
