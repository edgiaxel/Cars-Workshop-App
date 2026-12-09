import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';
import 'package:pitmate/features/mechanic/presentation/operation_workspace_screen.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';

class _FakeOpNotificationsNotifier extends NotificationsNotifier {
  @override
  NotificationsState build() => const NotificationsState();

  void emitRealtimeEvent() {
    state = state.copyWith(
      realtimeEventVersion: state.realtimeEventVersion + 1,
      lastEventType: 'INSERT',
    );
  }
}

class FakeServiceOperationsRepository extends ServiceOperationsRepository {
  FakeServiceOperationsRepository(
    this._task, {
    List<TaskAssistanceRequestModel>? initialAssistance,
  }) : _assistance = List.from(initialAssistance ?? const []);

  ServiceOrderTaskModel _task;
  final List<AdditionalFindingModel> _findings = [];
  final List<TaskAssistanceRequestModel> _assistance;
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

  @override
  Future<void> requestAssistance({
    required String taskId,
    required String reason,
    String? helperId,
  }) async {
    _assistance.insert(
      0,
      TaskAssistanceRequestModel(
        id: 'assist-${_assistance.length + 1}',
        taskId: taskId,
        requestedBy: 'mech-1',
        helperMechanicId: helperId,
        reason: reason,
        status: 'pending',
        createdAt: DateTime(2026, 12, 1, 9, 50),
      ),
    );
  }

  @override
  Future<List<TaskAssistanceRequestModel>> fetchAssistanceRequests({
    String? serviceOrderId,
    String? taskId,
    String? status,
  }) async {
    return _assistance
        .where((a) => taskId == null || a.taskId == taskId)
        .toList();
  }
}

class FakePartOperationsRepository extends PartOperationsRepository {
  FakePartOperationsRepository({
    this.requests = const [],
    this.consumptions = const [],
  });

  final List<PartRequestModel> requests;
  final List<ServiceTaskPartConsumptionModel> consumptions;
  int consumeCalls = 0;
  Map<String, dynamic>? lastConsumeArgs;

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

  @override
  Future<Map<String, dynamic>> consumeAndReturnParts({
    required String taskId,
    required String partId,
    required int consumedQty,
    required int returnedQty,
  }) async {
    consumeCalls++;
    lastConsumeArgs = {
      'taskId': taskId,
      'partId': partId,
      'consumedQty': consumedQty,
      'returnedQty': returnedQty,
    };
    return {'success': true};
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

  group('OperationWorkspaceScreen M9 Guards & Usage Bounds', () {
    testWidgets(
      'completed task locks checklists, hides all operation action buttons, and renders timestamps + BACK TO MY QUEUE',
      (tester) async {
        tester.view.physicalSize = const Size(375, 812);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final completedTask = buildInitialTask().copyWith(
          status: TaskStatus.completed,
          startedAt: DateTime(2026, 12, 1, 9, 0),
          completedAt: DateTime(2026, 12, 1, 10, 15),
          actualDurationMinutes: 75,
        );
        final opsRepo = FakeServiceOperationsRepository(completedTask);
        final partRepo = FakePartOperationsRepository();

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('banner_task_completed')), findsOneWidget);
        expect(find.textContaining('Started:'), findsOneWidget);
        expect(find.textContaining('Completed:'), findsOneWidget);
        expect(find.text('Duration: 75 min'), findsOneWidget);
        final backBtn = find.byKey(const Key('btn_back_to_queue'));
        expect(backBtn, findsOneWidget);
        expect(find.text('BACK TO MY QUEUE'), findsOneWidget);
        expect(tester.getSize(backBtn).height, greaterThanOrEqualTo(44));

        // Checklists are visible but locked
        final chk1 = tester.widget<CheckboxListTile>(
          find.byKey(const Key('chk_item_chk-1')),
        );
        expect(chk1.onChanged, isNull);

        // All 8 action buttons are hidden
        expect(find.byKey(const Key('btn_start_operation')), findsNothing);
        expect(find.byKey(const Key('btn_pause_operation')), findsNothing);
        expect(find.byKey(const Key('btn_resume_operation')), findsNothing);
        expect(find.byKey(const Key('btn_complete_work')), findsNothing);
        expect(find.byKey(const Key('btn_request_part')), findsNothing);
        expect(
          find.byKey(const Key('btn_open_part_consumption_dialog')),
          findsNothing,
        );
        expect(find.byKey(const Key('btn_report_finding')), findsNothing);
        expect(find.byKey(const Key('btn_request_assistance')), findsNothing);
      },
    );

    testWidgets(
      'displays live task assistance status with helper name and reloads on new assistance request',
      (tester) async {
        final opsRepo = FakeServiceOperationsRepository(
          buildInitialTask().copyWith(status: TaskStatus.inProgress),
          initialAssistance: [
            TaskAssistanceRequestModel(
              id: 'assist-1',
              taskId: 'task-1',
              requestedBy: 'mech-1',
              helperMechanicId: 'mech-helper',
              helperName: 'Budi Santoso',
              reason: 'Need second technician to bleed brake lines',
              status: 'accepted',
              createdAt: DateTime(2026, 12, 1, 9, 10),
            ),
          ],
        );
        final partRepo = FakePartOperationsRepository();

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('card_task_assistance_status')),
          findsOneWidget,
        );
        expect(
          find.text('Need second technician to bleed brake lines'),
          findsOneWidget,
        );
        expect(find.text('ACCEPTED'), findsOneWidget);
        expect(find.text('Helper: Budi Santoso'), findsOneWidget);

        // Request new assistance and verify reload
        final assistBtn = find.byKey(const Key('btn_request_assistance'));
        await tester.ensureVisible(assistBtn);
        await tester.tap(assistBtn);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('input_assistance_reason')),
          'Need torque multiplier',
        );
        await tester.tap(find.byKey(const Key('btn_submit_assistance_dialog')));
        await tester.pumpAndSettle();

        expect(find.text('Need torque multiplier'), findsOneWidget);
        expect(find.text('PENDING'), findsOneWidget);
      },
    );

    testWidgets(
      'Record Part Usage disables confirm with empty notice when remaining issued is zero',
      (tester) async {
        final opsRepo = FakeServiceOperationsRepository(
          buildInitialTask().copyWith(status: TaskStatus.inProgress),
        );
        final partRepo = FakePartOperationsRepository(
          requests: [
            PartRequestModel(
              id: 'req-1',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              requestedBy: 'mech-1',
              quantityRequested: 2,
              quantityFulfilled: 2,
              status: 'fulfilled',
              partSku: 'PAD-01',
              partName: 'Brake Pad',
              partUnit: 'set',
              createdAt: DateTime(2026, 12, 1, 8, 10),
              updatedAt: DateTime(2026, 12, 1, 8, 20),
            ),
            PartRequestModel(
              id: 'req-2',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-2',
              requestedBy: 'mech-1',
              quantityRequested: 1,
              quantityFulfilled: 0,
              status: 'pending',
              partSku: 'OIL-01',
              partName: 'Brake Fluid',
              partUnit: 'btl',
              createdAt: DateTime(2026, 12, 1, 8, 15),
              updatedAt: DateTime(2026, 12, 1, 8, 15),
            ),
          ],
          consumptions: [
            ServiceTaskPartConsumptionModel(
              id: 'cons-1',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              quantityIssued: 2,
              quantityConsumed: 2,
              quantityReturned: 0,
              unitCostCents: 10000000,
              totalCostCents: 20000000,
              recordedBy: 'mech-1',
              createdAt: DateTime(2026, 12, 1, 8, 30),
              partSku: 'PAD-01',
              partName: 'Brake Pad',
              partUnit: 'set',
            ),
          ],
        );

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        final recordBtn = find.byKey(
          const Key('btn_open_part_consumption_dialog'),
        );
        await tester.ensureVisible(recordBtn);
        await tester.tap(recordBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('notice_no_unrecorded_parts')),
          findsOneWidget,
        );
        expect(
          find.text(
            'No unrecorded issued parts available for this task. Request and wait for Admin issuance first.',
          ),
          findsOneWidget,
        );
        final confirmBtn = tester.widget<ElevatedButton>(
          find.byKey(const Key('btn_submit_part_consumption')),
        );
        expect(confirmBtn.onPressed, isNull);
      },
    );

    testWidgets(
      'Record Part Usage strictly bounds quantities to remaining unrecorded issued stock',
      (tester) async {
        final opsRepo = FakeServiceOperationsRepository(
          buildInitialTask().copyWith(status: TaskStatus.inProgress),
        );
        final partRepo = FakePartOperationsRepository(
          requests: [
            PartRequestModel(
              id: 'req-1',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              requestedBy: 'mech-1',
              quantityRequested: 3,
              quantityFulfilled: 3,
              status: 'fulfilled',
              partSku: 'PAD-01',
              partName: 'Brake Pad',
              partUnit: 'set',
              createdAt: DateTime(2026, 12, 1, 8, 10),
              updatedAt: DateTime(2026, 12, 1, 8, 20),
            ),
            PartRequestModel(
              id: 'req-2',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              requestedBy: 'mech-1',
              quantityRequested: 4,
              quantityFulfilled: 2,
              status: 'partially_fulfilled',
              partSku: 'PAD-01',
              partName: 'Brake Pad',
              partUnit: 'set',
              createdAt: DateTime(2026, 12, 1, 8, 25),
              updatedAt: DateTime(2026, 12, 1, 8, 30),
            ),
            // Fully recorded part-2 should NOT appear
            PartRequestModel(
              id: 'req-3',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-2',
              requestedBy: 'mech-1',
              quantityRequested: 1,
              quantityFulfilled: 1,
              status: 'fulfilled',
              partSku: 'OIL-01',
              partName: 'Brake Fluid',
              partUnit: 'btl',
              createdAt: DateTime(2026, 12, 1, 8, 25),
              updatedAt: DateTime(2026, 12, 1, 8, 30),
            ),
          ],
          consumptions: [
            ServiceTaskPartConsumptionModel(
              id: 'cons-1',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-1',
              quantityIssued: 2,
              quantityConsumed: 2,
              quantityReturned: 0,
              unitCostCents: 10000000,
              totalCostCents: 20000000,
              recordedBy: 'mech-1',
              createdAt: DateTime(2026, 12, 1, 8, 35),
            ),
            ServiceTaskPartConsumptionModel(
              id: 'cons-2',
              serviceOrderId: 'so-1',
              taskId: 'task-1',
              partId: 'part-2',
              quantityIssued: 1,
              quantityConsumed: 1,
              quantityReturned: 0,
              unitCostCents: 5000000,
              totalCostCents: 5000000,
              recordedBy: 'mech-1',
              createdAt: DateTime(2026, 12, 1, 8, 36),
            ),
          ],
        );

        await tester.pumpWidget(buildScreen(opsRepo, partRepo));
        await tester.pumpAndSettle();

        final recordBtn = find.byKey(
          const Key('btn_open_part_consumption_dialog'),
        );
        await tester.ensureVisible(recordBtn);
        await tester.tap(recordBtn);
        await tester.pumpAndSettle();

        // Remaining for part-1: (3 + 2) - 2 = 3
        expect(find.text('Remaining issued: 3'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('dropdown_consume_part')),
            matching: find.textContaining('Brake Fluid'),
          ),
          findsNothing,
        );

        // Attempt invalid sum > remaining (2 + 2 = 4 > 3)
        await tester.enterText(find.byKey(const Key('input_consumed_qty')), '2');
        await tester.enterText(find.byKey(const Key('input_returned_qty')), '2');
        await tester.tap(find.byKey(const Key('btn_submit_part_consumption')));
        await tester.pumpAndSettle();

        expect(partRepo.consumeCalls, 0);
        expect(
          find.text('Total recorded (4) exceeds remaining issued (3).'),
          findsOneWidget,
        );

        // Attempt 0 + 0 = 0
        await tester.enterText(find.byKey(const Key('input_consumed_qty')), '0');
        await tester.enterText(find.byKey(const Key('input_returned_qty')), '0');
        await tester.tap(find.byKey(const Key('btn_submit_part_consumption')));
        await tester.pumpAndSettle();

        expect(partRepo.consumeCalls, 0);
        expect(
          find.textContaining('at least 1 unit recorded'),
          findsOneWidget,
        );

        // Valid input (2 + 1 = 3 <= 3)
        await tester.enterText(find.byKey(const Key('input_consumed_qty')), '2');
        await tester.enterText(find.byKey(const Key('input_returned_qty')), '1');
        await tester.tap(find.byKey(const Key('btn_submit_part_consumption')));
        await tester.pumpAndSettle();

        expect(partRepo.consumeCalls, 1);
        expect(partRepo.lastConsumeArgs?['partId'], 'part-1');
        expect(partRepo.lastConsumeArgs?['consumedQty'], 2);
        expect(partRepo.lastConsumeArgs?['returnedQty'], 1);
      },
    );

    testWidgets(
      'displays active template pill on 320px and silently refreshes on realtimeEventVersion',
      (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        final fakeNotif = _FakeOpNotificationsNotifier();
        final opsRepo = FakeServiceOperationsRepository(buildInitialTask());
        final partRepo = FakePartOperationsRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              notificationsNotifierProvider.overrideWith(() => fakeNotif),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: OperationWorkspaceScreen(
                taskId: 'task-1',
                operationsRepository: opsRepo,
                partOperationsRepository: partRepo,
                mechanicIdOverride: 'mech-1',
                initialTemplateName: 'Full Set Brake Replacement',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('badge_operation_template')), findsOneWidget);
        expect(find.text('Full Set Brake Replacement'), findsOneWidget);
        expect(opsRepo.fetchTasksCalls, 1);

        fakeNotif.emitRealtimeEvent();
        await tester.pumpAndSettle();
        expect(opsRepo.fetchTasksCalls, 2);
      },
    );
  });
}
