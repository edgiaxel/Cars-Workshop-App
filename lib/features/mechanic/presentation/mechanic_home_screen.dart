import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Live Mechanic Home & Assigned Operations Queue.
class MechanicHomeScreen extends ConsumerStatefulWidget {
  const MechanicHomeScreen({
    super.key,
    this.initialInspections,
    this.initialTasks,
    this.operationsRepository,
    this.mechanicIdOverride,
    this.initialTemplateNamesByOrderId,
  });

  final List<Map<String, dynamic>>? initialInspections;
  final List<ServiceOrderTaskModel>? initialTasks;
  final ServiceOperationsRepository? operationsRepository;
  final String? mechanicIdOverride;
  final Map<String, String>? initialTemplateNamesByOrderId;

  @override
  ConsumerState<MechanicHomeScreen> createState() => _MechanicHomeScreenState();
}

class _MechanicHomeScreenState extends ConsumerState<MechanicHomeScreen> {
  late final ServiceOperationsRepository _operationsRepo =
      widget.operationsRepository ?? ServiceOperationsRepository();

  bool _isLoading = true;
  String? _errorMessage;
  List<Map<String, dynamic>> _inspections = [];
  List<ServiceOrderTaskModel> _tasks = [];
  Map<String, String> _templateNamesByOrderId = {};

  @override
  void initState() {
    super.initState();
    _templateNamesByOrderId = Map<String, String>.from(
      widget.initialTemplateNamesByOrderId ?? const {},
    );
    if (widget.initialInspections != null || widget.initialTasks != null) {
      _inspections = List.from(widget.initialInspections ?? const []);
      _tasks = List.from(widget.initialTasks ?? const []);
      _seedTemplateNamesFromInspections(_inspections);
      _isLoading = false;
    } else {
      _loadWorkQueue();
    }
  }

  void _seedTemplateNamesFromInspections(List<Map<String, dynamic>> rows) {
    for (final row in rows) {
      final orderId = row['service_order_id'] as String?;
      if (orderId == null || orderId.isEmpty) continue;
      final name = _extractInspectionTemplateName(row);
      if (name != null && name.isNotEmpty) {
        _templateNamesByOrderId[orderId] = name;
      }
    }
  }

  String? _extractInspectionTemplateName(Map<String, dynamic> row) {
    final direct = (row['template_name'] as String?)?.trim();
    if (direct != null && direct.isNotEmpty) return direct;
    final so = row['service_orders'] as Map<String, dynamic>?;
    final tplMap = so?['service_templates'];
    if (tplMap is Map) {
      final tplName = (tplMap['name'] as String?)?.trim();
      if (tplName != null && tplName.isNotEmpty) return tplName;
    }
    final fallback = (so?['service_template_name'] as String?)?.trim();
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return null;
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

  Future<void> _loadWorkQueue({bool silent = false}) async {
    final client = _tryGetClient();
    if (client == null && widget.operationsRepository == null) {
      if (mounted && !silent) {
        setState(() => _isLoading = false);
      }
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

      if (mechanicId.isEmpty) {
        if (mounted) {
          setState(() {
            _inspections = [];
            _tasks = [];
            _isLoading = false;
          });
        }
        return;
      }

      // Unassigned inspections (mechanic_id IS NULL) will return service_orders=null
      // due to RLS until claimed by the mechanic, so never discard rows with null join.
      final Future<List<Map<String, dynamic>>> inspFuture = client == null
          ? Future.value(List<Map<String, dynamic>>.from(widget.initialInspections ?? const []))
          : client
              .from('inspections')
              .select(
                'id, service_order_id, mechanic_id, status, summary, template_id, template_name, checklist_schema, created_at, '
                'service_orders(id, order_number, status, assigned_bay, customer_complaint, service_template_id, workflow_mode, '
                'service_templates(name), vehicles(license_plate, make, model, year), customers(full_name))',
              )
              .inFilter('status', ['assigned', 'in_progress', 'completed', 'reviewed'])
              .or('mechanic_id.is.null,mechanic_id.eq.$mechanicId')
              .order('created_at', ascending: false)
              .then((r) => List<Map<String, dynamic>>.from(r as List));

      final tasksFuture = _operationsRepo.fetchTasksForMechanic(mechanicId);

      final results = await Future.wait<dynamic>([
        inspFuture,
        tasksFuture,
      ]);
      final rawInspections = (results[0] as List<Map<String, dynamic>>)
          .where((row) {
            final status = (row['status'] as String? ?? '').toLowerCase();
            final rowMech = row['mechanic_id'] as String?;
            if (status == 'completed' || status == 'reviewed') {
              return rowMech == mechanicId;
            }
            return true;
          })
          .toList();
      final loadedTasks = results[1] as List<ServiceOrderTaskModel>;

      final templateLookup = Map<String, String>.from(
        widget.initialTemplateNamesByOrderId ?? const {},
      );
      for (final row in rawInspections) {
        final orderId = row['service_order_id'] as String?;
        final name = _extractInspectionTemplateName(row);
        if (orderId != null && orderId.isNotEmpty && name != null && name.isNotEmpty) {
          templateLookup[orderId] = name;
        }
      }

      if (client != null && loadedTasks.isNotEmpty) {
        final missingOrderIds = loadedTasks
            .map((t) => t.serviceOrderId)
            .where((id) => id.isNotEmpty && !templateLookup.containsKey(id))
            .toSet()
            .toList();
        if (missingOrderIds.isNotEmpty) {
          try {
            final orderRows = await client
                .from('service_orders')
                .select('id, service_templates(name)')
                .inFilter('id', missingOrderIds);
            for (final o in (orderRows as List)) {
              final map = o as Map<String, dynamic>;
              final oid = map['id'] as String?;
              final tpl = map['service_templates'];
              final tName = tpl is Map ? (tpl['name'] as String?)?.trim() : null;
              if (oid != null && tName != null && tName.isNotEmpty) {
                templateLookup[oid] = tName;
              }
            }
          } catch (_) {}
        }
      }

      if (!mounted) return;
      setState(() {
        _inspections = rawInspections;
        _tasks = loadedTasks;
        _templateNamesByOrderId = templateLookup;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _errorMessage = 'Failed to load work queue: $e';
          _isLoading = false;
        });
      }
    }
  }

  bool _isCompletedInspection(Map<String, dynamic> row) {
    final status = (row['status'] as String? ?? '').toLowerCase();
    return status == 'completed' || status == 'reviewed';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) {
          _loadWorkQueue(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final auth = ref.watch(authNotifierProvider);
    final mechanicName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final activeInspections =
        _inspections.where((r) => !_isCompletedInspection(r)).toList();
    final completedInspections =
        _inspections.where(_isCompletedInspection).toList();
    final activeTasks = _tasks.where((t) => !t.isCompleted).toList();
    final completedTasks = _tasks.where((t) => t.isCompleted).toList();

    final assignedCount = activeTasks.length;
    final inProgressCount = activeTasks.where((t) => t.isInProgress).length;
    final completedCount = completedTasks.length;

    return ResponsiveRoleScaffold(
      roleTitle: 'Mechanic Telemetry',
      userName: mechanicName,
      userSubtitle: 'Workshop Technician',
      currentIndex: 0,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.mechanicNavItems,
        i,
        currentIndex: 0,
      ),
      navItems: RoleNavigation.mechanicNavItems,
      telemetryNotice:
          '${activeInspections.length} INSPECTIONS • $assignedCount OPEN TASKS',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('btn_refresh_mechanic_home'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Work Queue',
          onPressed: _loadWorkQueue,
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
                            size: 38,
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
                            onPressed: _loadWorkQueue,
                            icon: const Icon(Icons.refresh),
                            label: const Text('RETRY'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadWorkQueue,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16.0,
                      vertical: 18.0,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildKpiRow(
                              isDark,
                              textColor,
                              mutedColor,
                              activeInspections.length,
                              assignedCount,
                              inProgressCount,
                              completedCount,
                            ),
                            if (activeInspections.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildPendingInspectionBanner(
                                isDark,
                                textColor,
                                mutedColor,
                                activeInspections,
                              ),
                            ],
                            const SizedBox(height: 20),
                            Text(
                              'VEHICLE INSPECTIONS (${activeInspections.length})',
                              key: const Key('section_active_inspections'),
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildInspectionsSection(
                              isDark,
                              textColor,
                              mutedColor,
                              activeInspections,
                            ),
                            if (completedInspections.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildCompletedInspectionsSection(
                                isDark,
                                textColor,
                                mutedColor,
                                completedInspections,
                              ),
                            ],
                            const SizedBox(height: 24),
                            Text(
                              'ACTIVE REPAIR OPERATIONS (${activeTasks.length})',
                              key: const Key('section_active_operations'),
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildActiveTasksSection(
                              isDark,
                              textColor,
                              mutedColor,
                              activeTasks,
                            ),
                            if (completedTasks.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildCompletedOperationsSection(
                                isDark,
                                textColor,
                                mutedColor,
                                completedTasks,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
    );
  }

  Widget _buildKpiRow(
    bool isDark,
    Color textColor,
    Color mutedColor,
    int inspectionsCount,
    int openTasksCount,
    int inProgressCount,
    int completedCount,
  ) {
    final cards = [
      ('PENDING INSPECTIONS', '$inspectionsCount', AppColors.warning),
      ('ASSIGNED TASKS', '$openTasksCount', AppColors.info),
      ('IN PROGRESS', '$inProgressCount', AppColors.accentRed),
      ('COMPLETED TASKS', '$completedCount', AppColors.success),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 640 ? 4 : 2;
        final width = (constraints.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: cards.map((c) {
            return SizedBox(
              width: width,
              child: PitCard(
                accentBorderLeft: c.$3,
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.$1,
                      style: AppTypography.labelSmall(color: mutedColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.$2,
                      style: AppTypography.telemetryLarge(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildPendingInspectionBanner(
    bool isDark,
    Color textColor,
    Color mutedColor,
    List<Map<String, dynamic>> activeInspections,
  ) {
    final first = activeInspections.first;
    final firstId = first['id'] as String? ?? '';
    final firstOrderId = first['service_order_id'] as String? ?? '';
    final count = activeInspections.length;

    return PitCard(
      key: const Key('banner_pending_inspections'),
      accentBorderLeft: AppColors.warning,
      color: AppColors.warning.withValues(alpha: 0.12),
      borderColor: AppColors.warning.withValues(alpha: 0.4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.fact_check_outlined,
                color: AppColors.warning,
                size: 22,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$count PENDING VEHICLE ${count == 1 ? "INSPECTION" : "INSPECTIONS"}',
                      style: AppTypography.labelMedium(
                        color: textColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Tap to open inspection diagnostics right away.',
                      style: AppTypography.bodySmall(color: mutedColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          ElevatedButton.icon(
            key: const Key('btn_quick_go_inspection'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
              shape: RoundedRectangleBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
            ),
            onPressed: () {
              if (firstId.isNotEmpty && firstOrderId.isNotEmpty) {
                context.go(
                  '${RoutePaths.mechanicInspection}?orderId=$firstOrderId&inspectionId=$firstId',
                );
              } else {
                context.go(RoutePaths.mechanicInspection);
              }
            },
            icon: const Icon(Icons.play_arrow, size: 18),
            label: const Text('OPEN INSPECTION'),
          ),
        ],
      ),
    );
  }

  Widget _buildInspectionsSection(
    bool isDark,
    Color textColor,
    Color mutedColor,
    List<Map<String, dynamic>> activeInspections,
  ) {
    if (activeInspections.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.fact_check_outlined, color: mutedColor, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No pending vehicle inspections queued right now.',
                  style: AppTypography.bodyMedium(color: mutedColor),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: activeInspections
          .map((row) => _buildInspectionCard(row, isDark, textColor, mutedColor))
          .toList(),
    );
  }

  Widget _buildCompletedInspectionsSection(
    bool isDark,
    Color textColor,
    Color mutedColor,
    List<Map<String, dynamic>> completedInspections,
  ) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: const Key('section_completed_inspections'),
        initiallyExpanded: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 6),
        title: Text(
          'COMPLETED INSPECTIONS (${completedInspections.length})',
          style: AppTypography.labelLarge(
            color: mutedColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: completedInspections
            .map(
              (row) => _buildInspectionCard(
                row,
                isDark,
                textColor,
                mutedColor,
                isCompleted: true,
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildInspectionCard(
    Map<String, dynamic> row,
    bool isDark,
    Color textColor,
    Color mutedColor, {
    bool isCompleted = false,
  }) {
    final inspId = row['id'] as String? ?? '';
    final serviceOrderId = row['service_order_id'] as String? ?? '';
    final isUnassigned = row['mechanic_id'] == null;
    final statusRaw = (row['status'] as String? ?? 'assigned').toLowerCase();
    final so = row['service_orders'] as Map<String, dynamic>?;
    final vehicle = so?['vehicles'] as Map<String, dynamic>?;
    final customer = so?['customers'] as Map<String, dynamic>?;
    final inspNote = (row['summary'] as String? ?? '').trim();
    final templateName = _extractInspectionTemplateName(row);
    final schemaList = row['checklist_schema'] is List
        ? (row['checklist_schema'] as List)
        : null;
    final templatePillLabel = templateName != null && templateName.isNotEmpty
        ? (schemaList != null && schemaList.isNotEmpty
            ? '$templateName (${schemaList.length} checks)'
            : templateName)
        : null;

    final titleText = so == null
        ? (isCompleted
            ? 'Completed Vehicle Inspection'
            : 'Pending Vehicle Inspection (Unassigned)')
        : '${so['order_number'] ?? 'Service Order'} • ${vehicle?['make'] ?? ''} ${vehicle?['model'] ?? ''}'
            .trim();

    final subtitleParts = <String>[
      if (vehicle?['license_plate'] != null)
        'Plate: ${vehicle!['license_plate']}',
      if (customer?['full_name'] != null) 'Owner: ${customer!['full_name']}',
      if (so?['assigned_bay'] != null) 'Bay: ${so!['assigned_bay']}',
      if (so?['customer_complaint'] != null)
        'Complaint: ${so!['customer_complaint']}',
      if (inspNote.isNotEmpty) 'Note: $inspNote',
      if (so == null && !isCompleted)
        'Tap Claim & Inspect to open full vehicle telemetry & diagnostic sheet.',
    ];

    final StatusBadgeType statusType;
    final String statusLabel;
    if (isCompleted) {
      statusType = StatusBadgeType.success;
      statusLabel = statusRaw == 'reviewed' ? 'REVIEWED' : 'COMPLETED';
    } else if (isUnassigned) {
      statusType = StatusBadgeType.warning;
      statusLabel = 'AWAITING CLAIM';
    } else {
      statusType = StatusBadgeType.inProgress;
      statusLabel = statusRaw == 'in_progress' ? 'IN PROGRESS' : 'ASSIGNED';
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PitCard(
        accentBorderLeft: isCompleted
            ? AppColors.success
            : (isUnassigned ? AppColors.warning : AppColors.info),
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
                  titleText,
                  style: AppTypography.headlineSmall(color: textColor),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusBadge(
                      label: isUnassigned
                          ? 'UNASSIGNED (CLAIM)'
                          : 'ASSIGNED TO YOU',
                      type: isUnassigned
                          ? StatusBadgeType.warning
                          : StatusBadgeType.info,
                    ),
                    StatusBadge(
                      label: statusLabel,
                      type: statusType,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              subtitleParts.join(' • '),
              style: AppTypography.bodySmall(color: mutedColor),
            ),
            if (templatePillLabel != null) ...[
              const SizedBox(height: 8),
              _buildTemplatePill(
                key: Key('badge_inspection_template_$inspId'),
                label: templatePillLabel,
                isDark: isDark,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              key: Key('btn_inspect_$inspId'),
              style: ElevatedButton.styleFrom(
                backgroundColor: isCompleted
                    ? (isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.graphitePrimary)
                    : AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: Icon(
                isCompleted
                    ? Icons.visibility_outlined
                    : (isUnassigned ? Icons.assignment_ind : Icons.play_arrow),
                size: 18,
              ),
              label: Text(
                isCompleted
                    ? 'VIEW INSPECTION'
                    : (isUnassigned ? 'CLAIM & INSPECT' : 'CONTINUE INSPECTION'),
              ),
              onPressed: () {
                context.go(
                  '${RoutePaths.mechanicInspection}?orderId=$serviceOrderId&inspectionId=$inspId',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActiveTasksSection(
    bool isDark,
    Color textColor,
    Color mutedColor,
    List<ServiceOrderTaskModel> activeTasks,
  ) {
    if (_tasks.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.build_circle_outlined, color: mutedColor, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No repair operations assigned to your bay yet.',
                  style: AppTypography.bodyMedium(color: mutedColor),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (activeTasks.isEmpty) {
      return PitCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline, color: mutedColor, size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'No active repair operations queued right now.',
                  style: AppTypography.bodyMedium(color: mutedColor),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final currentMechId = _currentMechanicId;
    return Column(
      children: activeTasks
          .map(
            (task) => _buildTaskCard(
              task,
              isDark,
              textColor,
              mutedColor,
              currentMechId,
            ),
          )
          .toList(),
    );
  }

  Widget _buildCompletedOperationsSection(
    bool isDark,
    Color textColor,
    Color mutedColor,
    List<ServiceOrderTaskModel> completedTasks,
  ) {
    final currentMechId = _currentMechanicId;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: const Key('section_completed_operations'),
        initiallyExpanded: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 6),
        title: Text(
          'COMPLETED OPERATIONS (${completedTasks.length})',
          style: AppTypography.labelLarge(
            color: mutedColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        children: completedTasks
            .map(
              (task) => _buildTaskCard(
                task,
                isDark,
                textColor,
                mutedColor,
                currentMechId,
              ),
            )
            .toList(),
      ),
    );
  }

  Widget _buildTaskCard(
    ServiceOrderTaskModel task,
    bool isDark,
    Color textColor,
    Color mutedColor,
    String currentMechId,
  ) {
    Color statusColor = AppColors.info;
    if (task.isCompleted) statusColor = AppColors.success;
    if (task.isInProgress) statusColor = AppColors.accentRed;
    if (task.isPaused) statusColor = AppColors.warning;

    Color priorityColor = AppColors.info;
    if (task.priority == TaskPriority.urgent) {
      priorityColor = AppColors.danger;
    } else if (task.priority == TaskPriority.high) {
      priorityColor = AppColors.warning;
    } else if (task.priority == TaskPriority.low) {
      priorityColor = mutedColor;
    }

    final doneChecks = task.checklists.where((c) => c.isCompleted).length;
    final totalChecks = task.checklists.length;
    final isHelperTask =
        currentMechId.isNotEmpty &&
        task.assignedMechanicId != null &&
        task.assignedMechanicId != currentMechId;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PitCard(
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
                  task.title,
                  style: AppTypography.headlineSmall(color: textColor),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusBadge(
                      label: 'PRIORITY: ${task.priority.name.toUpperCase()}',
                      color: priorityColor,
                    ),
                    StatusBadge(
                      label: task.status.label.toUpperCase(),
                      color: statusColor,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              [
                if (task.orderNumber != null) task.orderNumber!,
                if (task.vehiclePlate != null) task.vehiclePlate!,
                if (task.vehicleModel != null) task.vehicleModel!,
                'Est: ${task.estimatedDurationMinutes}m',
                '$doneChecks / $totalChecks checks done',
                if (isHelperTask)
                  'Team Support${task.assignedMechanicName != null ? " (Lead: ${task.assignedMechanicName})" : ""}',
              ].join(' • '),
              style: AppTypography.bodySmall(color: mutedColor),
            ),
            if (task.description != null &&
                task.description!.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                task.description!,
                style: AppTypography.bodySmall(color: textColor),
              ),
            ],
            if (_templateNamesByOrderId[task.serviceOrderId] != null &&
                _templateNamesByOrderId[task.serviceOrderId]!.isNotEmpty) ...[
              const SizedBox(height: 8),
              _buildTemplatePill(
                key: Key('badge_task_template_${task.id}'),
                label: _templateNamesByOrderId[task.serviceOrderId]!,
                isDark: isDark,
              ),
            ],
            const SizedBox(height: 12),
            ElevatedButton.icon(
              key: Key('btn_open_task_${task.id}'),
              style: ElevatedButton.styleFrom(
                backgroundColor: task.isCompleted
                    ? (isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.graphitePrimary)
                    : AppColors.accentRed,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: Icon(
                task.status == TaskStatus.assigned ||
                        task.status == TaskStatus.pending
                    ? Icons.play_arrow
                    : Icons.build_outlined,
                size: 18,
              ),
              label: Text(
                task.isCompleted ? 'VIEW WORKSPACE' : 'OPEN WORKSPACE',
              ),
              onPressed: () {
                context.go(
                  '${RoutePaths.mechanicOperation}?taskId=${task.id}',
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTemplatePill({
    Key? key,
    required String label,
    required bool isDark,
  }) {
    final color = isDark ? AppColors.infoDark : AppColors.info;
    return Container(
      key: key,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.layers_outlined, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: AppTypography.labelSmall(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
