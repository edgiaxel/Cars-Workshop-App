import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inventory/data/models/part_request_model.dart';
import 'package:pitmate/features/inventory/data/models/service_task_part_consumption_model.dart';
import 'package:pitmate/features/inventory/data/repositories/part_operations_repository.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/pit_error_dialog.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  ConsumerState<OperationWorkspaceScreen> createState() =>
      _OperationWorkspaceScreenState();
}

class _OperationWorkspaceScreenState
    extends ConsumerState<OperationWorkspaceScreen> {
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
    if (widget.mechanicIdOverride != null &&
        widget.mechanicIdOverride!.isNotEmpty) {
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
          ? tasks.firstWhere(
              (t) => t.id == desiredId,
              orElse: () => tasks.first,
            )
          : tasks.firstWhere(
              (t) => !t.isCompleted,
              orElse: () => tasks.first,
            );

      List<PartRequestModel> reqs = [];
      List<ServiceTaskPartConsumptionModel> cons = [];
      List<AdditionalFindingModel> findings = [];
      List<TaskAssistanceRequestModel> assistance =
          List.from(widget.initialAssistanceRequests ?? const []);
      String? resolvedTemplateName = widget.initialTemplateName;
      if (client != null || widget.partOperationsRepository != null) {
        try {
          final allReqs = await _partOpsRepo.fetchRequests(
            serviceOrderId: match.serviceOrderId,
          );
          reqs = allReqs.where((r) => r.taskId == match.id).toList();
          cons = await _partOpsRepo.fetchTaskConsumptions(match.id);
        } catch (_) {}
      }
      if (resolvedTemplateName == null &&
          client != null &&
          match.serviceOrderId.isNotEmpty) {
        try {
          final soRow = await client
              .from('service_orders')
              .select('service_templates(name)')
              .eq('id', match.serviceOrderId)
              .maybeSingle();
          final tpl = soRow?['service_templates'];
          if (tpl is Map) {
            final name = (tpl['name'] as String?)?.trim();
            if (name != null && name.isNotEmpty) {
              resolvedTemplateName = name;
            }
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
        assistance = await _operationsRepo.fetchAssistanceRequests(
          taskId: match.id,
        );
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

  Future<void> _handleStart() async {
    if (_task == null) return;
    final taskId = _task!.id;
    try {
      await _operationsRepo.startTask(
        taskId: taskId,
        mechanicId: _currentMechanicId.isNotEmpty ? _currentMechanicId : null,
      );
      await _loadTask(overrideTaskId: taskId);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('Operation started. Timer is active.'),
              backgroundColor: AppColors.success,
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _showPauseDialog() async {
    String pauseReason = '';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark
            ? AppColors.surfaceDark
            : AppColors.surfaceLight,
        title: const Text('PAUSE OPERATION'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Enter explicit reason for pausing active execution:'),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('input_pause_reason'),
              initialValue: pauseReason,
              onChanged: (v) => pauseReason = v,
              decoration: const InputDecoration(
                labelText: 'Pause Reason',
                hintText: 'Waiting for parts inspection',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_confirm_pause_dialog'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.warning),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('CONFIRM PAUSE'),
          ),
        ],
      ),
    );

    if (confirmed == true && _task != null) {
      final taskId = _task!.id;
      final reason = pauseReason.trim().isEmpty
          ? 'Paused by technician'
          : pauseReason.trim();
      try {
        await _operationsRepo.pauseTask(
          taskId: taskId,
          reason: reason,
        );
        await _loadTask(overrideTaskId: taskId);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              const SnackBar(
                content: Text('Operation paused.'),
                backgroundColor: AppColors.warning,
              ),
            );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(e.toString().replaceAll('Exception: ', '')),
                backgroundColor: AppColors.danger,
              ),
            );
        }
      }
    }
  }

  Future<void> _handleResume() async {
    if (_task == null) return;
    final taskId = _task!.id;
    try {
      await _operationsRepo.resumeTask(taskId);
      await _loadTask(overrideTaskId: taskId);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('Operation resumed.'),
              backgroundColor: AppColors.success,
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _handleComplete() async {
    if (_task == null) return;
    final taskId = _task!.id;
    try {
      await _operationsRepo.completeTask(taskId);
      await _loadTask(overrideTaskId: taskId);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('Operation completed! Checklist verified.'),
              backgroundColor: AppColors.success,
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _showAssistanceDialog() async {
    String assistReason = '';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark
            ? AppColors.surfaceDark
            : AppColors.surfaceLight,
        title: const Text('REQUEST ASSISTANCE'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Notify lead technician or dispatch for physical assistance:',
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('input_assistance_reason'),
              initialValue: assistReason,
              onChanged: (v) => assistReason = v,
              decoration: const InputDecoration(
                labelText: 'Assistance Details',
                hintText: 'Need two-person procedure assistance',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('btn_submit_assistance_dialog'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DISPATCH REQUEST'),
          ),
        ],
      ),
    );

    if (confirmed == true && _task != null) {
      final taskId = _task!.id;
      final reason = assistReason.trim().isEmpty
          ? 'Two-person procedure assistance requested'
          : assistReason.trim();
      try {
        await _operationsRepo.requestAssistance(
          taskId: taskId,
          reason: reason,
        );
        await _loadTask(overrideTaskId: taskId);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Assistance request dispatched to workshop director.',
                ),
                backgroundColor: AppColors.success,
              ),
            );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(e.toString().replaceAll('Exception: ', '')),
                backgroundColor: AppColors.danger,
              ),
            );
        }
      }
    }
  }

  Future<void> _showAdditionalFindingDialog() async {
    String findingTitle = '';
    String findingDesc = '';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String selectedSeverity = 'medium';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          backgroundColor: isDark
              ? AppColors.surfaceDark
              : AppColors.surfaceLight,
          title: const Text('REPORT ADDITIONAL FINDING'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('input_finding_title'),
                  initialValue: findingTitle,
                  onChanged: (v) => findingTitle = v,
                  decoration: const InputDecoration(
                    labelText: 'Finding Title (e.g. Micro-cracks on rotor surface)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedSeverity,
                  decoration: const InputDecoration(
                    labelText: 'Severity Level',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'low', child: Text('LOW')),
                    DropdownMenuItem(value: 'medium', child: Text('MEDIUM')),
                    DropdownMenuItem(value: 'urgent', child: Text('URGENT')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedSeverity = val);
                    }
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('input_finding_description'),
                  initialValue: findingDesc,
                  onChanged: (v) => findingDesc = v,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Observations & Safety Impact',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_submit_finding_dialog'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('SUBMIT FINDING'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == true &&
        _task != null &&
        findingTitle.trim().isNotEmpty) {
      final taskId = _task!.id;
      try {
        await _operationsRepo.reportFinding(
          serviceOrderId: _task!.serviceOrderId,
          taskId: taskId,
          title: findingTitle.trim(),
          description: findingDesc.trim(),
          severity: selectedSeverity,
        );
        await _loadTask(overrideTaskId: taskId);
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Additional finding recorded for admin estimate revision.',
                ),
                backgroundColor: AppColors.success,
              ),
            );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(
                content: Text(e.toString().replaceAll('Exception: ', '')),
                backgroundColor: AppColors.danger,
              ),
            );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) {
          _loadTask(overrideTaskId: _task?.id, silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final mechanicName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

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
      telemetryNotice: _task != null
          ? 'OPERATION EXECUTION ONLINE'
          : 'NO ASSIGNED OPERATIONS',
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
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: PitCard(
                  accentBorderLeft: AppColors.danger,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.danger,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium(color: textColor),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 44),
                        ),
                        onPressed: () => _loadTask(overrideTaskId: _task?.id),
                        icon: const Icon(Icons.refresh),
                        label: const Text('RETRY'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : _task == null
          ? Center(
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
                          color: isDark
                              ? AppColors.textMutedDark
                              : AppColors.textMutedLight,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No repair operations assigned yet',
                          style: AppTypography.headlineSmall(color: textColor),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Assigned repair operations will appear here once Admin dispatches an approved estimate to your bay.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium(
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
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
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 16.0,
                vertical: 18.0,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_allTasks.length > 1) ...[
                        PitCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isNarrow = constraints.maxWidth < 400;
                              final labelRow = Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.swap_horiz, size: 18),
                                  const SizedBox(width: 8),
                                  Text(
                                    'SWITCH OPERATION',
                                    style: AppTypography.labelSmall(
                                      color: textColor,
                                    ),
                                  ),
                                ],
                              );
                              final dropdown = DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  key: const Key('dropdown_task_switcher'),
                                  value: _task!.id,
                                  isExpanded: true,
                                  items: _allTasks.map((t) {
                                    final orderPart = t.orderNumber != null
                                        ? '${t.orderNumber} - '
                                        : '';
                                    return DropdownMenuItem<String>(
                                      value: t.id,
                                      child: Text(
                                        '$orderPart${t.title} [${t.status.label.toUpperCase()}]',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (nextId) {
                                    if (nextId != null) {
                                      _loadTask(overrideTaskId: nextId);
                                    }
                                  },
                                ),
                              );
                              if (isNarrow) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    labelRow,
                                    const SizedBox(height: 4),
                                    dropdown,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  labelRow,
                                  const SizedBox(width: 12),
                                  Expanded(child: dropdown),
                                ],
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      // 1. Task Header Focal Card
                      _buildTaskHeaderCard(isDark, textColor),
                      if (_task!.isCompleted) ...[
                        const SizedBox(height: 12),
                        _buildCompletionBanner(isDark, textColor),
                      ],
                      const SizedBox(height: 16),

                      // 2. Technical Checklists
                      Text(
                        'OPERATION TECHNICAL CHECKLIST',
                        style: AppTypography.labelLarge(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildChecklistSection(isDark, textColor),
                      const SizedBox(height: 18),

                      // 3. Parts & Materials Floor Management
                      _buildPartsSection(isDark, textColor),
                      if (_assistanceRequests.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _buildAssistanceStatusCard(isDark, textColor),
                      ],
                      if (_additionalFindings.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _buildAdditionalFindingsSection(isDark, textColor),
                      ],
                      if (!_task!.isCompleted) ...[
                        const SizedBox(height: 18),
                        // 4. Operational Action Controls
                        _buildExecutionControls(isDark, textColor),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  String _formatTimestamp(DateTime? dt) {
    if (dt == null) return '-';
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Widget _buildCompletionBanner(bool isDark, Color textColor) {
    final bannerColor = isDark ? AppColors.successDark : AppColors.success;
    final mutedColor = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final task = _task!;
    return PitCard(
      key: const Key('banner_task_completed'),
      accentBorderLeft: bannerColor,
      color: bannerColor.withValues(alpha: 0.12),
      borderColor: bannerColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.verified, color: bannerColor, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Operation Completed! All tasks completed are automatically submitted for Quality Control once remaining order tasks finish.',
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 14,
                      runSpacing: 4,
                      children: [
                        Text(
                          'Started: ${_formatTimestamp(task.startedAt)}',
                          style: AppTypography.telemetrySmall(color: mutedColor),
                        ),
                        Text(
                          'Completed: ${_formatTimestamp(task.completedAt)}',
                          style: AppTypography.telemetrySmall(color: mutedColor),
                        ),
                        if (task.actualDurationMinutes > 0)
                          Text(
                            'Duration: ${task.actualDurationMinutes} min',
                            style: AppTypography.telemetrySmall(
                              color: bannerColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_back_to_queue'),
            style: ElevatedButton.styleFrom(
              backgroundColor: bannerColor,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.mechanic),
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('BACK TO MY QUEUE'),
          ),
        ],
      ),
    );
  }

  Widget _buildAssistanceStatusCard(bool isDark, Color textColor) {
    final mutedColor = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TASK ASSISTANCE STATUS (${_assistanceRequests.length})',
          style: AppTypography.labelLarge(
            color: textColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        PitCard(
          key: const Key('card_task_assistance_status'),
          accentBorderLeft: AppColors.info,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < _assistanceRequests.length; i++) ...[
                if (i > 0) const Divider(height: 18),
                Builder(
                  builder: (_) {
                    final req = _assistanceRequests[i];
                    final statusUpper = req.status.toUpperCase();
                    final StatusBadgeType badgeType;
                    if (req.isResolved) {
                      badgeType = StatusBadgeType.success;
                    } else if (req.isAccepted) {
                      badgeType = StatusBadgeType.info;
                    } else {
                      badgeType = StatusBadgeType.warning;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              req.reason,
                              style: AppTypography.labelMedium(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            StatusBadge(
                              label: statusUpper,
                              type: badgeType,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 12,
                          runSpacing: 4,
                          children: [
                            if (req.helperName != null &&
                                req.helperName!.trim().isNotEmpty)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.person_outline,
                                    size: 14,
                                    color: AppColors.info,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Helper: ${req.helperName}',
                                      style: AppTypography.bodySmall(
                                        color: textColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            Text(
                              'Requested: ${_formatTimestamp(req.createdAt)}',
                              style: AppTypography.telemetrySmall(
                                color: mutedColor,
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTaskHeaderCard(bool isDark, Color textColor) {
    final task = _task!;
    Color statusColor = AppColors.accentRed;
    if (task.isCompleted) statusColor = AppColors.success;
    if (task.isPaused) statusColor = AppColors.warning;

    return PitCard(
      accentBorderLeft: statusColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'ACTIVE WORKSPACE • ${task.status.label.toUpperCase()}',
                style: AppTypography.labelSmall(color: statusColor),
              ),
              StatusBadge(
                label: task.status.label.toUpperCase(),
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            task.title,
            style: AppTypography.headlineMedium(color: textColor),
          ),
          if (_templateName != null && _templateName!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('badge_operation_template'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: (isDark ? AppColors.infoDark : AppColors.info)
                    .withValues(alpha: 0.12),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(
                  color: (isDark ? AppColors.infoDark : AppColors.info)
                      .withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 14,
                    color: isDark ? AppColors.infoDark : AppColors.info,
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      _templateName!.trim(),
                      style: AppTypography.labelSmall(
                        color: isDark ? AppColors.infoDark : AppColors.info,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          if (task.description != null && task.description!.trim().isNotEmpty)
            Text(
              task.description!,
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              if (task.orderNumber != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.assignment_outlined,
                      size: 16,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        task.orderNumber!,
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: AppColors.accentRed,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      'Est: ${task.estimatedDurationMinutes} MIN',
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.directions_car,
                    size: 16,
                    color: AppColors.textMutedDark,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      [
                        task.vehiclePlate ?? 'No Plate',
                        if (task.vehicleModel != null) task.vehicleModel!,
                      ].join(' '),
                      style: AppTypography.telemetrySmall(color: textColor),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (task.pauseReason != null && task.isPaused) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.15),
                borderRadius: AppSpacing.roundedSmall,
              ),
              child: Text(
                'PAUSE REASON: ${task.pauseReason}',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildChecklistSection(bool isDark, Color textColor) {
    final task = _task;
    final checklists = task?.checklists ?? [];
    if (checklists.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            'No checklist items required for this operation.',
            style: TextStyle(
              color: isDark
                  ? AppColors.textMutedDark
                  : AppColors.textMutedLight,
            ),
          ),
        ),
      );
    }

    final needsStart =
        task != null &&
        (task.status == TaskStatus.assigned || task.status == TaskStatus.pending);
    final isLocked = task == null || task.isCompleted || needsStart;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (needsStart) ...[
          PitCard(
            key: const Key('banner_checklist_start_reminder'),
            accentBorderLeft: AppColors.warning,
            color: AppColors.warning.withValues(alpha: 0.12),
            borderColor: AppColors.warning.withValues(alpha: 0.35),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: AppColors.warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Checklist preview: Click START OPERATION first before ticking items.',
                    style: AppTypography.bodySmall(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
        ...checklists.asMap().entries.map((entry) {
          final item = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PitCard(
              child: Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  key: Key('chk_item_${item.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    item.itemDescription,
                    style: AppTypography.labelMedium(
                      color: item.isCompleted
                          ? (isDark
                                ? AppColors.textMutedDark
                                : AppColors.textMutedLight)
                          : textColor,
                    ),
                  ),
                  value: item.isCompleted,
                  activeColor: AppColors.accentRed,
                  onChanged: isLocked
                      ? null
                      : (bool? val) async {
                          if (val == null || _task == null) return;
                          final taskId = _task!.id;
                          try {
                            await _operationsRepo.toggleChecklist(
                              checklistId: item.id,
                              isCompleted: val,
                              mechanicId: _currentMechanicId.isNotEmpty
                                  ? _currentMechanicId
                                  : null,
                            );
                            await _loadTask(overrideTaskId: taskId);
                          } catch (e) {
                            if (mounted) {
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e.toString().replaceAll('Exception: ', ''),
                                    ),
                                    backgroundColor: AppColors.danger,
                                  ),
                                );
                            }
                          }
                        },
                ),
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildAdditionalFindingsSection(bool isDark, Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ADDITIONAL FINDINGS (${_additionalFindings.length})',
          style: AppTypography.labelLarge(
            color: textColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        ..._additionalFindings.map((finding) {
          final sevColor = finding.severity == 'urgent'
              ? AppColors.danger
              : (finding.severity == 'medium'
                    ? AppColors.warning
                    : AppColors.info);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PitCard(
              accentBorderLeft: sevColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        finding.title,
                        style: AppTypography.labelMedium(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          StatusBadge(
                            label: finding.severity.toUpperCase(),
                            color: sevColor,
                          ),
                          StatusBadge(
                            label: finding.status.toUpperCase(),
                            type: StatusBadgeType.info,
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (finding.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      finding.description,
                      style: AppTypography.bodySmall(
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildExecutionControls(bool isDark, Color textColor) {
    final task = _task!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (task.status == TaskStatus.pending ||
            task.status == TaskStatus.assigned)
          ElevatedButton.icon(
            key: const Key('btn_start_operation'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text(
              'START OPERATION',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: _handleStart,
          )
        else if (task.isInProgress) ...[
          LayoutBuilder(
            builder: (context, constraints) {
              final pauseBtn = ElevatedButton.icon(
                key: const Key('btn_pause_operation'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                ),
                icon: const Icon(Icons.pause),
                label: const Text(
                  'PAUSE',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _showPauseDialog,
              );

              final completeBtn = ElevatedButton.icon(
                key: const Key('btn_complete_work'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 12,
                  ),
                ),
                icon: const Icon(Icons.check_circle),
                label: const Text(
                  'COMPLETE WORK',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                onPressed: _handleComplete,
              );

              if (constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pauseBtn,
                    const SizedBox(height: 10),
                    completeBtn,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: pauseBtn),
                  const SizedBox(width: 12),
                  Expanded(child: completeBtn),
                ],
              );
            },
          ),
        ] else if (task.isPaused) ...[
          ElevatedButton.icon(
            key: const Key('btn_resume_operation'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            ),
            icon: const Icon(Icons.play_arrow),
            label: const Text(
              'RESUME',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: _handleResume,
          ),
        ] else if (task.isCompleted) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.15),
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: const Center(
              child: Text(
                'OPERATION COMPLETED & VERIFIED',
                style: TextStyle(
                  color: AppColors.success,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),

        // Support Actions: Assistance & Additional Findings
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < 450;
            final assistBtn = OutlinedButton.icon(
              key: const Key('btn_request_assistance'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.handyman_outlined, size: 16),
              label: const Text('REQUEST ASSISTANCE'),
              onPressed: _showAssistanceDialog,
            );

            final findingBtn = OutlinedButton.icon(
              key: const Key('btn_report_finding'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              icon: const Icon(Icons.search, size: 16),
              label: const Text('REPORT ADDITIONAL FINDING'),
              onPressed: _showAdditionalFindingDialog,
            );

            if (isNarrow) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [assistBtn, const SizedBox(height: 10), findingBtn],
              );
            }

            return Row(
              children: [
                Expanded(child: assistBtn),
                const SizedBox(width: 12),
                Expanded(child: findingBtn),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _openRequestPartDialog() async {
    if (_task == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    String qtyText = '1';
    String notesText = '';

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

    String selectedPartId = catalog.first['id'] as String;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          backgroundColor: isDark
              ? AppColors.surfaceDark
              : AppColors.surfaceLight,
          title: Text(
            'REQUEST FLOOR PART',
            style: AppTypography.headlineSmall(
              color: isDark
                  ? AppColors.textPrimaryDark
                  : AppColors.graphitePrimary,
            ).copyWith(fontWeight: FontWeight.w700),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Select Part from Warehouse Catalog:',
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedPartId,
                  dropdownColor: isDark
                      ? AppColors.surfaceDark
                      : AppColors.surfaceLight,
                  isExpanded: true,
                  items: catalog.map((p) {
                    final sku = p['sku'] ?? '';
                    final name = p['name'] ?? '';
                    final unit = p['unit_of_measurement'] ?? 'pcs';
                    int avail = 0;
                    if (p['inventory_balances'] != null) {
                      if (p['inventory_balances'] is List &&
                          (p['inventory_balances'] as List).isNotEmpty) {
                        avail =
                            ((p['inventory_balances'] as List)
                                        .first['quantity_available']
                                    as num?)
                                ?.toInt() ??
                            0;
                      } else if (p['inventory_balances'] is Map) {
                        avail =
                            (p['inventory_balances']['quantity_available']
                                    as num?)
                                ?.toInt() ??
                            0;
                      }
                    }
                    return DropdownMenuItem<String>(
                      value: p['id'] as String,
                      child: Text(
                        '[$sku] $name (Avail: $avail $unit)',
                        style: const TextStyle(fontSize: 13),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedPartId = val);
                    }
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  key: const Key('input_request_part_qty'),
                  initialValue: qtyText,
                  onChanged: (v) => qtyText = v,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Quantity Required',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('input_request_part_notes'),
                  initialValue: notesText,
                  onChanged: (v) => notesText = v,
                  decoration: const InputDecoration(
                    labelText: 'Reason / Specifics (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              key: const Key('btn_submit_part_request'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final qty = int.tryParse(qtyText.trim()) ?? 0;
                if (qty <= 0) {
                  showPitErrorDialog(
                    ctx,
                    title: 'INVALID QUANTITY',
                    message: 'Quantity must be at least 1 unit.',
                  );
                  return;
                }
                Navigator.pop(ctx);
                final taskId = _task!.id;
                try {
                  await _partOpsRepo.requestPart(
                    taskId: taskId,
                    partId: selectedPartId,
                    quantity: qty,
                    notes: notesText.trim().isEmpty ? null : notesText.trim(),
                  );
                  if (!mounted) return;
                  await _loadTask(overrideTaskId: taskId);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context)
                    ..clearSnackBars()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Part request dispatched to workshop inventory.',
                        ),
                        backgroundColor: AppColors.success,
                      ),
                    );
                } catch (e) {
                  if (!mounted) return;
                  showPitErrorDialog(
                    context,
                    title: 'PART REQUEST FAILED',
                    message: e.toString().replaceAll('Exception: ', ''),
                    hint: 'Check that active service order is open and stock is available.',
                  );
                }
              },
              child: const Text('SUBMIT REQUEST'),
            ),
          ],
        ),
      ),
    );
  }

  List<Map<String, dynamic>> _computeRemainingIssuedParts() {
    final task = _task;
    if (task == null) return const [];

    final issuedByPart = <String, int>{};
    final metaByPart = <String, Map<String, String>>{};

    for (final req in _partRequests) {
      if (req.taskId != task.id) continue;
      if (req.status != 'fulfilled' && req.status != 'partially_fulfilled') {
        continue;
      }
      if (req.quantityFulfilled <= 0) continue;

      issuedByPart[req.partId] =
          (issuedByPart[req.partId] ?? 0) + req.quantityFulfilled;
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
      if (c.taskId != task.id) continue;
      recordedByPart[c.partId] =
          (recordedByPart[c.partId] ?? 0) + c.quantityIssued;
    }

    final result = <Map<String, dynamic>>[];
    for (final entry in issuedByPart.entries) {
      final partId = entry.key;
      final issued = entry.value;
      final recorded = recordedByPart[partId] ?? 0;
      final remaining = issued - recorded;
      if (remaining > 0) {
        final meta = metaByPart[partId]!;
        result.add({
          'id': partId,
          'name': meta['name']!,
          'sku': meta['sku']!,
          'unit': meta['unit']!,
          'issued': issued,
          'recorded': recorded,
          'remaining': remaining,
        });
      }
    }
    return result;
  }

  Future<void> _openRecordConsumptionDialog() async {
    if (_task == null) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final eligibleParts = _computeRemainingIssuedParts();

    String? selectedPartId =
        eligibleParts.isNotEmpty ? eligibleParts.first['id'] as String : null;
    String consumedText = eligibleParts.isNotEmpty ? '1' : '0';
    String returnedText = '0';
    String? validationError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (_, setDialogState) {
          final selectedPart = eligibleParts.isEmpty
              ? null
              : eligibleParts.firstWhere(
                  (p) => p['id'] == selectedPartId,
                  orElse: () => eligibleParts.first,
                );
          final remaining = (selectedPart?['remaining'] as int?) ?? 0;
          final unit = (selectedPart?['unit'] as String?) ?? 'pcs';

          return AlertDialog(
            backgroundColor: isDark
                ? AppColors.surfaceDark
                : AppColors.surfaceLight,
            title: Text(
              'RECORD CONSUMPTION & RETURN',
              style: AppTypography.headlineSmall(
                color: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
            content: SingleChildScrollView(
              child: eligibleParts.isEmpty
                  ? Container(
                      key: const Key('notice_no_unrecorded_parts'),
                      padding: AppSpacing.p12,
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: AppSpacing.roundedSmall,
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            color: AppColors.warning,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'No unrecorded issued parts available for this task. Request and wait for Admin issuance first.',
                              style: AppTypography.bodyMedium(
                                color: isDark
                                    ? AppColors.textPrimaryDark
                                    : AppColors.graphitePrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Select Part:',
                          style: AppTypography.bodySmall(
                            color: isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          key: const Key('dropdown_consume_part'),
                          initialValue: selectedPartId,
                          dropdownColor: isDark
                              ? AppColors.surfaceDark
                              : AppColors.surfaceLight,
                          isExpanded: true,
                          items: eligibleParts.map((p) {
                            final sku = p['sku'] ?? '';
                            final name = p['name'] ?? '';
                            final pUnit = p['unit'] ?? 'pcs';
                            final pRemaining = p['remaining'] as int;
                            return DropdownMenuItem<String>(
                              value: p['id'] as String,
                              child: Text(
                                '[$sku] $name ($pRemaining $pUnit)',
                                style: const TextStyle(fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setDialogState(() {
                                selectedPartId = val;
                                validationError = null;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.info.withValues(alpha: 0.12),
                            borderRadius: AppSpacing.roundedSmall,
                            border: Border.all(
                              color: AppColors.info.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Remaining issued: $remaining',
                                key: const Key('text_remaining_issued'),
                                style: AppTypography.telemetrySmall(
                                  color: isDark
                                      ? AppColors.infoDark
                                      : AppColors.info,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                unit,
                                style: AppTypography.bodySmall(
                                  color: isDark
                                      ? AppColors.textSecondaryDark
                                      : AppColors.textSecondaryLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('input_consumed_qty'),
                          initialValue: consumedText,
                          onChanged: (v) {
                            consumedText = v;
                            if (validationError != null) {
                              setDialogState(() => validationError = null);
                            }
                          },
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Units Consumed / Installed',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('input_returned_qty'),
                          initialValue: returnedText,
                          onChanged: (v) {
                            returnedText = v;
                            if (validationError != null) {
                              setDialogState(() => validationError = null);
                            }
                          },
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Units Unused / Returned to Stock',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        if (validationError != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            key: const Key('text_consumption_validation_error'),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.12),
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: AppColors.danger.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              validationError!,
                              style: AppTypography.bodySmall(
                                color: AppColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                key: const Key('btn_submit_part_consumption'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
                onPressed: eligibleParts.isEmpty || selectedPartId == null
                    ? null
                    : () async {
                        final consumed =
                            int.tryParse(consumedText.trim()) ?? -1;
                        final returned =
                            int.tryParse(returnedText.trim()) ?? -1;
                        if (consumed < 0 ||
                            returned < 0 ||
                            (consumed + returned) <= 0) {
                          setDialogState(() {
                            validationError =
                                'Consumed and returned must be non-negative with at least 1 unit recorded.';
                          });
                          return;
                        }
                        if ((consumed + returned) > remaining) {
                          setDialogState(() {
                            validationError =
                                'Total recorded (${consumed + returned}) exceeds remaining issued ($remaining).';
                          });
                          return;
                        }
                        final partId = selectedPartId!;
                        Navigator.pop(ctx);
                        final taskId = _task!.id;
                        try {
                          await _partOpsRepo.consumeAndReturnParts(
                            taskId: taskId,
                            partId: partId,
                            consumedQty: consumed,
                            returnedQty: returned,
                          );
                          if (!mounted) return;
                          await _loadTask(overrideTaskId: taskId);
                          if (!mounted) return;
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Recorded $consumed consumed, $returned returned.',
                                ),
                                backgroundColor: AppColors.success,
                              ),
                            );
                        } catch (e) {
                          if (!mounted) return;
                          showPitErrorDialog(
                            context,
                            title: 'RECORD CONSUMPTION FAILED',
                            message: e.toString().replaceAll('Exception: ', ''),
                            hint:
                                'Ensure returned and consumed amounts do not exceed issued quantities.',
                          );
                        }
                      },
                child: const Text('CONFIRM USAGE'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPartsSection(bool isDark, Color textColor) {
    final isCompleted = _task?.isCompleted ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text(
              'PARTS & MATERIALS',
              style: AppTypography.labelLarge(color: textColor)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
            if (!isCompleted)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('btn_request_part'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.add_shopping_cart, size: 14),
                    label: const Text(
                      'REQUEST PART',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _openRequestPartDialog,
                  ),
                  OutlinedButton.icon(
                    key: const Key('btn_open_part_consumption_dialog'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                    icon: const Icon(Icons.check_box_outlined, size: 14),
                    label: const Text(
                      'RECORD USAGE',
                      style: TextStyle(fontSize: 12),
                    ),
                    onPressed: _openRecordConsumptionDialog,
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_partRequests.isEmpty && _consumptions.isEmpty)
          PitCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No parts requested or consumed for this operation.',
                style: TextStyle(
                  color: isDark
                      ? AppColors.textMutedDark
                      : AppColors.textMutedLight,
                ),
              ),
            ),
          ),
        if (_partRequests.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'FLOOR REQUESTS',
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ..._partRequests.map((req) {
            Color statusColor = AppColors.warning;
            if (req.isFulfilled) statusColor = AppColors.success;
            if (req.isRejected) statusColor = AppColors.accentRed;

            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: PitCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            req.partName ?? req.partSku ?? 'Part ${req.partId}',
                            style: AppTypography.labelMedium(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'SKU: ${req.partSku ?? "-"} • Qty: ${req.quantityRequested} ${req.partUnit ?? "pcs"} (Fulfilled: ${req.quantityFulfilled})',
                            style: AppTypography.bodySmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          if (req.notes != null && req.notes!.isNotEmpty)
                            Text(
                              'Note: ${req.notes}',
                              style: TextStyle(
                                fontSize: 11,
                                fontStyle: FontStyle.italic,
                                color: isDark
                                    ? AppColors.textMutedDark
                                    : AppColors.textMutedLight,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(
                      label: req.status.replaceAll('_', ' ').toUpperCase(),
                      color: statusColor,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
        if (_consumptions.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              'RECORDED CONSUMPTION',
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ).copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          ..._consumptions.map((c) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: PitCard(
                accentBorderLeft: AppColors.info,
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.partName ?? c.partSku ?? 'Part ${c.partId}',
                            style: AppTypography.labelMedium(color: textColor)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Consumed: ${c.quantityConsumed} ${c.partUnit ?? "pcs"} • Returned: ${c.quantityReturned} ${c.partUnit ?? "pcs"}',
                            style: AppTypography.bodySmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      CurrencyFormatter.formatIdr(c.totalCostCents),
                      style: AppTypography.telemetrySmall(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ],
    );
  }
}
