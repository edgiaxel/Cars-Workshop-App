import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/admin/presentation/admin_inspection_review_screen.dart';
import 'package:pitmate/features/inspections/data/models/inspection_finding_model.dart';
import 'package:pitmate/features/inspections/data/models/inspection_model.dart';
import 'package:pitmate/features/inspections/data/models/service_order_telemetry.dart';
import 'package:pitmate/features/inspections/data/repositories/inspection_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class FakeAdminReviewRepository implements IInspectionRepository {
  FakeAdminReviewRepository({
    required this.telemetry,
    required this.inspection,
    required this.findings,
  });

  final ServiceOrderTelemetry telemetry;
  InspectionModel inspection;
  final List<InspectionFinding> findings;
  int updateChecklistSchemaCalls = 0;
  List<InspectionCheckItem>? lastSavedChecklistSchema;
  String? lastSavedTemplateName;

  @override
  Future<Result<InspectionModel?>> fetchInspectionByOrderId(String orderId) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<InspectionModel?>> fetchInspectionById(String inspectionId) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<List<InspectionFinding>>> fetchInspectionFindings(String inspectionId) async {
    return Result.success(findings);
  }

  @override
  Future<Result<InspectionFinding>> saveFinding(InspectionFinding finding) async {
    return Result.success(finding);
  }

  @override
  Future<Result<void>> deleteFinding(String findingId) async {
    return const Result.success(null);
  }

  @override
  Future<Result<InspectionModel>> submitInspection(
    String inspectionId,
    String summary, {
    String? mechanicId,
  }) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<InspectionModel>> createOrGetInspection(
    String serviceOrderId, {
    String? mechanicId,
  }) async {
    return Result.success(inspection);
  }

  @override
  Future<Result<ServiceOrderTelemetry?>> fetchOrderTelemetry(String orderId) async {
    return Result.success(telemetry);
  }

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchInspectionsList() async {
    return Result.success([
      {
        'id': inspection.id,
        'service_order_id': inspection.serviceOrderId,
        'status': inspection.status.value,
        'service_orders': {
          'order_number': telemetry.orderNumber,
          'vehicles': {
            'license_plate': telemetry.licensePlate,
            'model': telemetry.model,
          },
        },
      },
    ]);
  }

  @override
  Future<Result<InspectionModel>> updateChecklistSchema({
    required String inspectionId,
    required List<InspectionCheckItem> checklistSchema,
    String? templateId,
    String? templateName,
  }) async {
    updateChecklistSchemaCalls++;
    lastSavedChecklistSchema = checklistSchema;
    lastSavedTemplateName = templateName;
    final updated = inspection.copyWith(
      checklistSchema: checklistSchema,
      templateId: templateId,
      templateName: templateName,
    );
    inspection = updated;
    return Result.success(updated);
  }
}

void main() {
  final testTelemetry = const ServiceOrderTelemetry(
    orderId: 'so-101',
    orderNumber: 'SO-2026-0143',
    customerName: 'Alex Pratama',
    customerPhone: '+62 812-9988-7766',
    licensePlate: 'B 9912 SPO',
    make: 'Honda',
    model: 'Civic Type R (FL5)',
    year: 2023,
    odometer: 14250,
    customerComplaint: 'Brake judder at high speeds',
    assignedBay: 'Bay 02',
    status: 'estimate_pending',
  );

  final testInspection = InspectionModel(
    id: 'insp-101',
    serviceOrderId: 'so-101',
    mechanicId: 'mech-01',
    status: InspectionStatus.completed,
    summary: 'Front pads severely worn. Rotors glazed.',
    startedAt: DateTime.now().subtract(const Duration(hours: 2)),
    completedAt: DateTime.now().subtract(const Duration(minutes: 30)),
    createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    updatedAt: DateTime.now().subtract(const Duration(minutes: 30)),
  );

  final testFindings = [
    InspectionFinding(
      id: 'f1',
      inspectionId: 'insp-101',
      category: 'Powertrain',
      itemName: 'Engine Oil',
      condition: FindingCondition.good,
      severity: SeverityLevel.low,
      notes: 'Oil level optimal',
      recommendedAction: 'None',
      createdAt: DateTime.now(),
    ),
    InspectionFinding(
      id: 'f2',
      inspectionId: 'insp-101',
      category: 'Brakes & Suspension',
      itemName: 'Front Brake Pads',
      condition: FindingCondition.critical,
      severity: SeverityLevel.urgent,
      notes: 'Pad thickness 2.5mm',
      recommendedAction: 'Replace with track/street compound pads',
      createdAt: DateTime.now(),
    ),
    InspectionFinding(
      id: 'f3',
      inspectionId: 'insp-101',
      category: 'Brakes & Suspension',
      itemName: 'Rotors',
      condition: FindingCondition.fair,
      severity: SeverityLevel.medium,
      notes: 'Surface heat scoring',
      recommendedAction: 'Skim rotors',
      createdAt: DateTime.now(),
    ),
  ];

  Widget buildScreen(
    FakeAdminReviewRepository repo, {
    VoidCallback? onCreateEstimate,
    IServiceTemplateRepository? templateRepository,
  }) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminInspectionReviewScreen(
          serviceOrderId: 'so-101',
          inspectionId: 'insp-101',
          repository: repo,
          templateRepository: templateRepository,
          onCreateEstimate: onCreateEstimate,
        ),
      ),
    );
  }

  group('AdminInspectionReviewScreen (UI-A08)', () {
    testWidgets('renders telemetry header, summary counters, and findings', (tester) async {
      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Header telemetry
      expect(find.text('B 9912 SPO'), findsOneWidget);
      expect(find.text('SO-2026-0143'), findsOneWidget);
      expect(find.text('2023 Honda Civic Type R (FL5)'), findsOneWidget);
      expect(find.text('Alex Pratama'), findsOneWidget);

      // Summary counters
      expect(find.text('TOTAL CHECKED'), findsOneWidget);
      expect(find.text('CRITICAL ITEMS'), findsOneWidget);
      expect(find.text('FAIR ITEMS'), findsOneWidget);
      expect(find.text('GOOD ITEMS'), findsOneWidget);

      expect(find.text('3'), findsOneWidget); // Total
      expect(find.text('1'), findsNWidgets(3)); // 1 Critical, 1 Fair, 1 Good

      // Master summary
      expect(find.text('Front pads severely worn. Rotors glazed.'), findsOneWidget);

      // Findings list
      expect(find.text('Engine Oil'), findsOneWidget);
      expect(find.text('Front Brake Pads'), findsOneWidget);
      expect(find.text('Rotors'), findsOneWidget);
      expect(find.text('Action: Replace with track/street compound pads'), findsOneWidget);
    });

    testWidgets('filters findings based on selected tab', (tester) async {
      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Tap CRITICAL filter tab
      final criticalTab = find.byKey(const Key('filter-tab-CRITICAL'));
      await tester.ensureVisible(criticalTab);
      await tester.pumpAndSettle();
      await tester.tap(criticalTab);
      await tester.pumpAndSettle();

      // Only Front Brake Pads (critical) visible
      expect(find.text('Front Brake Pads'), findsOneWidget);
      expect(find.text('Engine Oil'), findsNothing);
      expect(find.text('Rotors'), findsNothing);

      // Tap GOOD filter tab
      final goodTab = find.byKey(const Key('filter-tab-GOOD'));
      await tester.ensureVisible(goodTab);
      await tester.pumpAndSettle();
      await tester.tap(goodTab);
      await tester.pumpAndSettle();

      expect(find.text('Engine Oil'), findsOneWidget);
      expect(find.text('Front Brake Pads'), findsNothing);
    });

    testWidgets('triggers create estimate action when button is pressed', (tester) async {
      bool createEstimateCalled = false;
      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(buildScreen(
        repo,
        onCreateEstimate: () => createEstimateCalled = true,
      ));
      await tester.pumpAndSettle();

      final estimateBtn = find.byKey(const Key('create-estimate-button'));
      await tester.ensureVisible(estimateBtn);
      await tester.tap(estimateBtn);
      await tester.pumpAndSettle();

      expect(createEstimateCalled, isTrue);
    });

    testWidgets('displays additional mid-repair findings and assigns additional inspection', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1024);
      addTearDown(tester.view.resetPhysicalSize);

      String? capturedOrderId;
      String? capturedMechanicId;
      String? capturedNotes;

      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: repo,
              initialAdditionalFindings: const [
                {
                  'id': 'af-1',
                  'service_order_id': 'so-101',
                  'title': 'Cracked Rear Subframe Bushing',
                  'description': 'Visible rubber tear detected while torquing lower arm.',
                  'severity': 'high',
                  'status': 'reported',
                  'reporter_name': 'Charles Leclerc',
                },
              ],
              initialMechanics: const [
                {'id': 'mech-sergio', 'full_name': 'Sergio Perez', 'phone_number': '+62811111111'},
              ],
              onAssignAdditionalInspectionOverride: (orderId, mechId, notes) async {
                capturedOrderId = orderId;
                capturedMechanicId = mechId;
                capturedNotes = notes;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ADDITIONAL MID-REPAIR FINDINGS'), findsOneWidget);
      expect(find.text('Cracked Rear Subframe Bushing'), findsOneWidget);
      expect(find.text('Reported by: Charles Leclerc'), findsOneWidget);

      final assignBtn = find.byKey(const Key('btn_assign_additional_inspection'));
      await tester.ensureVisible(assignBtn);
      await tester.tap(assignBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('input_additional_inspection_notes')),
        'Measure bushing deflection on lift',
      );
      await tester.tap(find.byKey(const Key('btn_confirm_additional_inspection')));
      await tester.pumpAndSettle();

      expect(capturedOrderId, 'so-101');
      expect(capturedMechanicId, 'mech-sergio');
      expect(capturedNotes, 'Measure bushing deflection on lift');
    });

    testWidgets('creates supplementary estimate with integer cents from additional findings and renders at 375px', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(375, 812);
      addTearDown(tester.view.resetPhysicalSize);

      String? capturedOrderId;
      List<Map<String, dynamic>>? capturedItems;

      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: repo,
              initialAdditionalFindings: const [
                {
                  'id': 'af-2',
                  'service_order_id': 'so-101',
                  'title': 'Control Arm Bushing Kit',
                  'description': 'Replace cracked rear bushing pair',
                  'severity': 'urgent',
                  'status': 'reported',
                  'reporter_name': 'Sergio Perez',
                },
              ],
              onCreateSupplementaryEstimateOverride: ({
                required serviceOrderId,
                required items,
                required taxPercent,
                notes,
              }) async {
                capturedOrderId = serviceOrderId;
                capturedItems = items;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);

      final suppBtn = find.byKey(const Key('btn_create_supplementary_estimate'));
      await tester.ensureVisible(suppBtn);
      await tester.tap(suppBtn);
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('supplementary_item_qty_0')), '2');
      await tester.enterText(find.byKey(const Key('supplementary_item_price_0')), '250000');
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_publish_supplementary_estimate')));
      await tester.pumpAndSettle();

      expect(capturedOrderId, 'so-101');
      expect(capturedItems, isNotNull);
      expect(capturedItems!.length, 1);
      expect(capturedItems!.first['unit_price_cents'], 25000000);
      expect(capturedItems!.first['total_price_cents'], 50000000);
    });

    testWidgets(
        'hides create-estimate-button and shows lock banner when active non-supplementary estimate exists or order is in_progress',
        (tester) async {
      final repoPending = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: repoPending,
              initialPrimaryEstimates: const [
                {
                  'id': 'est-sent-1',
                  'service_order_id': 'so-101',
                  'status': 'sent',
                  'revision_number': 1,
                  'is_supplementary': false,
                },
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('create-estimate-button')), findsNothing);
      expect(find.byKey(const Key('banner_estimate_locked')), findsOneWidget);
      expect(find.byKey(const Key('btn_view_locked_estimate')), findsOneWidget);
      expect(
        find.byKey(const Key('btn_open_workshop_floor_from_review')),
        findsOneWidget,
      );

      // Order already in_progress also locks create-estimate-button
      const inProgressTelemetry = ServiceOrderTelemetry(
        orderId: 'so-102',
        orderNumber: 'SO-2026-0144',
        customerName: 'Alex Pratama',
        customerPhone: '+62 812-9988-7766',
        licensePlate: 'B 9912 SPO',
        make: 'Honda',
        model: 'Civic Type R (FL5)',
        year: 2023,
        odometer: 14250,
        customerComplaint: 'Brake judder at high speeds',
        assignedBay: 'Bay 02',
        status: 'in_progress',
      );
      final repoInProgress = FakeAdminReviewRepository(
        telemetry: inProgressTelemetry,
        inspection: testInspection.copyWith(serviceOrderId: 'so-102'),
        findings: testFindings,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              key: const ValueKey('review_in_progress'),
              serviceOrderId: 'so-102',
              inspectionId: 'insp-101',
              repository: repoInProgress,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('create-estimate-button')), findsNothing);
      expect(find.byKey(const Key('banner_estimate_locked')), findsOneWidget);

      // Rejected / supplementary estimates do NOT block creating a primary estimate
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              key: const ValueKey('review_rejected_supp'),
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: repoPending,
              initialPrimaryEstimates: const [
                {
                  'id': 'est-rej-1',
                  'service_order_id': 'so-101',
                  'status': 'rejected',
                  'revision_number': 1,
                  'is_supplementary': false,
                },
                {
                  'id': 'est-supp-1',
                  'service_order_id': 'so-101',
                  'status': 'sent',
                  'revision_number': 2,
                  'is_supplementary': true,
                },
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('create-estimate-button')), findsOneWidget);
      expect(find.byKey(const Key('banner_estimate_locked')), findsNothing);
    });

    testWidgets(
        'allows assigning mechanic on active unassigned inspection and hides button when completed',
        (tester) async {
      String? capturedInspectionId;
      String? capturedMechanicId;

      final unassignedInspection = InspectionModel(
        id: 'insp-unassigned',
        serviceOrderId: 'so-101',
        mechanicId: null,
        status: InspectionStatus.assigned,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 1),
      );

      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: unassignedInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              serviceOrderId: 'so-101',
              inspectionId: 'insp-unassigned',
              repository: repo,
              initialMechanics: const [
                {'id': 'mech-sergio', 'full_name': 'Sergio Perez'},
                {'id': 'mech-max', 'full_name': 'Max Verstappen'},
              ],
              onAssignInspectionMechanicOverride: (inspId, mechId) async {
                capturedInspectionId = inspId;
                capturedMechanicId = mechId;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Inspector: Unassigned'), findsOneWidget);
      final assignBtn = find.byKey(const Key('btn_assign_inspection_mechanic'));
      expect(assignBtn, findsOneWidget);
      await tester.ensureVisible(assignBtn);
      await tester.tap(assignBtn);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_confirm_inspection_mechanic')));
      await tester.pumpAndSettle();

      expect(capturedInspectionId, 'insp-unassigned');
      expect(capturedMechanicId, 'mech-sergio');
      expect(find.text('Inspector: Sergio Perez'), findsOneWidget);

      // Completed inspection hides ASSIGN MECHANIC
      final completedRepo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              key: const ValueKey('review_completed'),
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: completedRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('btn_assign_inspection_mechanic')),
        findsNothing,
      );
    });

    testWidgets(
        'updates additional finding status via MARK REVIEWED, DISMISS, and supplementary estimate linkage',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(375, 812);
      addTearDown(tester.view.resetPhysicalSize);

      final statusUpdates = <(String, String)>[];
      final repo = FakeAdminReviewRepository(
        telemetry: testTelemetry,
        inspection: testInspection,
        findings: testFindings,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminInspectionReviewScreen(
              serviceOrderId: 'so-101',
              inspectionId: 'insp-101',
              repository: repo,
              initialAdditionalFindings: const [
                {
                  'id': 'af-10',
                  'service_order_id': 'so-101',
                  'title': 'Leaking Steering Rack Boot',
                  'description': 'Fluid weeping at left inner tie rod boot.',
                  'severity': 'high',
                  'status': 'reported',
                  'reporter_name': 'Charles Leclerc',
                },
                {
                  'id': 'af-11',
                  'service_order_id': 'so-101',
                  'title': 'Worn Sway Bar End Link',
                  'description': 'Play detected in rear right link.',
                  'severity': 'medium',
                  'status': 'reported',
                  'reporter_name': 'Sergio Perez',
                },
              ],
              onUpdateAdditionalFindingStatusOverride:
                  (findingId, status) async {
                statusUpdates.add((findingId, status));
              },
              onCreateSupplementaryEstimateOverride: ({
                required serviceOrderId,
                required items,
                required taxPercent,
                notes,
              }) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(find.byKey(const Key('badge_finding_status_af-10')), findsOneWidget);
      expect(find.text('REPORTED'), findsNWidgets(2));

      final markReviewedBtn =
          find.byKey(const Key('btn_mark_reviewed_finding_af-10'));
      await tester.ensureVisible(markReviewedBtn);
      await tester.tap(markReviewedBtn);
      await tester.pumpAndSettle();

      expect(statusUpdates, contains(('af-10', 'reviewed')));
      expect(find.text('REVIEWED'), findsOneWidget);
      expect(
        find.byKey(const Key('btn_mark_reviewed_finding_af-10')),
        findsNothing,
      );

      final dismissBtn = find.byKey(const Key('btn_dismiss_finding_af-11'));
      await tester.ensureVisible(dismissBtn);
      await tester.tap(dismissBtn);
      await tester.pumpAndSettle();

      expect(statusUpdates, contains(('af-11', 'dismissed')));
      expect(find.text('DISMISSED'), findsOneWidget);
      expect(find.byKey(const Key('btn_dismiss_finding_af-11')), findsNothing);

      final suppCardBtn =
          find.byKey(const Key('btn_supplementary_estimate_finding_af-10'));
      await tester.ensureVisible(suppCardBtn);
      await tester.tap(suppCardBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('supplementary_item_price_0')),
        '350000',
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('btn_publish_supplementary_estimate')),
      );
      await tester.pumpAndSettle();

      expect(statusUpdates, contains(('af-10', 'estimated')));
      expect(find.text('ESTIMATED'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AdminInspectionReviewScreen (M10 Template Scope & Edit)', () {
    testWidgets(
      'displays template scope badge and updates checklist scope on in_progress inspection',
      (tester) async {
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.physicalSize = const Size(1280, 1000);
        addTearDown(tester.view.resetPhysicalSize);

        final inProgressInspection = testInspection.copyWith(
          status: InspectionStatus.inProgress,
          templateId: 'tpl-oil',
          templateName: 'Oil Change Service',
          checklistSchema: const [
            InspectionCheckItem(
              category: 'Oil & Engine',
              itemName: 'Engine Oil Level',
            ),
          ],
        );

        final repo = FakeAdminReviewRepository(
          telemetry: testTelemetry,
          inspection: inProgressInspection,
          findings: testFindings,
        );

        await tester.pumpWidget(buildScreen(repo));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_inspection_template_scope')),
          findsOneWidget,
        );
        expect(find.textContaining('OIL CHANGE SERVICE'), findsOneWidget);
        expect(find.textContaining('1 CHECKS'), findsOneWidget);

        final editScopeBtn = find.byKey(
          const Key('btn_edit_inspection_checklist_scope'),
        );
        expect(editScopeBtn, findsOneWidget);
        await tester.ensureVisible(editScopeBtn);
        await tester.tap(editScopeBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('input_scope_template_name')),
          'Extended Oil Scope',
        );
        await tester.tap(find.byKey(const Key('btn_add_scope_check')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('scope_check_category_1')),
          'Oil & Engine',
        );
        await tester.enterText(
          find.byKey(const Key('scope_check_name_1')),
          'Drain Plug Washer',
        );
        await tester.tap(find.byKey(const Key('btn_save_checklist_scope')));
        await tester.pumpAndSettle();

        expect(repo.updateChecklistSchemaCalls, 1);
        expect(repo.lastSavedTemplateName, 'Extended Oil Scope');
        expect(repo.lastSavedChecklistSchema?.length, 2);
        expect(find.textContaining('EXTENDED OIL SCOPE'), findsOneWidget);
        expect(find.textContaining('2 CHECKS'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'hides checklist scope editor button once inspection is completed',
      (tester) async {
        final completedInspection = testInspection.copyWith(
          status: InspectionStatus.completed,
          templateId: 'tpl-brake',
          templateName: 'Brake Service Inspection',
          checklistSchema: const [
            InspectionCheckItem(
              category: 'Brakes & Suspension',
              itemName: 'Front Brake Pads',
            ),
            InspectionCheckItem(
              category: 'Brakes & Suspension',
              itemName: 'Brake Fluid',
            ),
          ],
        );

        final repo = FakeAdminReviewRepository(
          telemetry: testTelemetry,
          inspection: completedInspection,
          findings: testFindings,
        );

        await tester.pumpWidget(buildScreen(repo));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_inspection_template_scope')),
          findsOneWidget,
        );
        expect(find.textContaining('BRAKE SERVICE INSPECTION'), findsOneWidget);
        expect(
          find.byKey(const Key('btn_edit_inspection_checklist_scope')),
          findsNothing,
        );
      },
    );
  });
}
