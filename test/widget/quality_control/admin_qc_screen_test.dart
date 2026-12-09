import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/quality_control/data/models/qc_inspection_model.dart';
import 'package:pitmate/features/quality_control/data/repositories/qc_repository.dart';
import 'package:pitmate/features/quality_control/presentation/admin_qc_screen.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class FakeQcRepository implements IQcRepository {
  FakeQcRepository({
    this.pendingOrders = const [],
    this.inspection,
  });

  List<ServiceOrderModel> pendingOrders;
  QcInspectionModel? inspection;

  bool recordQcResultCalled = false;
  QcStatus? lastRecordedStatus;
  String? lastFailureReason;
  List<QcChecklistItemModel>? lastRecordedItems;

  bool returnToRepairCalled = false;
  String? lastCorrectionNotes;

  @override
  Future<Result<List<ServiceOrderModel>>> fetchQcPendingOrders() async {
    return Result.success(pendingOrders);
  }

  @override
  Future<Result<QcInspectionModel?>> fetchActiveInspectionForOrder(String orderId) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<QcInspectionModel?>> fetchInspectionById(String inspectionId) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<String>> submitOrderForQc({
    required String serviceOrderId,
    required String inspectorId,
  }) async {
    return const Result.success('qc-new-1');
  }

  @override
  Future<Result<bool>> recordQcResult({
    required String qcInspectionId,
    required QcStatus status,
    String? notes,
    String? failureReason,
    List<QcChecklistItemModel>? items,
  }) async {
    recordQcResultCalled = true;
    lastRecordedStatus = status;
    lastFailureReason = failureReason;
    lastRecordedItems = items;
    if (inspection != null) {
      inspection = inspection!.copyWith(
        status: status,
        notes: notes,
        failureReason: failureReason,
        items: items,
      );
    }
    return const Result.success(true);
  }

  @override
  Future<Result<bool>> returnToRepairFromQc({
    required String qcInspectionId,
    required String correctionNotes,
  }) async {
    returnToRepairCalled = true;
    lastCorrectionNotes = correctionNotes;
    if (inspection != null) {
      inspection = inspection!.copyWith(
        status: QcStatus.failed,
        failureReason: correctionNotes,
        correctionNotes: correctionNotes,
      );
    }
    return const Result.success(true);
  }

  @override
  Future<Result<QcChecklistItemModel>> addChecklistItem({
    required String qcInspectionId,
    required String category,
    required String itemName,
  }) async {
    final newItem = QcChecklistItemModel(
      id: 'qc-custom-${DateTime.now().millisecondsSinceEpoch}',
      qcInspectionId: qcInspectionId,
      category: category,
      itemName: itemName,
    );
    if (inspection != null) {
      inspection = inspection!.copyWith(
        items: [...inspection!.items, newItem],
      );
    }
    return Result.success(newItem);
  }
}

void main() {
  final testOrder = ServiceOrderModel(
    id: 'so-101',
    orderNumber: 'SO-2026-0045',
    customerId: 'cust-1',
    vehicleId: 'veh-1',
    odometer: 32500,
    customerComplaint: 'Brake pads replacement and full oil service',
    assignedBay: 'Bay 02',
    status: 'qc_pending',
    createdAt: DateTime.now().subtract(const Duration(hours: 3)),
    updatedAt: DateTime.now().subtract(const Duration(minutes: 15)),
    customerName: 'Budi Santoso',
    customerPhone: '+62 812-3456-7890',
    vehiclePlate: 'B 1234 SPO',
    vehicleMake: 'Honda',
    vehicleModel: 'Civic Type R',
  );

  final testItems = [
    const QcChecklistItemModel(
      id: 'item-mech-1',
      qcInspectionId: 'qc-101',
      category: 'Mechanical',
      itemName: 'Braking system test & pedal firmness',
      isPassed: true,
    ),
    const QcChecklistItemModel(
      id: 'item-fluid-1',
      qcInspectionId: 'qc-101',
      category: 'Fluids',
      itemName: 'Engine oil, coolant & brake fluid levels',
      isPassed: true,
    ),
    const QcChecklistItemModel(
      id: 'item-elec-1',
      qcInspectionId: 'qc-101',
      category: 'Electrical',
      itemName: 'Headlights, indicators & battery terminals',
      isPassed: false,
    ),
    const QcChecklistItemModel(
      id: 'item-safe-1',
      qcInspectionId: 'qc-101',
      category: 'Safety',
      itemName: 'Torque spec verification on wheel nuts',
      isPassed: true,
    ),
    const QcChecklistItemModel(
      id: 'item-cosm-1',
      qcInspectionId: 'qc-101',
      category: 'Cosmetics',
      itemName: 'Vehicle clean, floor mats & protective film removed',
      isPassed: false,
    ),
  ];

  final testInspection = QcInspectionModel(
    id: 'qc-101',
    serviceOrderId: 'so-101',
    inspectorId: 'insp-1',
    status: QcStatus.inProgress,
    notes: 'Initial road test done',
    createdAt: DateTime.now().subtract(const Duration(hours: 1)),
    updatedAt: DateTime.now().subtract(const Duration(minutes: 10)),
    items: testItems,
    orderNumber: 'SO-2026-0045',
    customerName: 'Budi Santoso',
    customerPhone: '+62 812-3456-7890',
    vehiclePlate: 'B 1234 SPO',
    vehicleMake: 'Honda',
    vehicleModel: 'Civic Type R',
    serviceOrder: testOrder,
  );

  Widget buildScreen(
    FakeQcRepository repo, {
    String? serviceOrderId,
    String? qcInspectionId,
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminQcScreen(
          repository: repo,
          serviceOrderId: serviceOrderId,
          qcInspectionId: qcInspectionId,
        ),
      ),
    );
  }

  group('AdminQcScreen Widget Tests', () {
    testWidgets('renders empty state when no orders are in qc_pending', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeQcRepository(pendingOrders: []);

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      expect(find.text('No Orders Awaiting Quality Control'), findsOneWidget);
      expect(find.text('REFRESH QUEUE'), findsOneWidget);
    });

    testWidgets('renders pending orders queue and active checklist items', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeQcRepository(
        pendingOrders: [testOrder],
        inspection: testInspection,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Verify order queue
      expect(find.text('SO-2026-0045'), findsWidgets);
      expect(find.text('Budi Santoso'), findsWidgets);
      expect(find.text('Honda Civic Type R [B 1234 SPO]'), findsWidgets);

      // Verify 5 categories
      expect(find.text('MECHANICAL'), findsOneWidget);
      expect(find.text('FLUIDS'), findsOneWidget);
      expect(find.text('ELECTRICAL'), findsOneWidget);
      expect(find.text('SAFETY'), findsOneWidget);
      expect(find.text('COSMETICS'), findsOneWidget);

      // Verify checklist items
      expect(find.text('Braking system test & pedal firmness'), findsOneWidget);
      expect(find.text('Engine oil, coolant & brake fluid levels'), findsOneWidget);
      expect(find.text('Headlights, indicators & battery terminals'), findsOneWidget);
      expect(find.text('Torque spec verification on wheel nuts'), findsOneWidget);
      expect(find.text('Vehicle clean, floor mats & protective film removed'), findsOneWidget);

      // Verify buttons
      expect(find.byKey(const Key('qc_pass_button')), findsOneWidget);
      expect(find.byKey(const Key('qc_fail_return_button')), findsOneWidget);
    });

    testWidgets('toggling checklist item updates pass status', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeQcRepository(
        pendingOrders: [testOrder],
        inspection: testInspection,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Electrical item is initially failed; scroll to and tap PASS on it
      final passToggleKey = const Key('qc_toggle_pass_item-elec-1');
      await tester.ensureVisible(find.byKey(passToggleKey));
      await tester.tap(find.byKey(passToggleKey));
      await tester.pumpAndSettle();

      // Cosmetics item is initially failed; scroll to and tap PASS on it
      final cosmPassKey = const Key('qc_toggle_pass_item-cosm-1');
      await tester.ensureVisible(find.byKey(cosmPassKey));
      await tester.tap(find.byKey(cosmPassKey));
      await tester.pumpAndSettle();

      // Completion text should now indicate 5 OF 5 VERIFIED (100%)
      expect(find.text('CHECKLIST COMPLETION: 5 OF 5 VERIFIED'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('pass quality control records passed result when all items pass', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // Inspection where all items are passed
      final allPassedItems = testItems.map((i) => i.copyWith(isPassed: true)).toList();
      final allPassedInspection = testInspection.copyWith(items: allPassedItems);

      final repo = FakeQcRepository(
        pendingOrders: [testOrder],
        inspection: allPassedInspection,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      final passButton = find.byKey(const Key('qc_pass_button'));
      await tester.ensureVisible(passButton);
      await tester.tap(passButton);
      await tester.pumpAndSettle();

      expect(repo.recordQcResultCalled, isTrue);
      expect(repo.lastRecordedStatus, QcStatus.passed);
    });

    testWidgets('fail and return to repair opens dialog and calls returnToRepairFromQc', (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeQcRepository(
        pendingOrders: [testOrder],
        inspection: testInspection,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      final returnButton = find.byKey(const Key('qc_fail_return_button'));
      await tester.ensureVisible(returnButton);
      await tester.tap(returnButton);
      await tester.pumpAndSettle();

      // Dialog is open
      expect(find.text('FAIL & RETURN TO REPAIR'), findsWidgets);
      expect(find.byKey(const Key('qc_correction_notes_input')), findsOneWidget);

      // Enter defect notes
      await tester.enterText(
        find.byKey(const Key('qc_correction_notes_input')),
        'Left headlight indicator wiring loose. Fix connection.',
      );
      await tester.pumpAndSettle();

      // Tap confirm button
      await tester.tap(find.byKey(const Key('qc_confirm_return_button')));
      await tester.pumpAndSettle();

      expect(repo.returnToRepairCalled, isTrue);
      expect(repo.lastCorrectionNotes, 'Left headlight indicator wiring loose. Fix connection.');
    });

    testWidgets('PASS ALL 5 CHECKS marks all items passed and renders NotificationBellButton + SnackBar action on pass', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = FakeQcRepository(
        pendingOrders: [testOrder],
        inspection: testInspection,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('notification_bell_button')), findsOneWidget);
      expect(find.text('CHECKLIST COMPLETION: 3 OF 5 VERIFIED'), findsOneWidget);

      final passAllBtn = find.byKey(const Key('btn_qc_pass_all'));
      expect(passAllBtn, findsOneWidget);
      await tester.ensureVisible(passAllBtn);
      await tester.tap(passAllBtn);
      await tester.pumpAndSettle();

      expect(find.text('CHECKLIST COMPLETION: 5 OF 5 VERIFIED'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);

      final passButton = find.byKey(const Key('qc_pass_button'));
      await tester.ensureVisible(passButton);
      await tester.tap(passButton);
      await tester.pumpAndSettle();

      expect(repo.recordQcResultCalled, isTrue);
      expect(repo.lastRecordedStatus, QcStatus.passed);
      expect(find.text('GO TO INVOICES'), findsOneWidget);
      expect(find.byKey(const Key('banner_qc_finalized')), findsOneWidget);
      expect(find.byKey(const Key('qc_pass_button')), findsNothing);
      expect(find.byKey(const Key('qc_fail_return_button')), findsNothing);
    });

    testWidgets(
        'finalized passed QC shows banner with Invoices and Handover CTAs, disables switches, locks notes, and hides submit buttons at 375px',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final allPassedItems =
          testItems.map((i) => i.copyWith(isPassed: true)).toList();
      final passedInspection = testInspection.copyWith(
        id: 'qc-passed-1',
        status: QcStatus.passed,
        items: allPassedItems,
        notes: 'Road test passed cleanly',
      );
      final repo = FakeQcRepository(
        pendingOrders: const [],
        inspection: passedInspection,
      );

      await tester.pumpWidget(
        buildScreen(repo, qcInspectionId: 'qc-passed-1'),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('banner_qc_finalized')), findsOneWidget);
      expect(find.text('QUALITY CONTROL PASSED - FINALIZED'), findsOneWidget);
      expect(find.byKey(const Key('btn_qc_finalized_invoices')), findsOneWidget);
      expect(find.byKey(const Key('btn_qc_finalized_handover')), findsOneWidget);
      expect(find.byKey(const Key('qc_pass_button')), findsNothing);
      expect(find.byKey(const Key('qc_fail_return_button')), findsNothing);
      expect(find.byKey(const Key('btn_qc_pass_all')), findsNothing);

      // Switches are absorbed/disabled and do not alter completion count
      final failSwitch = find.byKey(const Key('qc_toggle_fail_item-mech-1'));
      await tester.ensureVisible(failSwitch);
      await tester.tap(failSwitch, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('CHECKLIST COMPLETION: 5 OF 5 VERIFIED'), findsOneWidget);
      expect(
        tester
            .widget<InkWell>(failSwitch)
            .onTap,
        isNull,
      );

      final notesField = tester.widget<TextField>(
        find.byKey(const Key('qc_general_notes_input')),
      );
      expect(notesField.readOnly, isTrue);

      await tester.enterText(
        find.byKey(const Key('qc_general_notes_input')),
        'Attempted overwrite',
      );
      await tester.pumpAndSettle();
      expect(notesField.controller?.text, 'Road test passed cleanly');
    });

    testWidgets(
        'finalized failed QC shows rework banner with Workshop Floor CTA, locks switches and item notes, and hides action buttons',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final failedInspection = testInspection.copyWith(
        id: 'qc-failed-1',
        status: QcStatus.failed,
        correctionNotes: 'Re-bleed rear brake caliper and re-torque',
        failureReason: 'Re-bleed rear brake caliper and re-torque',
      );
      final repo = FakeQcRepository(
        pendingOrders: const [],
        inspection: failedInspection,
      );

      await tester.pumpWidget(
        buildScreen(repo, qcInspectionId: 'qc-failed-1'),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('banner_qc_finalized')), findsOneWidget);
      expect(
        find.text('QUALITY CONTROL FAILED - RETURNED TO REPAIR'),
        findsOneWidget,
      );
      expect(
        find.text('Correction Notes: Re-bleed rear brake caliper and re-torque'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('btn_qc_finalized_workshop_floor')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('qc_pass_button')), findsNothing);
      expect(find.byKey(const Key('qc_fail_return_button')), findsNothing);

      final passSwitch = find.byKey(const Key('qc_toggle_pass_item-elec-1'));
      await tester.ensureVisible(passSwitch);
      await tester.tap(passSwitch, warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(find.text('CHECKLIST COMPLETION: 3 OF 5 VERIFIED'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('qc_item_notes_item-elec-1')))
            .readOnly,
        isTrue,
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('qc_general_notes_input')))
            .readOnly,
        isTrue,
      );
      expect(find.byKey(const Key('btn_add_custom_qc_check')), findsNothing);
    });

    testWidgets(
        'M10: dynamic PASS ALL N CHECKS, template chip, and + Custom QC Check at 320px',
        (tester) async {
      tester.view.physicalSize = const Size(320, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final scopedOrder = testOrder.copyWith(
        serviceTemplateId: 'tpl-oil',
        serviceTemplateName: 'Oil Change Service',
        workflowMode: 'scoped',
      );
      final scopedItems = [
        const QcChecklistItemModel(
          id: 'qc-oil-1',
          qcInspectionId: 'qc-scoped-1',
          category: 'Fluids',
          itemName: 'Oil level verified on dipstick',
          isPassed: false,
        ),
        const QcChecklistItemModel(
          id: 'qc-oil-2',
          qcInspectionId: 'qc-scoped-1',
          category: 'Safety',
          itemName: 'Oil cap secured & drain plug dry',
          isPassed: true,
        ),
      ];
      final scopedInspection = testInspection.copyWith(
        id: 'qc-scoped-1',
        items: scopedItems,
        serviceOrder: scopedOrder,
      );

      final repo = FakeQcRepository(
        pendingOrders: [scopedOrder],
        inspection: scopedInspection,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminQcScreen(
              repository: repo,
              templateRepository: _FakeQcTemplateRepository(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('qc_template_scope_chip')), findsOneWidget);
      expect(find.text('OIL CHANGE SERVICE'), findsOneWidget);
      expect(find.text('PASS ALL 2 CHECKS'), findsOneWidget);
      expect(find.byKey(const Key('btn_add_custom_qc_check')), findsOneWidget);

      final addCustomBtn = find.byKey(const Key('btn_add_custom_qc_check'));
      await tester.ensureVisible(addCustomBtn);
      await tester.tap(addCustomBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('input_custom_qc_item_name')),
        'Under-tray bolts torqued',
      );
      await tester.tap(find.byKey(const Key('btn_confirm_add_custom_qc')));
      await tester.pumpAndSettle();

      expect(find.text('Under-tray bolts torqued'), findsOneWidget);
      expect(find.text('PASS ALL 3 CHECKS'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeQcTemplateRepository implements IServiceTemplateRepository {
  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async =>
      const Result.success(null);

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async =>
      const Result.success([]);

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
