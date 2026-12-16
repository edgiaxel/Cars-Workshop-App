import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/customize_checklist_sheet.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/inspection_workspace_cards.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../shared/widgets/pit_card.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../inspections/data/models/inspection_finding_model.dart';
import '../../inspections/data/models/inspection_model.dart';
import '../../inspections/data/models/service_order_telemetry.dart';
import '../../inspections/data/repositories/inspection_repository.dart';

export 'widgets/inspection_workspace_cards.dart' show kStandardInspectionCategories;

/// Mechanic Inspection Workspace screen (Route: [RoutePaths.mechanicInspection]).
///
/// Supports claiming unassigned inspections, customizing checklist scope via
/// [CustomizeChecklistSheet], evaluating multi-point findings using cards in
/// [inspection_workspace_cards.dart], and submitting to estimate-pending state.
class InspectionWorkspaceScreen extends ConsumerStatefulWidget {
  const InspectionWorkspaceScreen({
    super.key,
    this.serviceOrderId,
    this.inspectionId,
    this.initialTelemetry,
    this.repository,
    this.templateRepository,
    this.mechanicIdOverride,
    this.onClaimInspection,
  });

  final String? serviceOrderId;
  final String? inspectionId;
  final ServiceOrderTelemetry? initialTelemetry;
  final IInspectionRepository? repository;
  final IServiceTemplateRepository? templateRepository;
  final String? mechanicIdOverride;
  final Future<Result<InspectionModel>> Function(String inspectionId)? onClaimInspection;

  @override
  ConsumerState<InspectionWorkspaceScreen> createState() => _InspectionWorkspaceScreenState();
}

class _InspectionWorkspaceScreenState extends ConsumerState<InspectionWorkspaceScreen> {
  late final IInspectionRepository _repository;
  late final IServiceTemplateRepository _templateRepository;

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isClaiming = false;
  String? _errorMessage;

  String? _inspectionId;
  InspectionModel? _currentInspection;
  String? _assignmentNote;
  List<Map<String, dynamic>> _availableInspections = [];
  ServiceOrderTelemetry? _telemetry;
  final _summaryController = TextEditingController();

  final Map<String, InspectionItemDiagnosticState> _itemsState = {};
  String _selectedCategory = 'Powertrain';

  bool get _isUsingStandardFullChecklist {
    final schema = _currentInspection?.checklistSchema;
    return schema == null || schema.isEmpty;
  }

  Map<String, List<String>> get _activeCategories {
    final schema = _currentInspection?.checklistSchema;
    if (schema == null || schema.isEmpty) return kStandardInspectionCategories;
    final grouped = <String, List<String>>{};
    for (final item in schema) {
      final cat = item.category.trim().isEmpty ? 'General' : item.category.trim();
      final name = item.itemName.trim();
      if (name.isEmpty) continue;
      final list = grouped.putIfAbsent(cat, () => []);
      if (!list.any((e) => e.toLowerCase() == name.toLowerCase())) {
        list.add(name);
      }
    }
    return grouped.isEmpty ? kStandardInspectionCategories : grouped;
  }

  String get _scopeLabel {
    final inspName = _currentInspection?.templateName?.trim();
    if (inspName != null && inspName.isNotEmpty) return inspName;
    final telName = _telemetry?.serviceTemplateName?.trim();
    if (telName != null && telName.isNotEmpty) return telName;
    return 'Full 17-Point Inspection';
  }

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ref.read(inspectionRepositoryProvider);
    _templateRepository = widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);
    _initializeChecklist();
    _loadInspectionData();
  }

  @override
  void didUpdateWidget(covariant InspectionWorkspaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.serviceOrderId != widget.serviceOrderId ||
        oldWidget.inspectionId != widget.inspectionId) {
      _loadInspectionData();
    }
  }

  @override
  void dispose() {
    _summaryController.dispose();
    super.dispose();
  }

  void _initializeChecklist({bool preserveExisting = false}) {
    final previous = preserveExisting
        ? Map<String, InspectionItemDiagnosticState>.from(_itemsState)
        : <String, InspectionItemDiagnosticState>{};
    final previousLower = <String, InspectionItemDiagnosticState>{
      for (final e in previous.entries) e.key.toLowerCase(): e.value,
    };

    _itemsState.clear();
    final categories = _activeCategories;
    for (final entry in categories.entries) {
      final category = entry.key;
      for (final item in entry.value) {
        final key = '$category::$item';
        final existing = previous[key] ?? previousLower[key.toLowerCase()];
        if (existing != null) {
          _itemsState[key] = InspectionItemDiagnosticState(
            category: category,
            itemName: item,
            condition: existing.condition,
            severity: existing.severity,
          )
            ..notes = existing.notes
            ..recommendedAction = existing.recommendedAction
            ..isEvaluated = existing.isEvaluated
            ..existingFindingId = existing.existingFindingId;
        } else {
          _itemsState[key] = InspectionItemDiagnosticState(
            category: category,
            itemName: item,
            condition: FindingCondition.good,
            severity: SeverityLevel.low,
          );
        }
      }
    }

    if (categories.isNotEmpty && !categories.containsKey(_selectedCategory)) {
      _selectedCategory = categories.keys.first;
    }
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  String? _resolveCurrentUserId(SupabaseClient? client) {
    if (widget.mechanicIdOverride != null && widget.mechanicIdOverride!.isNotEmpty) {
      return widget.mechanicIdOverride;
    }
    final auth = ref.read(authNotifierProvider);
    if (auth is AuthAuthenticated) return auth.userProfile.id;
    return client?.auth.currentUser?.id;
  }

  List<Map<String, dynamic>> _filterAndSortInspections(
    List<Map<String, dynamic>> raw,
    String? currentUserId,
  ) {
    const allowedStatuses = {'assigned', 'in_progress', 'completed'};
    final filtered = raw.where((row) {
      final status = (row['status'] as String? ?? '').toLowerCase();
      if (!allowedStatuses.contains(status)) return false;
      if (currentUserId == null || currentUserId.isEmpty) return true;
      final mechId = row['mechanic_id'] as String?;
      if (mechId == currentUserId) return true;
      return mechId == null && (status == 'assigned' || status == 'in_progress');
    }).toList();

    int statusRank(String status) => switch (status) {
          'in_progress' => 0,
          'assigned' => 1,
          'completed' => 2,
          _ => 3,
        };

    filtered.sort((a, b) {
      final rankA = statusRank((a['status'] as String? ?? '').toLowerCase());
      final rankB = statusRank((b['status'] as String? ?? '').toLowerCase());
      if (rankA != rankB) return rankA.compareTo(rankB);
      return (b['created_at'] as String? ?? '').compareTo(a['created_at'] as String? ?? '');
    });
    return filtered;
  }

  Future<void> _loadInspectionData({
    String? overrideInspectionId,
    String? overrideOrderId,
  }) async {
    final client = _tryGetClient();
    if (client == null && widget.initialTelemetry == null && widget.repository == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    _itemsState.clear();
    _summaryController.clear();
    _assignmentNote = null;
    _currentInspection = null;

    try {
      final currentUserId = _resolveCurrentUserId(client);
      var available = <Map<String, dynamic>>[];
      final listResult = await _repository.fetchInspectionsList();
      if (listResult.isSuccess && listResult.dataOrNull != null) {
        available = _filterAndSortInspections(listResult.dataOrNull!, currentUserId);
      }

      var targetInspectionId = overrideInspectionId ?? widget.inspectionId;
      var orderId = overrideOrderId ?? widget.serviceOrderId;

      Map<String, dynamic>? matchedRow;
      if (targetInspectionId != null && targetInspectionId.isNotEmpty) {
        for (final row in available) {
          if (row['id'] == targetInspectionId) {
            matchedRow = row;
            break;
          }
        }
        orderId ??= matchedRow?['service_order_id'] as String?;
      } else if (orderId != null && orderId.isNotEmpty) {
        for (final row in available) {
          if (row['service_order_id'] == orderId) {
            matchedRow = row;
            targetInspectionId = row['id'] as String?;
            break;
          }
        }
      } else if (available.isNotEmpty) {
        matchedRow = available.first;
        targetInspectionId = matchedRow['id'] as String?;
        orderId = matchedRow['service_order_id'] as String?;
      }

      if ((orderId == null || orderId.isEmpty) &&
          targetInspectionId != null &&
          targetInspectionId.isNotEmpty) {
        final inspRes = await _repository.fetchInspectionById(targetInspectionId);
        if (inspRes.isSuccess && inspRes.dataOrNull != null) {
          _currentInspection = inspRes.dataOrNull;
          orderId = _currentInspection!.serviceOrderId;
        }
      }

      if (orderId == null || orderId.isEmpty) {
        if (widget.initialTelemetry != null) {
          orderId = widget.initialTelemetry!.orderId;
        } else {
          _initializeChecklist();
          if (mounted) {
            setState(() {
              _availableInspections = available;
              _telemetry = null;
              _inspectionId = null;
              _isLoading = false;
            });
          }
          return;
        }
      }

      if (widget.initialTelemetry != null) {
        _telemetry = widget.initialTelemetry;
      } else {
        final telemetryResult = await _repository.fetchOrderTelemetry(orderId);
        if (telemetryResult.isSuccess && telemetryResult.dataOrNull != null) {
          _telemetry = telemetryResult.dataOrNull;
        } else {
          _initializeChecklist();
          if (mounted) {
            setState(() {
              _availableInspections = available;
              _telemetry = null;
              _errorMessage = telemetryResult.exceptionOrNull?.message ??
                  'Unable to load vehicle telemetry for service order $orderId.';
              _isLoading = false;
            });
          }
          return;
        }
      }

      if (targetInspectionId != null && targetInspectionId.isNotEmpty) {
        _inspectionId = targetInspectionId;
        final sessionResult = await _repository.fetchInspectionById(targetInspectionId);
        if (sessionResult.isSuccess && sessionResult.dataOrNull != null) {
          _currentInspection = sessionResult.dataOrNull;
        } else if (matchedRow != null) {
          _currentInspection = InspectionModel.fromJson(matchedRow);
        }
      } else {
        final sessionResult = await _repository.createOrGetInspection(
          orderId,
          mechanicId: currentUserId,
        );
        if (sessionResult.isSuccess && sessionResult.dataOrNull != null) {
          _currentInspection = sessionResult.dataOrNull!;
          _inspectionId = _currentInspection!.id;
        } else {
          _initializeChecklist();
          if (mounted) {
            setState(() {
              _availableInspections = available;
              _errorMessage =
                  sessionResult.exceptionOrNull?.message ?? 'Unable to initialize inspection session.';
              _isLoading = false;
            });
          }
          return;
        }
      }

      // Initialize dynamic checklist after _currentInspection loads so scoped schemas apply.
      _initializeChecklist();

      final sessionSummary = _currentInspection?.summary ?? matchedRow?['summary'] as String?;
      final isDone = _currentInspection?.status == InspectionStatus.completed ||
          _currentInspection?.status == InspectionStatus.reviewed;
      if (sessionSummary != null && sessionSummary.trim().isNotEmpty) {
        if (isDone) {
          _summaryController.text = sessionSummary.trim();
        } else {
          _assignmentNote = sessionSummary.trim();
        }
      }

      if (_inspectionId != null) {
        final findingsResult = await _repository.fetchInspectionFindings(_inspectionId!);
        if (findingsResult.isSuccess && findingsResult.dataOrNull != null) {
          final lowerLookup = <String, InspectionItemDiagnosticState>{
            for (final entry in _itemsState.entries) entry.key.toLowerCase(): entry.value,
          };
          for (final finding in findingsResult.dataOrNull!) {
            final key = '${finding.category}::${finding.itemName}';
            final state = _itemsState[key] ?? lowerLookup[key.toLowerCase()];
            if (state != null) {
              state.condition = finding.condition;
              state.severity = finding.severity;
              state.notes = finding.notes ?? '';
              state.recommendedAction = finding.recommendedAction ?? '';
              state.isEvaluated = true;
              state.existingFindingId = finding.id;
            }
          }
        }
      }

      if (mounted) {
        setState(() {
          _availableInspections = available;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load inspection data: $e';
          _isLoading = false;
        });
      }
    }
  }

  int get _totalItems => _itemsState.length;
  int get _evaluatedItemsCount => _itemsState.values.where((item) => item.isEvaluated).length;

  Set<String> get _touchedCategories => {
        for (final item in _itemsState.values)
          if (item.isEvaluated) item.category,
      };

  bool get _isChecklistComplete {
    if (_evaluatedItemsCount == 0) return false;
    return _activeCategories.keys.every(_touchedCategories.contains);
  }

  bool get _isCurrentInspectionSubmitted =>
      _currentInspection?.status == InspectionStatus.completed ||
      _currentInspection?.status == InspectionStatus.reviewed;

  bool get _isCurrentUserAdmin {
    final auth = ref.read(authNotifierProvider);
    return auth is AuthAuthenticated && auth.userProfile.role.isAdmin;
  }

  bool get _needsClaim =>
      _currentInspection != null &&
      !_isCurrentInspectionSubmitted &&
      (_currentInspection!.mechanicId == null || _currentInspection!.mechanicId!.isEmpty);

  bool get _isLockedByOtherMechanic {
    final insp = _currentInspection;
    if (insp == null || _isCurrentInspectionSubmitted || _isCurrentUserAdmin) return false;
    final inspMechId = insp.mechanicId;
    if (inspMechId == null || inspMechId.isEmpty) return false;
    final currentUserId = _resolveCurrentUserId(_tryGetClient());
    return currentUserId != null && currentUserId.isNotEmpty && inspMechId != currentUserId;
  }

  bool get _isChecklistLocked =>
      _isCurrentInspectionSubmitted || _needsClaim || _isLockedByOtherMechanic;

  bool get _canCustomizeChecklist =>
      _inspectionId != null &&
      _inspectionId!.isNotEmpty &&
      !_isCurrentInspectionSubmitted &&
      !_isLockedByOtherMechanic &&
      (!_needsClaim || _isCurrentUserAdmin);

  Future<void> _handleClaimInspection() async {
    final insp = _currentInspection;
    if (insp == null || _isClaiming) return;

    setState(() => _isClaiming = true);
    try {
      final Result<InspectionModel> result;
      final repo = _repository;
      if (widget.onClaimInspection != null) {
        result = await widget.onClaimInspection!(insp.id);
      } else if (repo is InspectionRepository) {
        result = await repo.claimInspection(insp.id);
      } else {
        result = await InspectionRepository().claimInspection(insp.id);
      }

      if (!mounted) return;
      result.when(
        success: (claimed) {
          setState(() {
            _currentInspection = claimed;
            _inspectionId = claimed.id;
            _availableInspections = _availableInspections.map((row) {
              if (row['id'] == claimed.id) {
                return {
                  ...row,
                  'mechanic_id': claimed.mechanicId,
                  'status': claimed.status.value,
                };
              }
              return row;
            }).toList();
          });
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              const SnackBar(
                content: Text('Inspection claimed. Diagnostic checklist unlocked.'),
                backgroundColor: AppColors.success,
              ),
            );
        },
        failure: (err) {
          ScaffoldMessenger.of(context)
            ..clearSnackBars()
            ..showSnackBar(
              SnackBar(content: Text(err.message), backgroundColor: AppColors.danger),
            );
        },
      );
    } finally {
      if (mounted) setState(() => _isClaiming = false);
    }
  }

  void _markAllGoodInCategory(String category) {
    if (_isChecklistLocked) return;
    setState(() {
      for (final entry in _itemsState.entries) {
        if (entry.value.category == category) {
          entry.value
            ..isEvaluated = true
            ..condition = FindingCondition.good
            ..severity = SeverityLevel.low;
        }
      }
    });
  }

  void _markAllCategoriesGood() {
    if (_isChecklistLocked) return;
    setState(() {
      for (final item in _itemsState.values) {
        item
          ..isEvaluated = true
          ..condition = FindingCondition.good
          ..severity = SeverityLevel.low;
      }
    });
    if (mounted) {
      final msg = _isUsingStandardFullChecklist
          ? 'All 5 categories baselined as Good. Adjust any exceptions below.'
          : 'All $_totalItems checklist items baselined as Good. Adjust any exceptions below.';
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text(msg),
            backgroundColor: AppColors.success,
            duration: const Duration(seconds: 2),
          ),
        );
    }
  }

  List<InspectionCheckItem> _currentSchemaItems() {
    final existingSchema = _currentInspection?.checklistSchema;
    if (existingSchema != null && existingSchema.isNotEmpty) {
      return List<InspectionCheckItem>.from(existingSchema);
    }
    return [
      for (final entry in kStandardInspectionCategories.entries)
        for (final itemName in entry.value)
          InspectionCheckItem(category: entry.key, itemName: itemName),
    ];
  }

  Future<void> _openCustomizeChecklistSheet() async {
    final inspId = _inspectionId;
    if (!_canCustomizeChecklist || inspId == null || inspId.isEmpty) return;

    final updated = await showModalBottomSheet<InspectionModel>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CustomizeChecklistSheet(
        inspectionId: inspId,
        initialItems: _currentSchemaItems(),
        initialTemplateId: _currentInspection?.templateId,
        initialTemplateName: _scopeLabel,
        templateRepository: _templateRepository,
        inspectionRepository: _repository,
      ),
    );

    if (updated == null || !mounted) return;
    setState(() {
      _currentInspection = updated;
      _inspectionId = updated.id;
      _initializeChecklist(preserveExisting: true);
      _availableInspections = _availableInspections.map((row) {
        if (row['id'] == updated.id) {
          return {
            ...row,
            'template_id': updated.templateId,
            'template_name': updated.templateName,
            'checklist_schema': updated.checklistSchema?.map((e) => e.toJson()).toList(),
          };
        }
        return row;
      }).toList();
    });

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Checklist updated (${_itemsState.length} items) - $_scopeLabel.'),
          backgroundColor: AppColors.success,
        ),
      );
  }

  Future<void> _submitInspection() async {
    if (_isChecklistLocked) return;
    if (!_isChecklistComplete) {
      final categories = _activeCategories.keys;
      final missing = categories.where((c) => !_touchedCategories.contains(c)).join(', ');
      final catCount = categories.length;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Cannot submit: Untouched categories ($missing). All $catCount ${catCount == 1 ? "category" : "categories"} must be evaluated.',
            style: AppTypography.bodySmall(color: Colors.white),
          ),
          backgroundColor: AppColors.racingRed,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final inspId = _inspectionId;
      if (inspId == null || inspId.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No active inspection session available to submit.'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
        return;
      }

      for (final item in _itemsState.values) {
        if (!item.isEvaluated) continue;
        await _repository.saveFinding(
          InspectionFinding(
            id: item.existingFindingId ?? '',
            inspectionId: inspId,
            category: item.category,
            itemName: item.itemName,
            condition: item.condition,
            severity: item.severity,
            notes: item.notes.trim().isNotEmpty ? item.notes.trim() : null,
            recommendedAction:
                item.recommendedAction.trim().isNotEmpty ? item.recommendedAction.trim() : null,
            createdAt: DateTime.now(),
          ),
        );
      }

      final currentUserId = _resolveCurrentUserId(_tryGetClient());
      final summary = _summaryController.text.trim().isNotEmpty
          ? _summaryController.text.trim()
          : 'Standard multi-point vehicle inspection completed. Diagnostic findings recorded.';

      final result = await _repository.submitInspection(
        inspId,
        summary,
        mechanicId: currentUserId,
      );
      if (!mounted) return;

      if (result.isSuccess) {
        final submitted = result.dataOrNull ??
            InspectionModel(
              id: inspId,
              serviceOrderId: _telemetry?.orderId ?? '',
              mechanicId: currentUserId,
              status: InspectionStatus.completed,
              summary: summary,
              completedAt: DateTime.now(),
              createdAt: DateTime.now(),
              updatedAt: DateTime.now(),
            );
        setState(() {
          _currentInspection = submitted;
          _summaryController.text = summary;
          _availableInspections = _availableInspections.map((row) {
            if (row['id'] == inspId) {
              return {...row, 'status': 'completed', 'summary': summary};
            }
            return row;
          }).toList();
        });
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(
              content: Text('Inspection submitted for Admin review'),
              backgroundColor: AppColors.success,
            ),
          );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.exceptionOrNull?.message ?? 'Failed to submit inspection.',
              style: AppTypography.bodySmall(color: Colors.white),
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final auth = ref.watch(authNotifierProvider);
    final mechanicName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final showHeaderProgressBadge = MediaQuery.sizeOf(context).width >= 400;

    return ResponsiveRoleScaffold(
      roleTitle: 'Inspection Diagnostics',
      userName: mechanicName,
      userSubtitle: 'Workshop Technician',
      currentIndex: 2,
      navItems: RoleNavigation.mechanicNavItems,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.mechanicNavItems,
        i,
        currentIndex: 2,
      ),
      showBackButton: true,
      onBack: () => context.canPop() ? context.pop() : context.go(RoutePaths.mechanic),
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      telemetryNotice:
          _telemetry != null ? '$_evaluatedItemsCount/$_totalItems CHECKED' : 'NO ACTIVE INSPECTION',
      actions: [
        const NotificationBellButton(),
        if (showHeaderProgressBadge)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Center(
              child: StatusBadge(
                label: '$_evaluatedItemsCount/$_totalItems CHECKED',
                type: _isChecklistComplete ? StatusBadgeType.success : StatusBadgeType.warning,
              ),
            ),
          ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : (_errorMessage != null && _telemetry == null)
              ? _buildErrorState(textColor)
              : _telemetry == null
                  ? _buildEmptyState(textColor, secondaryTextColor)
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_availableInspections.length > 1) ...[
                                InspectionSelectorCard(
                                  availableInspections: _availableInspections,
                                  selectedInspectionId: _inspectionId,
                                  onSelectInspection: (nextId, nextOrderId) => _loadInspectionData(
                                    overrideInspectionId: nextId,
                                    overrideOrderId: nextOrderId,
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              InspectionVehicleHeaderCard(telemetry: _telemetry!),
                              const SizedBox(height: 12),
                              InspectionScopeHeaderBar(
                                scopeLabel: _scopeLabel,
                                isScoped: !_isUsingStandardFullChecklist,
                                evaluatedCount: _evaluatedItemsCount,
                                totalCount: _totalItems,
                                isComplete: _isChecklistComplete,
                              ),
                              if (_assignmentNote != null && !_isCurrentInspectionSubmitted) ...[
                                const SizedBox(height: 12),
                                InspectionAssignmentNoteBanner(note: _assignmentNote!),
                              ],
                              if (_needsClaim) ...[
                                const SizedBox(height: 12),
                                InspectionClaimBanner(
                                  isClaiming: _isClaiming,
                                  onClaim: _handleClaimInspection,
                                ),
                              ] else if (_isLockedByOtherMechanic) ...[
                                const SizedBox(height: 12),
                                const InspectionOtherMechanicLockBanner(),
                              ],
                              const SizedBox(height: 16),
                              if (_isCurrentInspectionSubmitted) ...[
                                const InspectionSubmittedBanner(),
                                const SizedBox(height: 12),
                                InspectionCompletedCard(
                                  submittedSummary: _summaryController.text.trim().isNotEmpty
                                      ? _summaryController.text.trim()
                                      : (_currentInspection?.summary ??
                                          'Diagnostic inspection submitted for Admin review.'),
                                  statusLabel:
                                      _currentInspection?.status.displayName.toUpperCase() ??
                                          'COMPLETED',
                                  evaluatedCount: _evaluatedItemsCount,
                                ),
                                const SizedBox(height: 20),
                                InspectionCategoryTabs(
                                  categories: _activeCategories.keys,
                                  selectedCategory: _selectedCategory,
                                  touchedCategories: _touchedCategories,
                                  onSelectCategory: (cat) => setState(() => _selectedCategory = cat),
                                ),
                                const SizedBox(height: 16),
                                _buildCategoryChecklist(
                                  textColor,
                                  secondaryTextColor,
                                  isLocked: true,
                                ),
                              ] else ...[
                                _buildChecklistToolbar(isDark, textColor),
                                const SizedBox(height: 12),
                                InspectionCategoryTabs(
                                  categories: _activeCategories.keys,
                                  selectedCategory: _selectedCategory,
                                  touchedCategories: _touchedCategories,
                                  onSelectCategory: (cat) => setState(() => _selectedCategory = cat),
                                ),
                                const SizedBox(height: 16),
                                _buildCategoryChecklist(
                                  textColor,
                                  secondaryTextColor,
                                  isLocked: _isChecklistLocked,
                                ),
                                const SizedBox(height: 24),
                                InspectionSummaryCard(
                                  controller: _summaryController,
                                  isLocked: _isChecklistLocked,
                                ),
                                if (!_isLockedByOtherMechanic) ...[
                                  const SizedBox(height: 24),
                                  InspectionSubmitBar(
                                    isComplete: _isChecklistComplete,
                                    isLocked: _isChecklistLocked,
                                    isSubmitting: _isSubmitting,
                                    isUsingStandardFullChecklist: _isUsingStandardFullChecklist,
                                    touchedCategoriesCount: _touchedCategories.length,
                                    totalCategoriesCount: _activeCategories.length,
                                    onSubmit: _submitInspection,
                                  ),
                                ],
                              ],
                              const SizedBox(height: 32),
                            ],
                          ),
                        ),
                      ),
                    ),
    );
  }

  Widget _buildChecklistToolbar(bool isDark, Color textColor) {
    final infoColor = isDark ? AppColors.infoDark : AppColors.info;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Text(
          _isUsingStandardFullChecklist
              ? 'MULTI-POINT DIAGNOSTIC CATEGORIES'
              : 'DIAGNOSTIC CHECKLIST (${_activeCategories.length} ${_activeCategories.length == 1 ? "CATEGORY" : "CATEGORIES"})',
          style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const Key('btn_customize_checklist'),
              style: OutlinedButton.styleFrom(
                foregroundColor: infoColor,
                side: BorderSide(color: infoColor),
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              onPressed: _canCustomizeChecklist ? _openCustomizeChecklistSheet : null,
              icon: const Icon(Icons.tune, size: 18),
              label: const Text(
                'Customize Checklist',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('btn_mark_all_good'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.success,
                side: const BorderSide(color: AppColors.success),
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              onPressed: _isChecklistLocked ? null : _markAllCategoriesGood,
              icon: const Icon(Icons.done_all, size: 18),
              label: Text(
                _isUsingStandardFullChecklist
                    ? 'MARK ALL 5 CATEGORIES GOOD'
                    : 'MARK ALL $_totalItems ITEMS GOOD',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildCategoryChecklist(
    Color textColor,
    Color secondaryTextColor, {
    bool isLocked = false,
  }) {
    final items = _activeCategories[_selectedCategory] ?? const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            Text(
              '${_selectedCategory.toUpperCase()} DIAGNOSTICS',
              style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
            ),
            if (!_isCurrentInspectionSubmitted)
              TextButton.icon(
                key: Key('mark-all-good-$_selectedCategory'),
                style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: isLocked ? null : () => _markAllGoodInCategory(_selectedCategory),
                icon: Icon(
                  Icons.done_all,
                  size: 18,
                  color: isLocked ? secondaryTextColor : AppColors.success,
                ),
                label: Text(
                  'MARK ALL AS GOOD',
                  style: AppTypography.labelSmall(
                    color: isLocked ? secondaryTextColor : AppColors.success,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        ...items.map((itemName) {
          final itemState = _itemsState['$_selectedCategory::$itemName'];
          if (itemState == null) return const SizedBox.shrink();
          return InspectionChecklistItemCard(
            itemState: itemState,
            isLocked: isLocked,
            onConditionChanged: (cond) => setState(() {
              itemState
                ..condition = cond
                ..isEvaluated = true;
            }),
            onSeverityChanged: (sev) => setState(() => itemState.severity = sev),
            onNotesChanged: (val) {
              itemState.notes = val;
              if (!itemState.isEvaluated && val.trim().isNotEmpty) {
                setState(() => itemState.isEvaluated = true);
              }
            },
            onRecommendedActionChanged: (val) {
              itemState.recommendedAction = val;
              if (!itemState.isEvaluated && val.trim().isNotEmpty) {
                setState(() => itemState.isEvaluated = true);
              }
            },
          );
        }),
      ],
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
              const SizedBox(height: 12),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium(color: textColor),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _loadInspectionData,
                icon: const Icon(Icons.refresh),
                label: const Text('RETRY'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(Color textColor, Color secondaryTextColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: PitCard(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.fact_check_outlined, size: 48, color: secondaryTextColor),
                const SizedBox(height: 12),
                Text(
                  'No pending vehicle inspections assigned or available to claim',
                  textAlign: TextAlign.center,
                  style: AppTypography.headlineSmall(color: textColor),
                ),
                const SizedBox(height: 6),
                Text(
                  'Return to Mechanic Home to refresh your dispatch queue once Admin checks in a vehicle.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium(color: secondaryTextColor),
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
