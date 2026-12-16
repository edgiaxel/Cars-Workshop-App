import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/mechanic_home_cards.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/models/service_order_task_model.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Mechanic Home & Assigned Operations Queue (Route: [RoutePaths.mechanic]).
///
/// Loads pending/completed inspections and assigned repair tasks, refreshes on
/// realtime events, and renders KPIs + work cards from [mechanic_home_cards.dart].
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
    return (fallback != null && fallback.isNotEmpty) ? fallback : null;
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

  Future<void> _loadWorkQueue({bool silent = false}) async {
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

      // Unassigned inspections (mechanic_id IS NULL) return service_orders=null due to RLS
      // until claimed by the mechanic, so keep rows with a null join.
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

      final results = await Future.wait<dynamic>([
        inspFuture,
        _operationsRepo.fetchTasksForMechanic(mechanicId),
      ]);

      final rawInspections = (results[0] as List<Map<String, dynamic>>).where((row) {
        final status = (row['status'] as String? ?? '').toLowerCase();
        if (status == 'completed' || status == 'reviewed') {
          return row['mechanic_id'] == mechanicId;
        }
        return true;
      }).toList();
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
    // Auto-refresh quietly when a realtime workshop assignment arrives.
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (previous, next) {
        if (next > 0 && next != previous) _loadWorkQueue(silent: true);
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final auth = ref.watch(authNotifierProvider);
    final mechanicName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final activeInspections = _inspections.where((r) => !_isCompletedInspection(r)).toList();
    final completedInspections = _inspections.where(_isCompletedInspection).toList();
    final activeTasks = _tasks.where((t) => !t.isCompleted).toList();
    final completedTasks = _tasks.where((t) => t.isCompleted).toList();
    final inProgressCount = activeTasks.where((t) => t.isInProgress).length;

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
      telemetryNotice: '${activeInspections.length} INSPECTIONS • ${activeTasks.length} OPEN TASKS',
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
              ? _buildErrorState(textColor)
              : RefreshIndicator(
                  onRefresh: _loadWorkQueue,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 18.0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 960),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            MechanicKpiRow(
                              inspectionsCount: activeInspections.length,
                              openTasksCount: activeTasks.length,
                              inProgressCount: inProgressCount,
                              completedCount: completedTasks.length,
                            ),
                            if (activeInspections.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              PendingInspectionBanner(activeInspections: activeInspections),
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
                            if (activeInspections.isEmpty)
                              _buildEmptyRowCard(
                                Icons.fact_check_outlined,
                                'No pending vehicle inspections queued right now.',
                                mutedColor,
                              )
                            else
                              ...activeInspections.map((row) => MechanicInspectionCard(
                                    row: row,
                                    templateName: _extractInspectionTemplateName(row),
                                  )),
                            if (completedInspections.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildExpansionSection(
                                tileKey: const Key('section_completed_inspections'),
                                title: 'COMPLETED INSPECTIONS (${completedInspections.length})',
                                mutedColor: mutedColor,
                                children: completedInspections
                                    .map((row) => MechanicInspectionCard(
                                          row: row,
                                          templateName: _extractInspectionTemplateName(row),
                                          isCompleted: true,
                                        ))
                                    .toList(),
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
                            if (_tasks.isEmpty)
                              _buildEmptyRowCard(
                                Icons.build_circle_outlined,
                                'No repair operations assigned to your bay yet.',
                                mutedColor,
                              )
                            else if (activeTasks.isEmpty)
                              _buildEmptyRowCard(
                                Icons.check_circle_outline,
                                'No active repair operations queued right now.',
                                mutedColor,
                              )
                            else
                              ...activeTasks.map((task) => MechanicTaskCard(
                                    task: task,
                                    currentMechanicId: _currentMechanicId,
                                    templateName: _templateNamesByOrderId[task.serviceOrderId],
                                  )),
                            if (completedTasks.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              _buildExpansionSection(
                                tileKey: const Key('section_completed_operations'),
                                title: 'COMPLETED OPERATIONS (${completedTasks.length})',
                                mutedColor: mutedColor,
                                children: completedTasks
                                    .map((task) => MechanicTaskCard(
                                          task: task,
                                          currentMechanicId: _currentMechanicId,
                                          templateName: _templateNamesByOrderId[task.serviceOrderId],
                                        ))
                                    .toList(),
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

  Widget _buildErrorState(Color textColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: PitCard(
          accentBorderLeft: AppColors.danger,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 38),
              const SizedBox(height: 8),
              Text(_errorMessage!, textAlign: TextAlign.center, style: AppTypography.bodyMedium(color: textColor)),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _loadWorkQueue,
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyRowCard(IconData icon, String message, Color mutedColor) {
    return PitCard(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
        child: Row(
          children: [
            Icon(icon, color: mutedColor, size: 24),
            const SizedBox(width: 12),
            Expanded(child: Text(message, style: AppTypography.bodyMedium(color: mutedColor))),
          ],
        ),
      ),
    );
  }

  Widget _buildExpansionSection({
    required Key tileKey,
    required String title,
    required Color mutedColor,
    required List<Widget> children,
  }) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        key: tileKey,
        initiallyExpanded: true,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 6),
        title: Text(
          title,
          style: AppTypography.labelLarge(color: mutedColor, fontWeight: FontWeight.w700),
        ),
        children: children,
      ),
    );
  }
}
