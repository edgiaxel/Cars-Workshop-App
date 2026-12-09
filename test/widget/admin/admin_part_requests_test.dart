import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/admin/presentation/admin_part_requests_screen.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';

class _FakePartOperationsRepository extends PartOperationsRepository {
  _FakePartOperationsRepository({
    List<PartRequestModel>? requestStore,
    List<ServiceTaskPartConsumptionModel>? consumptionStore,
  })  : requestStore = List.from(requestStore ?? const []),
        consumptionStore = List.from(consumptionStore ?? const []);

  final List<PartRequestModel> requestStore;
  final List<ServiceTaskPartConsumptionModel> consumptionStore;
  final List<(String, int)> fulfilledCalls = [];
  final List<(String, String?)> rejectedCalls = [];

  @override
  Future<List<PartRequestModel>> fetchRequests({
    String? serviceOrderId,
    String? status,
  }) async {
    if (status == null || status == 'all') {
      return List<PartRequestModel>.from(requestStore);
    }
    return requestStore.where((r) => r.status == status).toList();
  }

  @override
  Future<PartRequestModel> fulfillRequest({
    required String requestId,
    required int quantityToFulfill,
  }) async {
    fulfilledCalls.add((requestId, quantityToFulfill));
    final idx = requestStore.indexWhere((r) => r.id == requestId);
    final old = requestStore[idx];
    final nextFulfilled = old.quantityFulfilled + quantityToFulfill;
    final nextStatus =
        nextFulfilled >= old.quantityRequested ? 'fulfilled' : 'partially_fulfilled';
    final updated = PartRequestModel(
      id: old.id,
      serviceOrderId: old.serviceOrderId,
      taskId: old.taskId,
      partId: old.partId,
      requestedBy: old.requestedBy,
      quantityRequested: old.quantityRequested,
      quantityFulfilled: nextFulfilled,
      status: nextStatus,
      notes: old.notes,
      createdAt: old.createdAt,
      updatedAt: old.updatedAt,
      partSku: old.partSku,
      partName: old.partName,
      partUnit: old.partUnit,
      requestedByName: old.requestedByName,
      orderNumber: old.orderNumber,
      vehiclePlate: old.vehiclePlate,
      taskTitle: old.taskTitle,
    );
    requestStore[idx] = updated;
    return updated;
  }

  @override
  Future<PartRequestModel> rejectRequest({
    required String requestId,
    String? reason,
  }) async {
    rejectedCalls.add((requestId, reason));
    final idx = requestStore.indexWhere((r) => r.id == requestId);
    final old = requestStore[idx];
    final updated = PartRequestModel(
      id: old.id,
      serviceOrderId: old.serviceOrderId,
      taskId: old.taskId,
      partId: old.partId,
      requestedBy: old.requestedBy,
      quantityRequested: old.quantityRequested,
      quantityFulfilled: old.quantityFulfilled,
      status: 'rejected',
      notes: reason ?? old.notes,
      createdAt: old.createdAt,
      updatedAt: old.updatedAt,
      partSku: old.partSku,
      partName: old.partName,
      partUnit: old.partUnit,
      requestedByName: old.requestedByName,
      orderNumber: old.orderNumber,
      vehiclePlate: old.vehiclePlate,
      taskTitle: old.taskTitle,
    );
    requestStore[idx] = updated;
    return updated;
  }

  @override
  Future<List<ServiceTaskPartConsumptionModel>> fetchAllConsumptions({
    String? serviceOrderId,
  }) async {
    return List<ServiceTaskPartConsumptionModel>.from(consumptionStore);
  }
}

void main() {
  testWidgets('AdminPartRequestsScreen renders filter bar and telemetry layout', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminPartRequestsScreen(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(AdminPartRequestsScreen), findsOneWidget);
    expect(find.text('FLOOR PART COORDINATION'), findsOneWidget);
    expect(find.text('FILTER:'), findsOneWidget);
    expect(find.text('PENDING'), findsWidgets);
  });

  testWidgets('displays order metadata, hides terminal request actions, and renders cleanly on 375px mobile', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1, 10, 30);
    final requests = [
      PartRequestModel(
        id: 'req-open',
        serviceOrderId: 'so-1',
        taskId: 't-1',
        partId: 'part-1',
        requestedBy: 'mech-1',
        quantityRequested: 4,
        quantityFulfilled: 0,
        status: 'pending',
        createdAt: now,
        updatedAt: now,
        partSku: 'BRK-PAD-01',
        partName: 'Ceramic Front Brake Pads',
        partUnit: 'set',
        requestedByName: 'Carlos Sainz',
        orderNumber: 'SO-2026-0881',
        vehiclePlate: 'B 7788 PIT',
        taskTitle: 'Front Brake Pad Replacement',
      ),
      PartRequestModel(
        id: 'req-done',
        serviceOrderId: 'so-2',
        taskId: 't-2',
        partId: 'part-2',
        requestedBy: 'mech-2',
        quantityRequested: 2,
        quantityFulfilled: 2,
        status: 'fulfilled',
        createdAt: now,
        updatedAt: now,
        partSku: 'OIL-FLT-02',
        partName: 'OEM Oil Filter',
        partUnit: 'pcs',
        requestedByName: 'Sergio Perez',
        orderNumber: 'SO-2026-0882',
        vehiclePlate: 'B 2233 OIL',
        taskTitle: 'Engine Oil Service',
      ),
      PartRequestModel(
        id: 'req-rej',
        serviceOrderId: 'so-3',
        taskId: 't-3',
        partId: 'part-3',
        requestedBy: 'mech-2',
        quantityRequested: 1,
        quantityFulfilled: 0,
        status: 'rejected',
        createdAt: now,
        updatedAt: now,
        partSku: 'SPK-PLG-03',
        partName: 'Iridium Spark Plug',
        partUnit: 'pcs',
        requestedByName: 'Sergio Perez',
        orderNumber: 'SO-2026-0883',
        vehiclePlate: 'B 9911 SPK',
        taskTitle: 'Ignition Tune-Up',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminPartRequestsScreen(
            initialRequests: requests,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('SO-2026-0881'), findsOneWidget);
    expect(find.text('B 7788 PIT'), findsOneWidget);
    expect(find.text('Task: Front Brake Pad Replacement'), findsOneWidget);
    expect(find.text('Tech: Carlos Sainz'), findsOneWidget);

    // Switch to ALL REQUESTS
    await tester.tap(find.text('ALL REQUESTS'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Action buttons appear only on open request, hidden on terminal requests
    expect(find.byKey(const Key('btn_issue_part_req-open')), findsOneWidget);
    expect(find.byKey(const Key('btn_custom_qty_part_req-open')), findsOneWidget);
    expect(find.byKey(const Key('btn_reject_part_req-open')), findsOneWidget);

    expect(find.byKey(const Key('btn_issue_part_req-done')), findsNothing);
    expect(find.byKey(const Key('btn_custom_qty_part_req-done')), findsNothing);
    expect(find.byKey(const Key('btn_reject_part_req-done')), findsNothing);

    expect(find.byKey(const Key('btn_issue_part_req-rej')), findsNothing);
    expect(find.byKey(const Key('btn_custom_qty_part_req-rej')), findsNothing);
    expect(find.byKey(const Key('btn_reject_part_req-rej')), findsNothing);
  });

  testWidgets('Custom Qty dialog validates 1..remainingQuantity and available stock cap', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1, 10, 30);
    final fakeRepo = _FakePartOperationsRepository(
      requestStore: [
        PartRequestModel(
          id: 'req-cap-1',
          serviceOrderId: 'so-1',
          taskId: 't-1',
          partId: 'part-1',
          requestedBy: 'mech-1',
          quantityRequested: 5,
          quantityFulfilled: 1,
          status: 'partially_fulfilled',
          createdAt: now,
          updatedAt: now,
          partSku: 'CLU-KIT-09',
          partName: 'Clutch Release Bearing',
          partUnit: 'pcs',
          requestedByName: 'Charles Leclerc',
          orderNumber: 'SO-2026-0901',
          vehiclePlate: 'B 1122 CLT',
          taskTitle: 'Clutch Overhaul',
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminPartRequestsScreen(
            partOperationsRepository: fakeRepo,
            initialRequests: fakeRepo.requestStore,
            initialAvailableStockByPartId: const {'part-1': 3},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch filter to ALL REQUESTS so partially_fulfilled is shown
    await tester.tap(find.text('ALL REQUESTS'));
    await tester.pumpAndSettle();

    // Full ISSUE 4 is disabled when available stock is 3 (< remaining 4)
    final issueBtn = tester.widget<ElevatedButton>(
      find.byKey(const Key('btn_issue_part_req-cap-1')),
    );
    expect(issueBtn.onPressed, isNull);

    // Open Custom Qty dialog
    await tester.tap(find.byKey(const Key('btn_custom_qty_part_req-cap-1')));
    await tester.pumpAndSettle();

    final qtyInput = find.byKey(const Key('input_custom_fulfill_qty'));
    expect(qtyInput, findsOneWidget);

    // Enter 4 -> exceeds stock 3
    await tester.enterText(qtyInput, '4');
    await tester.pumpAndSettle();
    expect(find.text('Cannot exceed available warehouse stock (3).'), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(find.byKey(const Key('btn_confirm_custom_fulfill'))).onPressed,
      isNull,
    );

    // Enter 0 -> must be >= 1
    await tester.enterText(qtyInput, '0');
    await tester.pumpAndSettle();
    expect(find.text('Enter a quantity between 1 and 4.'), findsOneWidget);
    expect(
      tester.widget<ElevatedButton>(find.byKey(const Key('btn_confirm_custom_fulfill'))).onPressed,
      isNull,
    );

    // Enter valid 2 -> confirm works
    await tester.enterText(qtyInput, '2');
    await tester.pumpAndSettle();
    final confirmBtn = find.byKey(const Key('btn_confirm_custom_fulfill'));
    expect(tester.widget<ElevatedButton>(confirmBtn).onPressed, isNotNull);
    await tester.tap(confirmBtn);
    await tester.pumpAndSettle();

    expect(fakeRepo.fulfilledCalls, [('req-cap-1', 2)]);
  });

  testWidgets('renders Recorded Part Usage & Returns ledger via consumptionsLoaderOverride', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final now = DateTime(2026, 12, 1, 14, 15);
    final consumptions = [
      ServiceTaskPartConsumptionModel(
        id: 'cons-1',
        serviceOrderId: 'so-1',
        taskId: 't-1',
        partId: 'part-1',
        quantityIssued: 4,
        quantityConsumed: 3,
        quantityReturned: 1,
        unitCostCents: 15000000,
        totalCostCents: 45000000,
        recordedBy: 'mech-1',
        createdAt: now,
        partSku: 'ENG-OIL-5W30',
        partName: 'Synthetic Motor Oil 5W-30',
        partUnit: 'L',
        recordedByName: 'Charles Leclerc',
        orderNumber: 'SO-2026-0950',
        vehiclePlate: 'B 9500 GT',
        taskTitle: 'Engine Oil Replacement',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminPartRequestsScreen(
            initialRequests: const [],
            consumptionsLoaderOverride: () async => consumptions,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('section_part_consumptions')), findsOneWidget);
    expect(find.text('RECORDED PART USAGE & RETURNS (1)'), findsOneWidget);
    expect(find.text('Synthetic Motor Oil 5W-30'), findsOneWidget);
    expect(find.text('SO-2026-0950'), findsOneWidget);
    expect(find.text('B 9500 GT'), findsOneWidget);
    expect(find.text('Task: Engine Oil Replacement'), findsOneWidget);
    expect(find.text('Issued: 4 L'), findsOneWidget);
    expect(find.text('Consumed: 3 L'), findsOneWidget);
    expect(find.text('Returned: 1 L'), findsOneWidget);
    expect(find.text('Recorded by: Charles Leclerc'), findsOneWidget);
  });
}
