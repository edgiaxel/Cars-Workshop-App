import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';
import 'package:pitmate/features/mechanic/presentation/operation_workspace_screen.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';

class FakeServiceOperationsRepository extends ServiceOperationsRepository {
  FakeServiceOperationsRepository(this._task);

  ServiceOrderTaskModel _task;
  final List<AdditionalFindingModel> _findings = [];
  int fetchTasksCalls = 0;

  @override
  Future<List<ServiceOrderTaskModel>> fetchTasksForMechanic(String mechanicId) async {
    fetchTasksCalls++;
    return [_task];
  }

  @override
  Future<ServiceOrderTaskModel?> fetchTaskById(String taskId) async {
    if (_task.id == taskId) return _task;
    return null;
  }

  @override
  Future<ServiceOrderTaskModel> startTask({
    required String taskId,
    String? mechanicId,
  }) async {
    _task = _task.copyWith(
      status: TaskStatus.inProgress,
      startedAt: DateTime(2026, 12, 1, 9, 0),
    );
    // Simulate plain RPC return row that lacks joined task_checklists!
    return ServiceOrderTaskModel(
      id: _task.id,
      serviceOrderId: _task.serviceOrderId,
      title: _task.title,
      status: TaskStatus.inProgress,
      createdAt: _task.createdAt,
      updatedAt: DateTime(2026, 12, 1, 9, 0),
    );
  }

  @override
  Future<ServiceOrderTaskModel> pauseTask({
    required String taskId,
    required String reason,
  }) async {
    _task = _task.copyWith(
      status: TaskStatus.paused,
      pauseReason: reason,
    );
    return ServiceOrderTaskModel(
      id: _task.id,
      serviceOrderId: _task.serviceOrderId,
      title: _task.title,
      status: TaskStatus.paused,
      pauseReason: reason,
      createdAt: _task.createdAt,
      updatedAt: DateTime(2026, 12, 1, 9, 15),
    );
  }

  @override
  Future<ServiceOrderTaskModel> resumeTask(String taskId) async {
    _task = _task.copyWith(
      status: TaskStatus.inProgress,
      pauseReason: null,
    );
    return ServiceOrderTaskModel(
      id: _task.id,
      serviceOrderId: _task.serviceOrderId,
      title: _task.title,
      status: TaskStatus.inProgress,
      createdAt: _task.createdAt,
      updatedAt: DateTime(2026, 12, 1, 9, 30),
    );
  }

  @override
  Future<ServiceOrderTaskModel> completeTask(String taskId) async {
    _task = _task.copyWith(
      status: TaskStatus.completed,
      completedAt: DateTime(2026, 12, 1, 10, 0),
    );
    return ServiceOrderTaskModel(
      id: _task.id,
      serviceOrderId: _task.serviceOrderId,
      title: _task.title,
      status: TaskStatus.completed,
      createdAt: _task.createdAt,
      updatedAt: DateTime(2026, 12, 1, 10, 0),
    );
  }

  @override
  Future<void> toggleChecklist({
    required String checklistId,
    required bool isCompleted,
    String? mechanicId,
  }) async {
    final updated = _task.checklists
        .map((c) => c.id == checklistId ? c.copyWith(isCompleted: isCompleted) : c)
        .toList();
    _task = _task.copyWith(checklists: updated);
  }

  @override
  Future<void> reportFinding({
    required String serviceOrderId,
    String? taskId,
    required String title,
    required String description,
    String severity = 'medium',
  }) async {
    _findings.insert(
      0,
      AdditionalFindingModel(
        id: 'find-${_findings.length + 1}',
        serviceOrderId: serviceOrderId,
        taskId: taskId,
        reportedBy: 'mech-1',
        title: title,
        description: description,
        severity: severity,
        createdAt: DateTime(2026, 12, 1, 9, 45),
      ),
    );
  }

  @override
  Future<List<AdditionalFindingModel>> fetchAdditionalFindings({
    required String serviceOrderId,
    String? taskId,
  }) async {
    return List.unmodifiable(_findings);
  }
}

class FakePartOperationsRepository extends PartOperationsRepository {
  FakePartOperationsRepository({
    this.requests = const [],
    this.consumptions = const [],
  });

  final List<PartRequestModel> requests;
  final List<ServiceTaskPartConsumptionModel> consumptions;

  @override
  Future<List<PartRequestModel>> fetchRequests({
    String? serviceOrderId,
    String? status,
  }) async {
    return requests;
  }

  @override
  Future<List<ServiceTaskPartConsumptionModel>> fetchTaskConsumptions(
    String taskId,
  ) async {
    return consumptions;
  }
}

void main() {
  ServiceOrderTaskModel buildInitialTask() {
    return ServiceOrderTaskModel(
      id: 'task-1',
      serviceOrderId: 'so-1',
      title: 'Front Brake Pad & Rotor Service',
      description: 'Replace front brake pads and verify rotor runout.',
      estimatedDurationMinutes: 60,
      priority: TaskPriority.high,
      status: TaskStatus.assigned,
      orderNumber: 'SO-202612-0001',
      vehiclePlate: 'B 9912 SPO',
      vehicleModel: 'Civic Type R',
      checklists: const [
        TaskChecklistModel(
          id: 'chk-1',
          taskId: 'task-1',
          itemDescription: 'Inspect caliper slide pins',
          isCompleted: false,
        ),
        TaskChecklistModel(
          id: 'chk-2',
          taskId: 'task-1',
          itemDescription: 'Torque wheel lug nuts to 108 Nm',
          isCompleted: false,
        ),
      ],
      createdAt: DateTime(2026, 12, 1, 8, 0),
      updatedAt: DateTime(2026, 12, 1, 8, 0),
    );
  }

  Widget buildScreen(
    FakeServiceOperationsRepository opsRepo,
    FakePartOperationsRepository partRepo,
  ) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: OperationWorkspaceScreen(
          taskId: 'task-1',
          operationsRepository: opsRepo,
          partOperationsRepository: partRepo,
          mechanicIdOverride: 'mech-1',
        ),
      ),
    );
  }

  group('OperationWorkspaceScreen (M8)', () {
    testWidgets(
      'preserves checklists across start/pause/resume/complete and formats consumptions with CurrencyFormatter.formatIdr on 375px mobile',
      (tester) async {
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final opsRepo = FakeServiceOperationsRepository(buildInitialTask());
        final partRepo = FakePartOperationsRepository(
          consumptions: [
            ServiceTaskPartConsumptionModel(
              id: 'cons-1',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              quantityIssued: 2,
              quantityConsumed: 1,
              quantityReturned: 1,
              unitCostCents: 15000000,
              totalCostCents: 15000000,
              recordedBy: 'mech-1',
              createdAt: DateTime(2026, 12, 1, 8, 30),
              partSku: 'PAD-BREMBO-01',
              partName: 'Brembo Front Brake Pad Set',
              partUnit: 'set',
            ),
          ],
        );

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        // 1. Assigned state: checklist preview & start reminder visible, CurrencyFormatter used (Rp 150.000, NOT Rp 15.000.000)
        expect(find.byKey(const Key('banner_checklist_start_reminder')), findsOneWidget);
        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
        expect(find.text('Torque wheel lug nuts to 108 Nm'), findsOneWidget);
        expect(find.text(CurrencyFormatter.formatIdr(15000000)), findsOneWidget);
        expect(find.text('Rp 150.000'), findsOneWidget);
        expect(find.text('Rp 15.000.000'), findsNothing);

        // Verify button keys, labels & >=44px tap targets
        final startBtn = find.byKey(const Key('btn_start_operation'));
        final reqPartBtn = find.byKey(const Key('btn_request_part'));
        final reportFindingBtn = find.byKey(const Key('btn_report_finding'));
        expect(startBtn, findsOneWidget);
        expect(find.text('START OPERATION'), findsOneWidget);
        expect(reqPartBtn, findsOneWidget);
        expect(find.text('REQUEST PART'), findsOneWidget);
        expect(reportFindingBtn, findsOneWidget);
        expect(find.text('REPORT ADDITIONAL FINDING'), findsOneWidget);
        expect(tester.getSize(startBtn).height, greaterThanOrEqualTo(44));
        expect(tester.getSize(reqPartBtn).height, greaterThanOrEqualTo(44));
        expect(tester.getSize(reportFindingBtn).height, greaterThanOrEqualTo(44));

        // 2. Click START OPERATION -> reloads full task so checklists remain visible (not wiped!)
        await tester.ensureVisible(startBtn);
        await tester.tap(startBtn);
        await tester.pumpAndSettle();

        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
        expect(find.text('Torque wheel lug nuts to 108 Nm'), findsOneWidget);
        expect(find.byKey(const Key('banner_checklist_start_reminder')), findsNothing);
        expect(find.byKey(const Key('btn_pause_operation')), findsOneWidget);
        expect(find.text('PAUSE'), findsOneWidget);
        expect(find.byKey(const Key('btn_complete_work')), findsOneWidget);
        expect(find.text('COMPLETE WORK'), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const Key('btn_pause_operation'))).height,
          greaterThanOrEqualTo(44),
        );
        expect(
          tester.getSize(find.byKey(const Key('btn_complete_work'))).height,
          greaterThanOrEqualTo(44),
        );

        // 3. Pause and verify checklists stay intact
        await tester.ensureVisible(find.byKey(const Key('btn_pause_operation')));
        await tester.tap(find.byKey(const Key('btn_pause_operation')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('input_pause_reason')),
          'Waiting for torque wrench',
        );
        await tester.tap(find.byKey(const Key('btn_confirm_pause_dialog')));
        await tester.pumpAndSettle();

        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
        expect(find.text('Torque wheel lug nuts to 108 Nm'), findsOneWidget);
        expect(find.byKey(const Key('btn_resume_operation')), findsOneWidget);
        expect(find.text('RESUME'), findsOneWidget);
        expect(
          tester.getSize(find.byKey(const Key('btn_resume_operation'))).height,
          greaterThanOrEqualTo(44),
        );

        // 4. Resume and verify checklists stay intact
        await tester.ensureVisible(find.byKey(const Key('btn_resume_operation')));
        await tester.tap(find.byKey(const Key('btn_resume_operation')));
        await tester.pumpAndSettle();

        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
        expect(find.text('Torque wheel lug nuts to 108 Nm'), findsOneWidget);

        // 5. Tick both checklist items, then COMPLETE WORK
        for (final chkKey in const ['chk_item_chk-1', 'chk_item_chk-2']) {
          final chk = find.byKey(Key(chkKey));
          await tester.ensureVisible(chk);
          await tester.tap(chk);
          await tester.pumpAndSettle();
        }

        final completeBtn = find.byKey(const Key('btn_complete_work'));
        await tester.ensureVisible(completeBtn);
        await tester.tap(completeBtn);
        await tester.pumpAndSettle();

        // Checklists remain visible AND green QC completion banner renders
        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
        expect(find.text('Torque wheel lug nuts to 108 Nm'), findsOneWidget);
        expect(find.byKey(const Key('banner_task_completed')), findsOneWidget);
        expect(
          find.text(
            'Operation Completed! All tasks completed are automatically submitted for Quality Control once remaining order tasks finish.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'reports additional finding and reloads findings list alongside checklists',
      (tester) async {
        final opsRepo = FakeServiceOperationsRepository(buildInitialTask());
        final partRepo = FakePartOperationsRepository();

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        final findingBtn = find.byKey(const Key('btn_report_finding'));
        await tester.ensureVisible(findingBtn);
        await tester.tap(findingBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('input_finding_title')),
          'Cracked brake hose boot',
        );
        await tester.enterText(
          find.byKey(const Key('input_finding_description')),
          'Front-left flexible brake line boot is cracked and seeping.',
        );
        await tester.tap(find.byKey(const Key('btn_submit_finding_dialog')));
        await tester.pumpAndSettle();

        expect(find.text('ADDITIONAL FINDINGS (1)'), findsOneWidget);
        expect(find.text('Cracked brake hose boot'), findsOneWidget);
        expect(find.text('Inspect caliper slide pins'), findsOneWidget);
      },
    );
  });
}
