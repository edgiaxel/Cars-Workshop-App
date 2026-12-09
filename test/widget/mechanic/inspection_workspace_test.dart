import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/auth/domain/user_profile.dart';
import 'package:pitmate/features/auth/domain/user_role.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inspections/data/models/inspection_finding_model.dart';
import 'package:pitmate/features/inspections/data/models/inspection_model.dart';
import 'package:pitmate/features/inspections/data/models/service_order_telemetry.dart';
import 'package:pitmate/features/inspections/data/repositories/inspection_repository.dart';
import 'package:pitmate/features/mechanic/presentation/inspection_workspace_screen.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class FakeAuthNotifier extends AuthNotifier {
  FakeAuthNotifier(this._state);
  final AuthState _state;

  @override
  AuthState build() => _state;
}

class FakeInspectionRepository implements IInspectionRepository {
  FakeInspectionRepository({
    this.initialTelemetry,
    this.initialInspection,
    List<InspectionFinding>? initialFindings,
    List<Map<String, dynamic>>? inspectionsList,
    Map<String, InspectionModel>? inspectionsById,
    Map<String, ServiceOrderTelemetry>? telemetriesByOrderId,
  })  : findings = initialFindings ?? [],
        inspectionsList = inspectionsList ?? [],
        inspectionsById = inspectionsById ?? {},
        telemetriesByOrderId = telemetriesByOrderId ?? {};

  final ServiceOrderTelemetry? initialTelemetry;
  final InspectionModel? initialInspection;
  final List<InspectionFinding> findings;
  final List<Map<String, dynamic>> inspectionsList;
  final Map<String, InspectionModel> inspectionsById;
  final Map<String, ServiceOrderTelemetry> telemetriesByOrderId;

  String? lastSubmittedInspectionId;
  String? lastSubmittedSummary;
  bool submitCalled = false;
  int claimCalls = 0;
  String? lastClaimedInspectionId;

  Future<Result<InspectionModel>> claimInspection(String inspectionId) async {
    claimCalls++;
    lastClaimedInspectionId = inspectionId;
    final base = inspectionsById[inspectionId] ??
        initialInspection ??
        InspectionModel(
          id: inspectionId,
          serviceOrderId: 'SO-2026-0143',
          status: InspectionStatus.assigned,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
    final claimed = base.copyWith(
      mechanicId: 'mech-1',
      status: InspectionStatus.inProgress,
      startedAt: DateTime.now(),
    );
    inspectionsById[inspectionId] = claimed;
    return Result.success(claimed);
  }

  @override
  Future<Result<InspectionModel?>> fetchInspectionByOrderId(String orderId) async {
    return Result.success(initialInspection);
  }

  @override
  Future<Result<InspectionModel?>> fetchInspectionById(String inspectionId) async {
    if (inspectionsById.containsKey(inspectionId)) {
      return Result.success(inspectionsById[inspectionId]);
    }
    return Result.success(initialInspection);
  }

  @override
  Future<Result<List<InspectionFinding>>> fetchInspectionFindings(String inspectionId) async {
    return Result.success(
      findings.where((f) => f.inspectionId == inspectionId).toList(),
    );
  }

  @override
  Future<Result<InspectionFinding>> saveFinding(InspectionFinding finding) async {
    findings.removeWhere((f) => f.id == finding.id || (f.category == finding.category && f.itemName == finding.itemName));
    findings.add(finding);
    return Result.success(finding);
  }

  @override
  Future<Result<void>> deleteFinding(String findingId) async {
    findings.removeWhere((f) => f.id == findingId);
    return const Result.success(null);
  }

  @override
  Future<Result<InspectionModel>> submitInspection(
    String inspectionId,
    String summary, {
    String? mechanicId,
  }) async {
    submitCalled = true;
    lastSubmittedInspectionId = inspectionId;
    lastSubmittedSummary = summary;

    final updated = (initialInspection ??
            InspectionModel(
              id: inspectionId,
              serviceOrderId: 'SO-2026-0143',
              status: InspectionStatus.inProgress,
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            ))
        .copyWith(
      status: InspectionStatus.completed,
      summary: summary,
      completedAt: DateTime.now(),
    );

    return Result.success(updated);
  }

  @override
  Future<Result<InspectionModel>> createOrGetInspection(
    String serviceOrderId, {
    String? mechanicId,
  }) async {
    final existing = initialInspection ??
        InspectionModel(
          id: 'insp-session-123',
          serviceOrderId: serviceOrderId,
          mechanicId: mechanicId ?? 'mech-1',
          status: InspectionStatus.inProgress,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
    return Result.success(existing);
  }

  @override
  Future<Result<ServiceOrderTelemetry?>> fetchOrderTelemetry(String orderId) async {
    if (telemetriesByOrderId.containsKey(orderId)) {
      return Result.success(telemetriesByOrderId[orderId]);
    }
    final telemetry = initialTelemetry ??
        const ServiceOrderTelemetry(
          orderId: 'SO-2026-0143',
          orderNumber: 'SO-2026-0143',
          customerName: 'Alex Pratama',
          customerPhone: '+62 812-9988-7766',
          licensePlate: 'B 9912 SPO',
          make: 'Honda',
          model: 'Civic Type R (FL5)',
          year: 2023,
          odometer: 14250,
          customerComplaint:
              'Brake judder at high speeds, spongy pedal feel on deceleration',
          assignedBay: 'Bay 02 • Hoist B',
          fuelLevel: '75%',
          status: 'inspection_pending',
        );
    return Result.success(telemetry);
  }

  @override
  Future<Result<List<Map<String, dynamic>>>> fetchInspectionsList() async {
    return Result.success(inspectionsList);
  }

  @override
  Future<Result<InspectionModel>> updateChecklistSchema({
    required String inspectionId,
    required List<InspectionCheckItem> checklistSchema,
    String? templateId,
    String? templateName,
  }) async {
    final base = inspectionsById[inspectionId] ??
        initialInspection ??
        InspectionModel(
          id: inspectionId,
          serviceOrderId: 'SO-2026-0143',
          status: InspectionStatus.inProgress,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        );
    final updated = base.copyWith(
      checklistSchema: checklistSchema,
      templateId: templateId,
      templateName: templateName,
    );
    inspectionsById[inspectionId] = updated;
    return Result.success(updated);
  }
}

void main() {
  Widget buildScreen(
    FakeInspectionRepository repo, {
    String? serviceOrderId = 'SO-2026-0143',
    String? inspectionId,
    String? mechanicIdOverride = 'mech-1',
    AuthState? authState,
  }) {
    return ProviderScope(
      overrides: [
        if (authState != null)
          authNotifierProvider.overrideWith(() => FakeAuthNotifier(authState)),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: InspectionWorkspaceScreen(
          serviceOrderId: serviceOrderId,
          inspectionId: inspectionId,
          repository: repo,
          mechanicIdOverride: mechanicIdOverride,
          onClaimInspection: repo.claimInspection,
        ),
      ),
    );
  }

  group('InspectionWorkspaceScreen (UI-M03)', () {
    testWidgets('renders vehicle telemetry header and checklist categories', (tester) async {
      final repo = FakeInspectionRepository();
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Telemetry header
      expect(find.text('B 9912 SPO'), findsOneWidget);
      expect(find.text('2023 Honda Civic Type R (FL5)'), findsOneWidget);
      expect(find.text('14,250 KM'), findsOneWidget);
      expect(find.text('Alex Pratama'), findsOneWidget);
      expect(
        find.text('Brake judder at high speeds, spongy pedal feel on deceleration'),
        findsOneWidget,
      );

      // Categories
      expect(find.text('POWERTRAIN'), findsOneWidget);
      expect(find.text('BRAKES & SUSPENSION'), findsOneWidget);
      expect(find.text('ELECTRICAL & BATTERY'), findsOneWidget);
      expect(find.text('FLUIDS & FILTERS'), findsOneWidget);
      expect(find.text('TIRES & CHASSIS'), findsOneWidget);

      // First category items (Powertrain)
      expect(find.text('Engine Oil'), findsOneWidget);
      expect(find.text('Transmission'), findsOneWidget);
      expect(find.text('Coolant'), findsOneWidget);
      expect(find.text('Spark Plugs'), findsOneWidget);
    });

    testWidgets('condition and severity toggles update item diagnostic state', (tester) async {
      final repo = FakeInspectionRepository();
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Tap Critical condition on Engine Oil
      final criticalBtn = find.byKey(const Key('condition-Engine Oil-Critical'));
      await tester.ensureVisible(criticalBtn);
      await tester.tap(criticalBtn);
      await tester.pumpAndSettle();

      // Severity buttons appear when condition != good
      expect(find.byKey(const Key('severity-Engine Oil-Urgent')), findsOneWidget);
      await tester.tap(find.byKey(const Key('severity-Engine Oil-Urgent')));
      await tester.pumpAndSettle();

      // Enter notes
      final notesField = find.byKey(const Key('notes-input-Engine Oil'));
      await tester.ensureVisible(notesField);
      await tester.enterText(notesField, 'Oil level below minimum dipstick marker.');
      await tester.pumpAndSettle();

      expect(find.text('Oil level below minimum dipstick marker.'), findsOneWidget);
    });

    testWidgets('enforces completeness check and blocks submit when categories untouched', (tester) async {
      final repo = FakeInspectionRepository();
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Verify updated primary CTA label and key
      expect(find.text('FINISH & SUBMIT INSPECTION'), findsOneWidget);
      final submitBtn = find.byKey(const Key('btn_submit_inspection'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Snack bar with error appears
      expect(find.textContaining('Cannot submit: Untouched categories'), findsOneWidget);
      expect(repo.submitCalled, isFalse);
    });

    testWidgets('submits inspection when all 5 categories are evaluated', (tester) async {
      final repo = FakeInspectionRepository();
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      // Mark all good in each of the 5 categories
      const categories = [
        'Powertrain',
        'Brakes & Suspension',
        'Electrical & Battery',
        'Fluids & Filters',
        'Tires & Chassis',
      ];

      for (final cat in categories) {
        // Switch tab
        final tab = find.byKey(Key('category-tab-$cat'));
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();

        // Mark all good
        final markAll = find.byKey(Key('mark-all-good-$cat'));
        await tester.ensureVisible(markAll);
        await tester.tap(markAll);
        await tester.pumpAndSettle();
      }

      // Enter inspection summary
      final summaryField = find.byKey(const Key('inspection-summary-input'));
      await tester.ensureVisible(summaryField);
      await tester.enterText(
        summaryField,
        'Vehicle passed full engineering multi-point inspection. Ready for estimate.',
      );
      await tester.pumpAndSettle();

      // Submit
      final submitBtn = find.byKey(const Key('btn_submit_inspection'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      // Verify submit was invoked on repo, SnackBar shown, and completed state card rendered
      expect(repo.submitCalled, isTrue);
      expect(find.text('Inspection submitted for Admin review'), findsOneWidget);
      expect(find.byKey(const Key('card_inspection_completed')), findsOneWidget);
      expect(find.text('INSPECTION SUBMITTED'), findsOneWidget);
    });

    testWidgets('MARK ALL 5 CATEGORIES GOOD baselines all categories in one tap', (tester) async {
      final repo = FakeInspectionRepository();
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      final markAll5 = find.byKey(const Key('btn_mark_all_good'));
      expect(find.text('MARK ALL 5 CATEGORIES GOOD'), findsOneWidget);
      expect(tester.getSize(markAll5).height, greaterThanOrEqualTo(44));
      await tester.ensureVisible(markAll5);
      await tester.tap(markAll5);
      await tester.pumpAndSettle();

      // All 17 items across 5 categories evaluated
      expect(find.text('17/17 CHECKED'), findsOneWidget);

      final submitBtn = find.byKey(const Key('btn_submit_inspection'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pumpAndSettle();

      expect(repo.submitCalled, isTrue);
      expect(find.text('Inspection submitted for Admin review'), findsOneWidget);
      expect(find.byKey(const Key('card_inspection_completed')), findsOneWidget);
    });

    testWidgets('renders inspection selector for multiple inspections on 375px mobile', (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final inspFollowUp = InspectionModel(
        id: 'insp-followup-2',
        serviceOrderId: 'so-2',
        mechanicId: 'mech-1',
        status: InspectionStatus.assigned,
        summary: 'Re-check rear axle noise after test drive',
        createdAt: DateTime(2026, 12, 1, 10, 0),
        updatedAt: DateTime(2026, 12, 1, 10, 0),
      );
      final inspCompleted = InspectionModel(
        id: 'insp-done-1',
        serviceOrderId: 'so-1',
        mechanicId: 'mech-1',
        status: InspectionStatus.completed,
        summary: 'Initial brake inspection completed',
        createdAt: DateTime(2026, 11, 30, 9, 0),
        updatedAt: DateTime(2026, 11, 30, 10, 0),
      );

      final repo = FakeInspectionRepository(
        inspectionsList: [
          {
            'id': 'insp-followup-2',
            'service_order_id': 'so-2',
            'mechanic_id': 'mech-1',
            'status': 'assigned',
            'summary': 'Re-check rear axle noise after test drive',
            'created_at': '2026-12-01T10:00:00Z',
            'service_orders': {
              'order_number': 'SO-202612-0002',
              'customer_complaint': 'Rear humming noise',
              'vehicles': {'license_plate': 'B 7777 PIT', 'model': 'GR Yaris'},
            },
          },
          {
            'id': 'insp-done-1',
            'service_order_id': 'so-1',
            'mechanic_id': 'mech-1',
            'status': 'completed',
            'summary': 'Initial brake inspection completed',
            'created_at': '2026-11-30T09:00:00Z',
            'service_orders': {
              'order_number': 'SO-202611-0001',
              'customer_complaint': 'Brake check',
              'vehicles': {'license_plate': 'B 9912 SPO', 'model': 'Civic Type R'},
            },
          },
        ],
        inspectionsById: {
          'insp-followup-2': inspFollowUp,
          'insp-done-1': inspCompleted,
        },
        telemetriesByOrderId: {
          'so-2': const ServiceOrderTelemetry(
            orderId: 'so-2',
            orderNumber: 'SO-202612-0002',
            customerName: 'Budi Santoso',
            customerPhone: '+62 811-1111-2222',
            licensePlate: 'B 7777 PIT',
            make: 'Toyota',
            model: 'GR Yaris',
            year: 2024,
            odometer: 8500,
            customerComplaint: 'Rear humming noise above 80 km/h',
            assignedBay: 'Bay 03',
          ),
          'so-1': const ServiceOrderTelemetry(
            orderId: 'so-1',
            orderNumber: 'SO-202611-0001',
            customerName: 'Alex Pratama',
            customerPhone: '+62 812-9988-7766',
            licensePlate: 'B 9912 SPO',
            make: 'Honda',
            model: 'Civic Type R',
            year: 2023,
            odometer: 14250,
            customerComplaint: 'Brake check',
            assignedBay: 'Bay 02',
          ),
        },
      );

      await tester.pumpWidget(
        buildScreen(repo, serviceOrderId: null, inspectionId: null),
      );
      await tester.pumpAndSettle();

      // Selector renders and active follow-up inspection is selected with Admin note banner
      expect(find.byKey(const Key('card_inspection_selector')), findsOneWidget);
      expect(find.byKey(const Key('banner_inspection_note')), findsOneWidget);
      expect(find.text('Re-check rear axle noise after test drive'), findsOneWidget);
      expect(find.text('B 7777 PIT'), findsOneWidget);

      // Switch to completed inspection via dropdown
      await tester.tap(find.byKey(const Key('dropdown_inspection_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('SO-202611-0001 (B 9912 SPO)').last);
      await tester.pumpAndSettle();

      expect(find.text('B 9912 SPO'), findsOneWidget);
      expect(find.byKey(const Key('card_inspection_completed')), findsOneWidget);
      expect(find.text('Initial brake inspection completed'), findsOneWidget);
    });
  });

  group('InspectionWorkspaceScreen M9 Lifecycle Guards', () {
    testWidgets(
      'unassigned inspection locks checklist and submit until CLAIM & START INSPECTION is clicked',
      (tester) async {
        final unassignedInsp = InspectionModel(
          id: 'insp-unassigned-1',
          serviceOrderId: 'SO-2026-0143',
          mechanicId: null,
          status: InspectionStatus.assigned,
          createdAt: DateTime(2026, 12, 1, 9, 0),
          updatedAt: DateTime(2026, 12, 1, 9, 0),
        );
        final repo = FakeInspectionRepository(
          initialInspection: unassignedInsp,
          inspectionsById: {'insp-unassigned-1': unassignedInsp},
        );

        await tester.pumpWidget(
          buildScreen(repo, inspectionId: 'insp-unassigned-1'),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('banner_claim_inspection')), findsOneWidget);
        final claimBtn = find.byKey(const Key('btn_claim_inspection'));
        expect(claimBtn, findsOneWidget);
        expect(find.text('CLAIM & START INSPECTION'), findsOneWidget);
        expect(tester.getSize(claimBtn).height, greaterThanOrEqualTo(44));

        // Checklist controls and submit button are locked before claim
        final submitBtn = tester.widget<ElevatedButton>(
          find.byKey(const Key('btn_submit_inspection')),
        );
        expect(submitBtn.onPressed, isNull);
        final markAllBtn = tester.widget<OutlinedButton>(
          find.byKey(const Key('btn_mark_all_good')),
        );
        expect(markAllBtn.onPressed, isNull);
        final notesField = tester.widget<TextFormField>(
          find.byKey(const Key('notes-input-Engine Oil')),
        );
        expect(notesField.enabled, isFalse);

        // Tapping condition button before claim has no effect
        await tester.ensureVisible(
          find.byKey(const Key('condition-Engine Oil-Critical')),
        );
        await tester.tap(find.byKey(const Key('condition-Engine Oil-Critical')));
        await tester.pumpAndSettle();
        expect(find.text('0/17 CHECKED'), findsWidgets);
        expect(find.text('1/17 CHECKED'), findsNothing);

        // Claim the inspection
        await tester.ensureVisible(claimBtn);
        await tester.tap(claimBtn);
        await tester.pumpAndSettle();

        expect(repo.claimCalls, 1);
        expect(repo.lastClaimedInspectionId, 'insp-unassigned-1');
        expect(find.byKey(const Key('banner_claim_inspection')), findsNothing);
        expect(
          find.text('Inspection claimed. Diagnostic checklist unlocked.'),
          findsOneWidget,
        );

        // Now checklist and submit are unlocked
        final markAllAfter = find.byKey(const Key('btn_mark_all_good'));
        await tester.ensureVisible(markAllAfter);
        await tester.tap(markAllAfter);
        await tester.pumpAndSettle();
        expect(find.text('17/17 CHECKED'), findsWidgets);

        final submitAfter = tester.widget<ElevatedButton>(
          find.byKey(const Key('btn_submit_inspection')),
        );
        expect(submitAfter.onPressed, isNotNull);
      },
    );

    testWidgets(
      'inspection assigned to a different mechanic renders read-only lock banner for non-admin mechanic',
      (tester) async {
        final otherInsp = InspectionModel(
          id: 'insp-other-1',
          serviceOrderId: 'SO-2026-0143',
          mechanicId: 'mech-other',
          status: InspectionStatus.inProgress,
          createdAt: DateTime(2026, 12, 1, 9, 0),
          updatedAt: DateTime(2026, 12, 1, 9, 0),
        );
        final repo = FakeInspectionRepository(
          initialInspection: otherInsp,
          inspectionsById: {'insp-other-1': otherInsp},
        );

        await tester.pumpWidget(
          buildScreen(
            repo,
            inspectionId: 'insp-other-1',
            mechanicIdOverride: 'mech-1',
            authState: const AuthAuthenticated(
              UserProfile(
                id: 'mech-1',
                role: UserRole.mechanic,
                fullName: 'Mechanic One',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('banner_inspection_locked_other')),
          findsOneWidget,
        );
        expect(
          find.text('READ-ONLY: ASSIGNED TO ANOTHER MECHANIC'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('btn_submit_inspection')), findsNothing);
        final notesField = tester.widget<TextFormField>(
          find.byKey(const Key('notes-input-Engine Oil')),
        );
        expect(notesField.enabled, isFalse);
      },
    );

    testWidgets(
      'completed or reviewed inspection renders banner_inspection_submitted with BACK TO MY QUEUE, locks findings, and hides SUBMIT INSPECTION',
      (tester) async {
        final reviewedInsp = InspectionModel(
          id: 'insp-reviewed-1',
          serviceOrderId: 'SO-2026-0143',
          mechanicId: 'mech-1',
          status: InspectionStatus.reviewed,
          summary: 'Reviewed by advisor and locked.',
          createdAt: DateTime(2026, 12, 1, 9, 0),
          updatedAt: DateTime(2026, 12, 1, 10, 0),
        );
        final repo = FakeInspectionRepository(
          initialInspection: reviewedInsp,
          inspectionsById: {'insp-reviewed-1': reviewedInsp},
          initialFindings: [
            InspectionFinding(
              id: 'find-1',
              inspectionId: 'insp-reviewed-1',
              category: 'Powertrain',
              itemName: 'Engine Oil',
              condition: FindingCondition.good,
              severity: SeverityLevel.low,
              notes: 'Clean oil level OK',
              createdAt: DateTime(2026, 12, 1, 9, 30),
            ),
          ],
        );

        await tester.pumpWidget(
          buildScreen(repo, inspectionId: 'insp-reviewed-1'),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('banner_inspection_submitted')),
          findsOneWidget,
        );
        final backBtn = find.byKey(const Key('btn_inspection_back_to_queue'));
        expect(backBtn, findsOneWidget);
        expect(find.text('BACK TO MY QUEUE'), findsOneWidget);
        expect(tester.getSize(backBtn).height, greaterThanOrEqualTo(44));

        expect(find.byKey(const Key('btn_submit_inspection')), findsNothing);
        expect(find.byKey(const Key('btn_mark_all_good')), findsNothing);
        expect(find.byKey(const Key('mark-all-good-Powertrain')), findsNothing);

        final notesField = tester.widget<TextFormField>(
          find.byKey(const Key('notes-input-Engine Oil')),
        );
        expect(notesField.enabled, isFalse);
      },
    );
  });
}
