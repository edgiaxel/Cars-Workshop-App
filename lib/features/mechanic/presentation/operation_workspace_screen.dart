import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/operation_workspace_cards.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/operation_workspace_dialogs.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mechanic Operation Execution Workspace (Route: [RoutePaths.mechanicOperation]).
///
/// Manages task lifecycle (Start / Pause / Resume / Complete), technical checklists,
/// floor part requests & consumption, assistance requests, and additional findings.
/// Cards live in [operation_workspace_cards.dart] and modals in [operation_workspace_dialogs.dart].
class OperationWorkspaceScreen extends ConsumerStatefulWidget {
  const OperationWorkspaceScreen({
    super.key,
    required this.taskId,
    this.operationsRepository,
    this.partOperationsRepository,
    this.mechanicIdOverride,
    this.initialAssistanceRequests,
    this.initialTemplateName,
  });

  final String taskId;
  final ServiceOperationsRepository? operationsRepository;
  final PartOperationsRepository? partOperationsRepository;
  final String? mechanicIdOverride;
  final List<TaskAssistanceRequestModel>? initialAssistanceRequests;
  final String? initialTemplateName;

  @override
  ConsumerState<OperationWorkspaceScreen> createState() => _OperationWorkspaceScreenState();
}

class _OperationWorkspaceScreenState extends ConsumerState<OperationWorkspaceScreen> {
  late final ServiceOperationsRepository _operationsRepo =
      widget.operationsRepository ?? ServiceOperationsRepository();
  late final PartOperationsRepository _partOpsRepo =
      widget.partOperationsRepository ?? PartOperationsRepository();

  List<ServiceOrderTaskModel> _allTasks = [];
  ServiceOrderTaskModel? _task;
  String? _templateName;
  List<PartRequestModel> _partRequests = [];
  List<ServiceTaskPartConsumptionModel> _consumptions = [];
  List<AdditionalFindingModel> _additionalFindings = [];
  List<TaskAssistanceRequestModel> _assistanceRequests = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _templateName = widget.initialTemplateName;
    _loadTask();
  }

  @override
  void didUpdateWidget(covariant OperationWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.taskId != widget.taskId) {
      _loadTask(overrideTaskId: widget.taskId);
    }
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String get _currentMechanicId {
    if (widget.mechanicIdOverride != null && widget.mechanicIdOverride!.isNotEmpty) {
      return widget.mechanicIdOverride!;
    }
    final auth = ref.read(authNotifierProvider);
    if (auth is AuthAuthenticated) return auth.userProfile.id;
    return _tryGetClient()?.auth.currentUser?.id ?? '';
  }

  Future<void> _loadTask({String? overrideTaskId, bool silent = false}) async {
    final client = _tryGetClient();
    if (client == null && widget.operationsRepository == null) {
      if (mounted && !silent) setState(() => _isLoading = false);
      return;
    }

    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final mechanicId = _currentMechanicId;
      final tasks = mechanicId.isEmpty
          ? <ServiceOrderTaskModel>[]
          : await _operationsRepo.fetchTasksForMechanic(mechanicId);

      if (tasks.isEmpty) {
        if (mounted) {
          setState(() {
            _allTasks = [];
            _task = null;
            _templateName = widget.initialTemplateName;
            _partRequests = [];
            _consumptions = [];
            _additionalFindings = [];
            _assistanceRequests = [];
            _isLoading = false;
          });
        }
        return;
      }

      final desiredId = overrideTaskId ?? _task?.id ?? widget.taskId;
      final match = desiredId.isNotEmpty
          ? tasks.firstWhere((t) => t.id == desiredId, orElse: () => tasks.first)
          : tasks.firstWhere((t) => !t.isCompleted, orElse: () => tasks.first);

      List<PartRequestModel> reqs = [];
      List<ServiceTaskPartConsumptionModel> cons = [];
      List<AdditionalFindingModel> findings = [];
      List<TaskAssistanceRequestModel> assistance =
          List.from(widget.initialAssistanceRequests ?? const []);
      String? resolvedTemplateName = widget.initialTemplateName;

      if (client != null || widget.partOperationsRepository != null) {
        try {
          final allReqs = await _partOpsRepo.fetchRequests(serviceOrderId: match.serviceOrderId);
          reqs = allReqs.where((r) => r.taskId == match.id).toList();
          cons = await _partOpsRepo.fetchTaskConsumptions(match.id);
        } catch (_) {}
      }

      if (resolvedTemplateName == null && client != null && match.serviceOrderId.isNotEmpty) {
        try {
          final soRow = await client
              .from('service_orders')
              .select('service_templates(name)')
              .eq('id', match.serviceOrderId)
              .maybeSingle();
          final tpl = soRow?['service_templates'];
          if (tpl is Map) {
            final name = (tpl['name'] as String?)?.trim();
            if (name != null && name.isNotEmpty) resolvedTemplateName = name;
          }
        } catch (_) {}
      }

      try {
        findings = await _operationsRepo.fetchAdditionalFindings(
          serviceOrderId: match.serviceOrderId,
          taskId: match.id,
        );
      } catch (_) {}

      try {
        assistance = await _operationsRepo.fetchAssistanceRequests(taskId: match.id);
      } catch (_) {}

      if (mounted) {
        setState(() {
          _allTasks = tasks;
          _task = match;
          _templateName = resolvedTemplateName;
          _partRequests = reqs;
          _consumptions = cons;
          _additionalFindings = findings;
          _assistanceRequests = assistance;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted && !silent) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  void _showSnack(String message, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message), backgroundColor: color));
  }

  /// Runs a task mutation, reloads task state, and displays toast feedback.
  Future<void> _runTaskAction(
    Future<void> Function(String taskId) action,
    String successMessage,
    Color successColor,
  ) async {
    if (_task == null) return;
    final taskId = _task!.id;
    try {
      await action(taskId);
      await _loadTask(overrideTaskId: taskId);
      _showSnack(successMessage, successColor);
    } catch (e) {
      _showSnack(e.toString().replaceAll('Exception: ', ''), AppColors.danger);
    }
  }

  Future<void> _handlePause() async {
    final reason = await showPauseOperationDialog(context);
    if (reason == null) return;
    await _runTaskAction(
      (id) => _operationsRepo.pauseTask(taskId: id, reason: reason),
      'Operation paused.',
      AppColors.warning,
    );
  }

  Future<void> _handleAssistance() async {
    final reason = await showRequestAssistanceDialog(context);
    if (reason == null) return;
    await _runTaskAction(
      (id) => _operationsRepo.requestAssistance(taskId: id, reason: reason),
      'Assistance request dispatched to workshop director.',
      AppColors.success,
    );
  }

  Future<void> _handleAdditionalFinding() async {
    if (_task == null) return;
    final input = await showAdditionalFindingDialog(context);
    if (input == null) return;
    await _runTaskAction(
      (id) => _operationsRepo.reportFinding(
        serviceOrderId: _task!.serviceOrderId,
        taskId: id,
        title: input.title,
        description: input.description,
        severity: input.severity,
      ),
      'Additional finding recorded for admin estimate revision.',
      AppColors.success,
    );
  }

  Future<void> _openRequestPartDialog() async {
    if (_task == null) return;
    List<Map<String, dynamic>> catalog = [];
    try {
      catalog = await _partOpsRepo.fetchCatalogForRequest();
    } catch (_) {}
    if (!mounted) return;

    if (catalog.isEmpty) {
      showPitErrorDialog(
        context,
        title: 'CATALOG EMPTY',
        message: 'No active parts found in warehouse catalog.',
        hint: 'Contact workshop admin to configure catalog items.',
      );
      return;
    }

    final input = await showRequestPartDialog(context, catalog);
    if (input == null || !mounted || _task == null) return;

    final taskId = _task!.id;
    try {
      await _partOpsRepo.requestPart(
        taskId: taskId,
        partId: input.partId,
        quantity: input.quantity,
        notes: input.notes,
      );
      if (!mounted) return;
      await _loadTask(overrideTaskId: taskId);
      _showSnack('Part request dispatched to workshop inventory.', AppColors.success);
    } catch (e) {
      if (!mounted) return;
      showPitErrorDialog(
        context,
        title: 'PART REQUEST FAILED',
        message: e.toString().replaceAll('Exception: ', ''),
        hint: 'Check that active service order is open and stock is available.',
      );
    }
  }

  List<Map<String, dynamic>> _computeRemainingIssuedParts() {
    final task = _task;
    if (task == null) return const [];

    final issuedByPart = <String, int>{};
    final metaByPart = <String, Map<String, String>>{};
    for (final req in _partRequests) {
      if (req.taskId != task.id) continue;
      if (req.status != 'fulfilled' && req.status != 'partially_fulfilled') continue;
      if (req.quantityFulfilled <= 0) continue;

      issuedByPart[req.partId] = (issuedByPart[req.partId] ?? 0) + req.quantityFulfilled;
      metaByPart.putIfAbsent(
        req.partId,
        () => {
          'name': req.partName ?? req.partSku ?? 'Part ${req.partId}',
          'sku': req.partSku ?? '',
          'unit': req.partUnit ?? 'pcs',
        },
      );
    }

    final recordedByPart = <String, int>{};
    for (final c in _consumptions) {
      if (c.taskId == task.id) {
        recordedByPart[c.partId] = (recordedByPart[c.partId] ?? 0) + c.quantityIssued;
      }
    }

    final result = <Map<String, dynamic>>[];
    for (final entry in issuedByPart.entries) {
      final remaining = entry.value - (recordedByPart[entry.key] ?? 0);
      if (remaining > 0) {
        final meta = metaByPart[entry.key]!;
        result.add({
          'id': entry.key,
          'name': meta['name']!,
          'sku': meta['sku']!,
          'unit': meta['unit']!,
          'remaining': remaining,
        });
      }
    }
    return result;
  }

  Future<void> _openRecordConsumptionDialog() async {
    if (_task == null) return;
    final input = await showRecordConsumptionDialog(context, _computeRemainingIssuedParts());
    if (input == null || !mounted || _task == null) return;

    final taskId = _task!.id;
    try {
      await _partOpsRepo.consumeAndReturnParts(
        taskId: taskId,
        partId: input.partId,
        consumedQty: input.consumedQty,
        returnedQty: input.returnedQty,
      );
      if (!mounted) return;
      await _loadTask(overrideTaskId: taskId);
      _showSnack(
        'Recorded ${input.consumedQty} consumed, ${input.returnedQty} returned.',
        AppColors.success,
      );
    } catch (e) {
      if (!mounted) return;
      showPitErrorDialog(
        context,
        title: 'RECORD CONSUMPTION FAILED',
        message: e.toString().replaceAll('Exception: ', ''),
        hint: 'Ensure returned and consumed amounts do not exceed issued quantities.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Auto-refresh quietly when a realtime workshop event arrives.
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) {
          _loadTask(overrideTaskId: _task?.id, silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final mechanicName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Mechanic Telemetry',
      userName: mechanicName,
      userSubtitle: 'Workshop Technician',
      currentIndex: 1,
      showBackButton: true,
      onBack: () => context.go(RoutePaths.mechanic),
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.mechanicNavItems,
        i,
        currentIndex: 1,
      ),
      navItems: RoleNavigation.mechanicNavItems,
      telemetryNotice: _task != null ? 'OPERATION EXECUTION ONLINE' : 'NO ASSIGNED OPERATIONS',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh),
          onPressed: _loadTask,
          tooltip: 'Refresh Operations',
        ),
        if (MediaQuery.sizeOf(context).width >= 600)
          IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.go(RoutePaths.mechanic),
            tooltip: 'Back to My Work',
          ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? _buildErrorState(textColor)
              : _task == null
                  ? _buildEmptyState(isDark, textColor)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 860),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_allTasks.length > 1) ...[
                                OperationTaskSwitcherCard(
                                  allTasks: _allTasks,
                                  currentTaskId: _task!.id,
                                  onSelectTask: (nextId) => _loadTask(overrideTaskId: nextId),
                                ),
                                const SizedBox(height: 12),
                              ],
                              OperationTaskHeaderCard(task: _task!, templateName: _templateName),
                              if (_task!.isCompleted) ...[
                                const SizedBox(height: 12),
                                OperationCompletionBanner(task: _task!),
                              ],
                              const SizedBox(height: 16),
                              Text(
                                'OPERATION TECHNICAL CHECKLIST',
                                style: AppTypography.labelLarge(
                                  color: textColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              OperationChecklistSection(
                                task: _task!,
                                onToggleItem: (checklistId, val) async {
                                  if (_task == null) return;
                                  final taskId = _task!.id;
                                  try {
                                    await _operationsRepo.toggleChecklist(
                                      checklistId: checklistId,
                                      isCompleted: val,
                                      mechanicId: _currentMechanicId.isNotEmpty
                                          ? _currentMechanicId
                                          : null,
                                    );
                                    await _loadTask(overrideTaskId: taskId);
                                  } catch (e) {
                                    _showSnack(
                                      e.toString().replaceAll('Exception: ', ''),
                                      AppColors.danger,
                                    );
                                  }
                                },
                              ),
                              const SizedBox(height: 18),
                              OperationPartsSection(
                                isCompleted: _task!.isCompleted,
                                partRequests: _partRequests,
                                consumptions: _consumptions,
                                onRequestPart: _openRequestPartDialog,
                                onRecordUsage: _openRecordConsumptionDialog,
                              ),
                              if (_assistanceRequests.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                OperationAssistanceCard(requests: _assistanceRequests),
                              ],
                              if (_additionalFindings.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                OperationFindingsCard(findings: _additionalFindings),
                              ],
                              if (!_task!.isCompleted) ...[
                                const SizedBox(height: 18),
                                OperationExecutionControls(
                                  task: _task!,
                                  onStart: () => _runTaskAction(
                                    (id) => _operationsRepo.startTask(
                                      taskId: id,
                                      mechanicId: _currentMechanicId.isNotEmpty
                                          ? _currentMechanicId
                                          : null,
                                    ),
                                    'Operation started. Timer is active.',
                                    AppColors.success,
                                  ),
                                  onPause: _handlePause,
                                  onResume: () => _runTaskAction(
                                    (id) => _operationsRepo.resumeTask(id),
                                    'Operation resumed.',
                                    AppColors.success,
                                  ),
                                  onComplete: () => _runTaskAction(
                                    (id) => _operationsRepo.completeTask(id),
                                    'Operation completed! Checklist verified.',
                                    AppColors.success,
                                  ),
                                  onRequestAssistance: _handleAssistance,
                                  onReportFinding: _handleAdditionalFinding,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
    );
  }

  Widget _buildErrorState(Color textColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: PitCard(
          accentBorderLeft: AppColors.danger,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 40),
              const SizedBox(height: 8),
              Text(_errorMessage!, textAlign: TextAlign.center, style: AppTypography.bodyMedium(color: textColor)),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _loadTask(overrideTaskId: _task?.id),
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, Color textColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: PitCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.build_circle_outlined,
                  size: 48,
                  color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
                ),
                const SizedBox(height: 12),
                Text('No repair operations assigned yet', style: AppTypography.headlineSmall(color: textColor)),
                const SizedBox(height: 6),
                Text(
                  'Assigned repair operations will appear here once Admin dispatches an approved estimate to your bay.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentRed,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () => context.go(RoutePaths.mechanic),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('RETURN TO MECHANIC HOME'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
