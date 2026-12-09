import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_typography.dart';
import '../../../shared/widgets/pit_card.dart';
import '../../../shared/widgets/status_badge.dart';
import '../../inspections/data/models/inspection_finding_model.dart';
import '../../inspections/data/models/inspection_model.dart';
import '../../inspections/data/models/service_order_telemetry.dart';
import '../../inspections/data/repositories/inspection_repository.dart';

/// Predefined standard inspection items per engineering category.
const Map<String, List<String>> kStandardInspectionCategories = {
  'Powertrain': ['Engine Oil', 'Transmission', 'Coolant', 'Spark Plugs'],
  'Brakes & Suspension': [
    'Front Brake Pads',
    'Rear Brake Pads',
    'Rotors',
    'Brake Fluid',
  ],
  'Electrical & Battery': ['Battery Health', 'Alternator', 'Headlights'],
  'Fluids & Filters': ['Air Filter', 'Cabin Filter', 'Steering Fluid'],
  'Tires & Chassis': ['Tire Tread Depth', 'Wheel Alignment', 'Exhaust'],
};

/// Mutable in-memory evaluation state for an inspection checklist item.
class _ItemDiagnosticState {
  _ItemDiagnosticState({
    required this.category,
    required this.itemName,
    this.condition = FindingCondition.good,
    this.severity = SeverityLevel.low,
  });

  final String category;
  final String itemName;
  FindingCondition condition;
  SeverityLevel severity;
  String notes = '';
  String recommendedAction = '';
  bool isEvaluated = false;
  String? existingFindingId;
}

/// Mechanic Inspection Workspace Screen (UI-M03).
/// Allows technicians to execute multi-point vehicle diagnostics,
/// record conditions, severities, notes, and submit to estimate pending state.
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
  final Future<Result<InspectionModel>> Function(String inspectionId)?
      onClaimInspection;

  @override
  ConsumerState<InspectionWorkspaceScreen> createState() =>
      _InspectionWorkspaceScreenState();
}

class _InspectionWorkspaceScreenState
    extends ConsumerState<InspectionWorkspaceScreen> {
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
  final TextEditingController _summaryController = TextEditingController();

  // Category item checklist state
  final Map<String, _ItemDiagnosticState> _itemsState = {};
  String _selectedCategory = 'Powertrain';

  bool get _isUsingStandardFullChecklist {
    final schema = _currentInspection?.checklistSchema;
    return schema == null || schema.isEmpty;
  }

  Map<String, List<String>> get _activeCategories {
    final schema = _currentInspection?.checklistSchema;
    if (schema == null || schema.isEmpty) {
      return kStandardInspectionCategories;
    }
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
    _templateRepository =
        widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);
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
        ? Map<String, _ItemDiagnosticState>.from(_itemsState)
        : <String, _ItemDiagnosticState>{};
    final previousLower = <String, _ItemDiagnosticState>{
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
          final preserved = _ItemDiagnosticState(
            category: category,
            itemName: item,
            condition: existing.condition,
            severity: existing.severity,
          )
            ..notes = existing.notes
            ..recommendedAction = existing.recommendedAction
            ..isEvaluated = existing.isEvaluated
            ..existingFindingId = existing.existingFindingId;
          _itemsState[key] = preserved;
        } else {
          _itemsState[key] = _ItemDiagnosticState(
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
    if (widget.mechanicIdOverride != null &&
        widget.mechanicIdOverride!.isNotEmpty) {
      return widget.mechanicIdOverride;
    }
    final auth = ref.read(authNotifierProvider);
    if (auth is AuthAuthenticated) {
      return auth.userProfile.id;
    }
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
      if (currentUserId == null || currentUserId.isEmpty) {
        return true;
      }
      final mechId = row['mechanic_id'] as String?;
      if (mechId == currentUserId) return true;
      return mechId == null &&
          (status == 'assigned' || status == 'in_progress');
    }).toList();

    int statusRank(String status) {
      switch (status) {
        case 'in_progress':
          return 0;
        case 'assigned':
          return 1;
        case 'completed':
          return 2;
        default:
          return 3;
      }
    }

    filtered.sort((a, b) {
      final rankA = statusRank((a['status'] as String? ?? '').toLowerCase());
      final rankB = statusRank((b['status'] as String? ?? '').toLowerCase());
      if (rankA != rankB) return rankA.compareTo(rankB);
      final dateA = a['created_at'] as String? ?? '';
      final dateB = b['created_at'] as String? ?? '';
      return dateB.compareTo(dateA);
    });
    return filtered;
  }

  Future<void> _loadInspectionData({
    String? overrideInspectionId,
    String? overrideOrderId,
  }) async {
    final client = _tryGetClient();
    if (client == null &&
        widget.initialTelemetry == null &&
        widget.repository == null) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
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

      // Load mechanic's available inspections so multi-inspection selector works
      // for initial + follow-up (additional) inspections.
      List<Map<String, dynamic>> available = [];
      final listResult = await _repository.fetchInspectionsList();
      if (listResult.isSuccess && listResult.dataOrNull != null) {
        available = _filterAndSortInspections(
          listResult.dataOrNull!,
          currentUserId,
        );
      }

      String? targetInspectionId = overrideInspectionId ?? widget.inspectionId;
      String? orderId = overrideOrderId ?? widget.serviceOrderId;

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

      // 1. Fetch telemetry (RLS allows reading unassigned active inspection orders before explicit claim)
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

      // 2. Fetch or create inspection session
      if (targetInspectionId != null && targetInspectionId.isNotEmpty) {
        _inspectionId = targetInspectionId;
        final sessionResult = await _repository.fetchInspectionById(
          targetInspectionId,
        );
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
              _errorMessage = sessionResult.exceptionOrNull?.message ??
                  'Unable to initialize inspection session.';
              _isLoading = false;
            });
          }
          return;
        }
      }

      // Initialize dynamic checklist AFTER _currentInspection is loaded so scoped schemas apply.
      _initializeChecklist();

      final sessionSummary =
          _currentInspection?.summary ?? matchedRow?['summary'] as String?;
      final isDone =
          _currentInspection?.status == InspectionStatus.completed ||
          _currentInspection?.status == InspectionStatus.reviewed;
      if (sessionSummary != null && sessionSummary.trim().isNotEmpty) {
        if (isDone) {
          _summaryController.text = sessionSummary.trim();
        } else {
          _assignmentNote = sessionSummary.trim();
        }
      }

      // 3. Load existing findings if session exists
      if (_inspectionId != null) {
        final findingsResult = await _repository.fetchInspectionFindings(
          _inspectionId!,
        );
        if (findingsResult.isSuccess && findingsResult.dataOrNull != null) {
          final lowerLookup = <String, _ItemDiagnosticState>{
            for (final entry in _itemsState.entries)
              entry.key.toLowerCase(): entry.value,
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

  // Completeness check calculations
  int get _totalItems => _itemsState.length;
  int get _evaluatedItemsCount =>
      _itemsState.values.where((item) => item.isEvaluated).length;

  Set<String> get _touchedCategories {
    final set = <String>{};
    for (final item in _itemsState.values) {
      if (item.isEvaluated) {
        set.add(item.category);
      }
    }
    return set;
  }

  bool get _isChecklistComplete {
    if (_evaluatedItemsCount == 0) return false;
    for (final category in _activeCategories.keys) {
      if (!_touchedCategories.contains(category)) {
        return false;
      }
    }
    return true;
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
      (_currentInspection!.mechanicId == null ||
          _currentInspection!.mechanicId!.isEmpty);

  bool get _isLockedByOtherMechanic {
    final insp = _currentInspection;
    if (insp == null || _isCurrentInspectionSubmitted || _isCurrentUserAdmin) {
      return false;
    }
    final inspMechId = insp.mechanicId;
    if (inspMechId == null || inspMechId.isEmpty) return false;
    final currentUserId = _resolveCurrentUserId(_tryGetClient());
    if (currentUserId == null || currentUserId.isEmpty) return false;
    return inspMechId != currentUserId;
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
              SnackBar(
                content: Text(err.message),
                backgroundColor: AppColors.danger,
              ),
            );
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isClaiming = false);
      }
    }
  }

  void _markAllGoodInCategory(String category) {
    if (_isChecklistLocked) return;
    setState(() {
      for (final entry in _itemsState.entries) {
        if (entry.value.category == category) {
          entry.value.isEvaluated = true;
          entry.value.condition = FindingCondition.good;
          entry.value.severity = SeverityLevel.low;
        }
      }
    });
  }

  void _markAllCategoriesGood() {
    if (_isChecklistLocked) return;
    setState(() {
      for (final item in _itemsState.values) {
        item.isEvaluated = true;
        item.condition = FindingCondition.good;
        item.severity = SeverityLevel.low;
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
      builder: (ctx) {
        return _CustomizeChecklistSheet(
          inspectionId: inspId,
          initialItems: _currentSchemaItems(),
          initialTemplateId: _currentInspection?.templateId,
          initialTemplateName: _scopeLabel,
          templateRepository: _templateRepository,
          inspectionRepository: _repository,
        );
      },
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
            'checklist_schema':
                updated.checklistSchema?.map((e) => e.toJson()).toList(),
          };
        }
        return row;
      }).toList();
    });

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Checklist updated (${_itemsState.length} items) - $_scopeLabel.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
  }

  Future<void> _submitInspection() async {
    if (_isChecklistLocked) return;
    if (!_isChecklistComplete) {
      final categories = _activeCategories.keys;
      final missing = categories
          .where((cat) => !_touchedCategories.contains(cat))
          .join(', ');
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

      // 1. Save all evaluated findings
      for (final item in _itemsState.values) {
        if (!item.isEvaluated) continue;

        final finding = InspectionFinding(
          id: item.existingFindingId ?? '',
          inspectionId: inspId,
          category: item.category,
          itemName: item.itemName,
          condition: item.condition,
          severity: item.severity,
          notes: item.notes.trim().isNotEmpty ? item.notes.trim() : null,
          recommendedAction: item.recommendedAction.trim().isNotEmpty
              ? item.recommendedAction.trim()
              : null,
          createdAt: DateTime.now(),
        );

        await _repository.saveFinding(finding);
      }

      // 2. Submit inspection RPC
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
              return {
                ...row,
                'status': 'completed',
                'summary': summary,
              };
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
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark
        ? AppColors.textPrimaryDark
        : AppColors.graphitePrimary;
    final secondaryTextColor = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;
    final auth = ref.watch(authNotifierProvider);
    final mechanicName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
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
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RoutePaths.mechanic);
        }
      },
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      telemetryNotice: _telemetry != null
          ? '$_evaluatedItemsCount/$_totalItems CHECKED'
          : 'NO ACTIVE INSPECTION',
      actions: [
        const NotificationBellButton(),
        if (showHeaderProgressBadge)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Center(
              child: StatusBadge(
                label: '$_evaluatedItemsCount/$_totalItems CHECKED',
                type: _isChecklistComplete
                    ? StatusBadgeType.success
                    : StatusBadgeType.warning,
              ),
            ),
          ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null && _telemetry == null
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
                          const SizedBox(height: 12),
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
                            onPressed: () => _loadInspectionData(),
                            icon: const Icon(Icons.refresh),
                            label: const Text('RETRY'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : _telemetry == null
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
                                  Icons.fact_check_outlined,
                                  size: 48,
                                  color: secondaryTextColor,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No pending vehicle inspections assigned or available to claim',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.headlineSmall(
                                    color: textColor,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Return to Mechanic Home to refresh your dispatch queue once Admin checks in a vehicle.',
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodyMedium(
                                    color: secondaryTextColor,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.accentRed,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 44),
                                  ),
                                  onPressed: () =>
                                      context.go(RoutePaths.mechanic),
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
                vertical: 20.0,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 960),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_availableInspections.length > 1) ...[
                        _buildInspectionSelector(
                          isDark,
                          textColor,
                          secondaryTextColor,
                        ),
                        const SizedBox(height: 16),
                      ],
                      // 1. Vehicle Telemetry Header
                      _buildVehicleTelemetryHeader(
                        isDark,
                        textColor,
                        secondaryTextColor,
                      ),
                      const SizedBox(height: 12),
                      _buildScopeHeaderBar(isDark, textColor),
                      if (_assignmentNote != null &&
                          !_isCurrentInspectionSubmitted) ...[
                        const SizedBox(height: 12),
                        _buildAssignmentNoteBanner(isDark, textColor),
                      ],
                      if (_needsClaim) ...[
                        const SizedBox(height: 12),
                        _buildClaimInspectionBanner(isDark, textColor),
                      ] else if (_isLockedByOtherMechanic) ...[
                        const SizedBox(height: 12),
                        _buildOtherMechanicLockBanner(isDark, textColor),
                      ],
                      const SizedBox(height: 16),
                      if (_isCurrentInspectionSubmitted) ...[
                        _buildSubmittedBanner(isDark, textColor),
                        const SizedBox(height: 12),
                        _buildCompletedStateCard(
                          isDark,
                          textColor,
                          secondaryTextColor,
                        ),
                        const SizedBox(height: 20),
                        _buildCategorySelector(isDark),
                        const SizedBox(height: 16),
                        _buildCategoryChecklist(
                          isDark,
                          textColor,
                          secondaryTextColor,
                          isLocked: true,
                        ),
                      ] else ...[
                        // Quick baseline action & checklist customization bar
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            Text(
                              _isUsingStandardFullChecklist
                                  ? 'MULTI-POINT DIAGNOSTIC CATEGORIES'
                                  : 'DIAGNOSTIC CHECKLIST (${_activeCategories.length} ${_activeCategories.length == 1 ? "CATEGORY" : "CATEGORIES"})',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  key: const Key('btn_customize_checklist'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: isDark
                                        ? AppColors.infoDark
                                        : AppColors.info,
                                    side: BorderSide(
                                      color: isDark
                                          ? AppColors.infoDark
                                          : AppColors.info,
                                    ),
                                    minimumSize: const Size(44, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: _canCustomizeChecklist
                                      ? _openCustomizeChecklistSheet
                                      : null,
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
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                  ),
                                  onPressed: _isChecklistLocked
                                      ? null
                                      : _markAllCategoriesGood,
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
                        ),
                        const SizedBox(height: 12),

                        // 2. Category Navigation Tabs
                        _buildCategorySelector(isDark),
                        const SizedBox(height: 16),

                        // 3. Category Checklist Items
                        _buildCategoryChecklist(
                          isDark,
                          textColor,
                          secondaryTextColor,
                          isLocked: _isChecklistLocked,
                        ),
                        const SizedBox(height: 24),

                        // 4. Overall Master Summary Input
                        _buildSummarySection(
                          isDark,
                          textColor,
                          secondaryTextColor,
                          isLocked: _isChecklistLocked,
                        ),
                        if (!_isLockedByOtherMechanic) ...[
                          const SizedBox(height: 24),
                          // 5. Submit Section & Completeness Validator
                          _buildSubmitBar(isDark, isLocked: _isChecklistLocked),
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

  Widget _buildInspectionSelector(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final selectedId = _inspectionId;
    final hasMatchingSelected =
        selectedId != null &&
        _availableInspections.any((row) => row['id'] == selectedId);

    String formatRowLabel(Map<String, dynamic> row) {
      final so = row['service_orders'] as Map<String, dynamic>?;
      final vehicle = so?['vehicles'] as Map<String, dynamic>?;
      final orderNumber =
          so?['order_number'] as String? ?? 'Service Order';
      final plate = vehicle?['license_plate'] as String? ?? 'Pending Claim';
      final status = (row['status'] as String? ?? 'assigned')
          .replaceAll('_', ' ')
          .toUpperCase();
      final rawNotes = (row['summary'] as String? ?? '').trim();
      final rawComplaint =
          (so?['customer_complaint'] as String? ?? '').trim();
      final notes = rawNotes.isNotEmpty
          ? rawNotes
          : (rawComplaint.isNotEmpty ? rawComplaint : 'Standard inspection');
      return '$orderNumber | $plate | $status | $notes';
    }

    return PitCard(
      key: const Key('card_inspection_selector'),
      accentBorderLeft: AppColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.swap_horiz, size: 18, color: AppColors.info),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ASSIGNED & ACTIVE INSPECTIONS (${_availableInspections.length})',
                  style: AppTypography.labelSmall(
                    color: AppColors.info,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          InputDecorator(
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 6,
              ),
              filled: true,
              fillColor: isDark
                  ? AppColors.surfaceContainerDark
                  : AppColors.surfaceContainerLight,
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
                borderSide: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('dropdown_inspection_selector'),
                value: hasMatchingSelected
                    ? selectedId
                    : (_availableInspections.first['id'] as String?),
                isExpanded: true,
                itemHeight: null,
                dropdownColor: isDark
                    ? AppColors.surfaceDark
                    : AppColors.surfaceLight,
                selectedItemBuilder: (context) =>
                    _availableInspections.map((row) {
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatRowLabel(row),
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  );
                }).toList(),
                items: _availableInspections.map((row) {
                  final id = row['id'] as String? ?? '';
                  final so = row['service_orders'] as Map<String, dynamic>?;
                  final vehicle = so?['vehicles'] as Map<String, dynamic>?;
                  final orderNumber =
                      so?['order_number'] as String? ?? 'Service Order';
                  final plate =
                      vehicle?['license_plate'] as String? ?? 'Pending Claim';
                  final status = (row['status'] as String? ?? 'assigned')
                      .replaceAll('_', ' ')
                      .toUpperCase();
                  final rawNotes = (row['summary'] as String? ?? '').trim();
                  final rawComplaint =
                      (so?['customer_complaint'] as String? ?? '').trim();
                  final notes = rawNotes.isNotEmpty
                      ? rawNotes
                      : (rawComplaint.isNotEmpty
                            ? rawComplaint
                            : 'Standard inspection');
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$orderNumber ($plate) - $status',
                            style: AppTypography.labelMedium(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            notes,
                            style: AppTypography.bodySmall(
                              color: secondaryTextColor,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (nextId) {
                  if (nextId != null && nextId != _inspectionId) {
                    final nextRow = _availableInspections.firstWhere(
                      (r) => r['id'] == nextId,
                      orElse: () => <String, dynamic>{},
                    );
                    _loadInspectionData(
                      overrideInspectionId: nextId,
                      overrideOrderId: nextRow['service_order_id'] as String?,
                    );
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignmentNoteBanner(bool isDark, Color textColor) {
    return PitCard(
      key: const Key('banner_inspection_note'),
      accentBorderLeft: AppColors.info,
      color: AppColors.info.withValues(alpha: 0.1),
      borderColor: AppColors.info.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.assignment_late_outlined,
              color: AppColors.info, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INSPECTION ASSIGNMENT NOTE',
                  style: AppTypography.labelSmall(
                    color: AppColors.info,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _assignmentNote!,
                  style: AppTypography.bodySmall(
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClaimInspectionBanner(bool isDark, Color textColor) {
    final warningColor = isDark ? AppColors.warningDark : AppColors.warning;
    return PitCard(
      key: const Key('banner_claim_inspection'),
      accentBorderLeft: warningColor,
      color: warningColor.withValues(alpha: 0.12),
      borderColor: warningColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.assignment_ind_outlined, color: warningColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'UNASSIGNED INSPECTION - CLAIM REQUIRED',
                      style: AppTypography.labelSmall(
                        color: warningColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Claim this vehicle inspection to unlock diagnostic checklists and submit findings.',
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_claim_inspection'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: _isClaiming ? null : _handleClaimInspection,
            icon: _isClaiming
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.play_arrow, size: 18),
            label: Text(
              _isClaiming ? 'CLAIMING...' : 'CLAIM & START INSPECTION',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOtherMechanicLockBanner(bool isDark, Color textColor) {
    final dangerColor = isDark ? AppColors.dangerDark : AppColors.danger;
    return PitCard(
      key: const Key('banner_inspection_locked_other'),
      accentBorderLeft: dangerColor,
      color: dangerColor.withValues(alpha: 0.12),
      borderColor: dangerColor.withValues(alpha: 0.4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline, color: dangerColor, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'READ-ONLY: ASSIGNED TO ANOTHER MECHANIC',
                  style: AppTypography.labelSmall(
                    color: dangerColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'This inspection belongs to another technician. Checklist edits and submission are locked.',
                  style: AppTypography.bodySmall(
                    color: textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmittedBanner(bool isDark, Color textColor) {
    final successColor = isDark ? AppColors.successDark : AppColors.success;
    return PitCard(
      key: const Key('banner_inspection_submitted'),
      accentBorderLeft: successColor,
      color: successColor.withValues(alpha: 0.12),
      borderColor: successColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.lock_clock, color: successColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'INSPECTION COMPLETED & READ-ONLY',
                      style: AppTypography.labelSmall(
                        color: successColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Findings are locked after submission and await Admin estimate preparation.',
                      style: AppTypography.bodySmall(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_inspection_back_to_queue'),
            style: ElevatedButton.styleFrom(
              backgroundColor: successColor,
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

  Widget _buildCompletedStateCard(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final successColor = isDark ? AppColors.successDark : AppColors.success;
    final submittedSummary = _summaryController.text.trim().isNotEmpty
        ? _summaryController.text.trim()
        : (_currentInspection?.summary ??
              'Diagnostic inspection submitted for Admin review.');
    final statusLabel =
        _currentInspection?.status.displayName.toUpperCase() ?? 'COMPLETED';

    return PitCard(
      key: const Key('card_inspection_completed'),
      accentBorderLeft: successColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle, color: successColor, size: 24),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'INSPECTION SUBMITTED',
                      style: AppTypography.headlineSmall(color: textColor),
                    ),
                  ),
                ],
              ),
              StatusBadge(
                label: statusLabel,
                type: StatusBadgeType.success,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Inspection submitted for Admin review. Service order diagnostics are ready for estimate preparation.',
            style: AppTypography.bodyMedium(
              color: textColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceContainerDark
                  : AppColors.surfaceContainerLight,
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'SUBMITTED DIAGNOSTIC SUMMARY ($_evaluatedItemsCount ITEMS EVALUATED)',
                  style: AppTypography.labelSmall(
                    color: secondaryTextColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  submittedSummary,
                  style: AppTypography.bodyMedium(color: textColor),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go(RoutePaths.mechanic);
              }
            },
            icon: const Icon(Icons.arrow_back, size: 18),
            label: const Text('RETURN TO MECHANIC HOME'),
          ),
        ],
      ),
    );
  }

  Widget _buildVehicleTelemetryHeader(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final telemetry = _telemetry!;

    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              // License Plate Display Badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.plateBackground,
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: AppColors.borderStrongLight,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  telemetry.licensePlate,
                  style: AppTypography.telemetryMedium(
                    color: AppColors.plateText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              StatusBadge(
                label: telemetry.assignedBay ?? 'BAY 02',
                type: StatusBadgeType.info,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            telemetry.vehicleDisplayName,
            style: AppTypography.headlineMedium(color: textColor),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed, size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      telemetry.formattedOdometer,
                      style: AppTypography.telemetrySmall(
                        color: secondaryTextColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_outline,
                    size: 16,
                    color: secondaryTextColor,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      telemetry.customerName,
                      style: AppTypography.bodySmall(
                        color: secondaryTextColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.report_problem_outlined,
                size: 18,
                color: AppColors.accentRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CUSTOMER COMPLAINT / INTAKE NOTE',
                      style: AppTypography.labelSmall(
                        color: AppColors.accentRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      telemetry.customerComplaint,
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildScopeHeaderBar(bool isDark, Color textColor) {
    final scopeColor = isDark ? AppColors.infoDark : AppColors.info;
    final mutedText =
        isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final isScoped = !_isUsingStandardFullChecklist;

    return PitCard(
      key: const Key('card_inspection_scope'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      accentBorderLeft: scopeColor,
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          Container(
            key: const Key('chip_inspection_scope'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: scopeColor.withValues(alpha: 0.12),
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(color: scopeColor.withValues(alpha: 0.35)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isScoped ? Icons.checklist_rtl : Icons.verified_outlined,
                  size: 16,
                  color: scopeColor,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _scopeLabel,
                    style: AppTypography.labelMedium(
                      color: scopeColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (MediaQuery.sizeOf(context).width < 400)
                StatusBadge(
                  label: '$_evaluatedItemsCount/$_totalItems CHECKED',
                  type: _isChecklistComplete
                      ? StatusBadgeType.success
                      : StatusBadgeType.warning,
                ),
              Text(
                '$_evaluatedItemsCount / $_totalItems checked',
                key: const Key('text_inspection_progress'),
                style: AppTypography.telemetrySmall(
                  color: mutedText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategorySelector(bool isDark) {
    final categories = _activeCategories.keys;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories.map((category) {
          final isSelected = _selectedCategory == category;
          final isTouched = _touchedCategories.contains(category);

          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: InkWell(
              key: Key('category-tab-$category'),
              onTap: () => setState(() => _selectedCategory = category),
              borderRadius: AppSpacing.roundedSmall,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14.0,
                  vertical: 10.0,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                            ? AppColors.surfaceElevatedDark
                            : AppColors.graphitePrimary)
                      : (isDark
                            ? AppColors.surfaceDark
                            : AppColors.surfaceLight),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: isSelected
                        ? AppColors.accentRed
                        : (isDark
                              ? AppColors.borderDark
                              : AppColors.borderLight),
                    width: isSelected ? 1.5 : 1.0,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isTouched
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 16,
                      color: isTouched
                          ? AppColors.success
                          : (isSelected
                                ? Colors.white70
                                : AppColors.textSecondaryLight),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      category.toUpperCase(),
                      style: AppTypography.labelMedium(
                        color: isSelected
                            ? Colors.white
                            : (isDark
                                  ? AppColors.textPrimaryDark
                                  : AppColors.graphitePrimary),
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCategoryChecklist(
    bool isDark,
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
              style: AppTypography.labelLarge(
                color: textColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (!_isCurrentInspectionSubmitted)
              // Quick action: Mark category as all good
              TextButton.icon(
                key: Key('mark-all-good-$_selectedCategory'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 44),
                ),
                onPressed: isLocked
                    ? null
                    : () => _markAllGoodInCategory(_selectedCategory),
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
          final key = '$_selectedCategory::$itemName';
          final itemState = _itemsState[key];
          if (itemState == null) return const SizedBox.shrink();
          return _buildChecklistItemCard(
            itemState,
            isDark,
            textColor,
            secondaryTextColor,
            isLocked: isLocked,
          );
        }),
      ],
    );
  }

  Widget _buildChecklistItemCard(
    _ItemDiagnosticState itemState,
    bool isDark,
    Color textColor,
    Color secondaryTextColor, {
    bool isLocked = false,
  }) {
    Color conditionColor;
    switch (itemState.condition) {
      case FindingCondition.good:
        conditionColor = AppColors.success;
      case FindingCondition.fair:
        conditionColor = AppColors.warning;
      case FindingCondition.critical:
        conditionColor = AppColors.danger;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: PitCard(
        accentBorderLeft: itemState.isEvaluated ? conditionColor : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    itemState.itemName,
                    style: AppTypography.bodyLarge(
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (itemState.isEvaluated)
                  StatusBadge(
                    label: itemState.condition.displayName.toUpperCase(),
                    color: conditionColor,
                  )
                else
                  Text(
                    'NOT EVALUATED',
                    style: AppTypography.telemetrySmall(
                      color: secondaryTextColor,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // 1. Condition Toggles (Good, Fair, Critical)
            Text(
              'COMPONENT CONDITION',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                _buildConditionButton(
                  itemState: itemState,
                  targetCondition: FindingCondition.good,
                  label: 'Good',
                  color: AppColors.success,
                  isDark: isDark,
                  isLocked: isLocked,
                ),
                const SizedBox(width: 8),
                _buildConditionButton(
                  itemState: itemState,
                  targetCondition: FindingCondition.fair,
                  label: 'Fair',
                  color: AppColors.warning,
                  isDark: isDark,
                  isLocked: isLocked,
                ),
                const SizedBox(width: 8),
                _buildConditionButton(
                  itemState: itemState,
                  targetCondition: FindingCondition.critical,
                  label: 'Critical',
                  color: AppColors.danger,
                  isDark: isDark,
                  isLocked: isLocked,
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 2. Severity Level (Low, Medium, Urgent)
            if (itemState.condition != FindingCondition.good) ...[
              Text(
                'DIAGNOSTIC SEVERITY LEVEL',
                style: AppTypography.labelSmall(
                  color: secondaryTextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  _buildSeverityButton(
                    itemState: itemState,
                    targetSeverity: SeverityLevel.low,
                    label: 'Low Priority',
                    isDark: isDark,
                    isLocked: isLocked,
                  ),
                  const SizedBox(width: 8),
                  _buildSeverityButton(
                    itemState: itemState,
                    targetSeverity: SeverityLevel.medium,
                    label: 'Medium',
                    isDark: isDark,
                    isLocked: isLocked,
                  ),
                  const SizedBox(width: 8),
                  _buildSeverityButton(
                    itemState: itemState,
                    targetSeverity: SeverityLevel.urgent,
                    label: 'Urgent',
                    isDark: isDark,
                    isLocked: isLocked,
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // 3. Mechanic observation notes textfield
            Text(
              'OBSERVATION / DIAGNOSTIC NOTES',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: Key('notes-input-${itemState.itemName}'),
              initialValue: itemState.notes,
              enabled: !isLocked,
              readOnly: isLocked,
              onChanged: isLocked
                  ? null
                  : (val) {
                      itemState.notes = val;
                      if (!itemState.isEvaluated && val.trim().isNotEmpty) {
                        setState(() => itemState.isEvaluated = true);
                      }
                    },
              decoration: InputDecoration(
                hintText: 'e.g. Pad thickness measured at 2.8mm, uneven wear on inner edge',
                filled: true,
                fillColor: isDark
                    ? AppColors.surfaceContainerDark
                    : AppColors.surfaceContainerLight,
                border: OutlineInputBorder(
                  borderRadius: AppSpacing.roundedSmall,
                  borderSide: BorderSide(
                    color: isDark
                        ? AppColors.borderDark
                        : AppColors.borderLight,
                  ),
                ),
              ),
              style: AppTypography.bodySmall(color: textColor),
            ),
            const SizedBox(height: 10),

            // 4. Recommended repair action textfield
            Text(
              'RECOMMENDED REPAIR / PART ACTION',
              style: AppTypography.labelSmall(
                color: secondaryTextColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            TextFormField(
              key: Key('action-input-${itemState.itemName}'),
              initialValue: itemState.recommendedAction,
              enabled: !isLocked,
              readOnly: isLocked,
              onChanged: isLocked
                  ? null
                  : (val) {
                      itemState.recommendedAction = val;
                      if (!itemState.isEvaluated && val.trim().isNotEmpty) {
                        setState(() => itemState.isEvaluated = true);
                      }
                    },
              decoration: InputDecoration(
                hintText:
                    'e.g. Replace front brake pad set & skim/machine rotors',
                filled: true,
                fillColor: isDark
                    ? AppColors.surfaceContainerDark
                    : AppColors.surfaceContainerLight,
                border: OutlineInputBorder(
                  borderRadius: AppSpacing.roundedSmall,
                  borderSide: BorderSide(
                    color: isDark
                        ? AppColors.borderDark
                        : AppColors.borderLight,
                  ),
                ),
              ),
              style: AppTypography.bodySmall(color: textColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConditionButton({
    required _ItemDiagnosticState itemState,
    required FindingCondition targetCondition,
    required String label,
    required Color color,
    required bool isDark,
    bool isLocked = false,
  }) {
    final isSelected =
        itemState.isEvaluated && itemState.condition == targetCondition;

    return Expanded(
      child: InkWell(
        key: Key('condition-${itemState.itemName}-$label'),
        onTap: isLocked
            ? null
            : () {
                setState(() {
                  itemState.condition = targetCondition;
                  itemState.isEvaluated = true;
                });
              },
        borderRadius: AppSpacing.roundedSmall,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.18)
                : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: isSelected ? 2.0 : 1.0,
            ),
          ),
          child: Text(
            label.toUpperCase(),
            style: AppTypography.labelSmall(
              color: isSelected
                  ? color
                  : (isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textSecondaryLight),
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSeverityButton({
    required _ItemDiagnosticState itemState,
    required SeverityLevel targetSeverity,
    required String label,
    required bool isDark,
    bool isLocked = false,
  }) {
    final isSelected = itemState.severity == targetSeverity;
    final color = targetSeverity == SeverityLevel.urgent
        ? AppColors.danger
        : (targetSeverity == SeverityLevel.medium
              ? AppColors.warning
              : AppColors.info);

    return Expanded(
      child: InkWell(
        key: Key('severity-${itemState.itemName}-$label'),
        onTap: isLocked
            ? null
            : () => setState(() => itemState.severity = targetSeverity),
        borderRadius: AppSpacing.roundedSmall,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected
                ? color.withValues(alpha: 0.16)
                : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: isSelected
                  ? color
                  : (isDark ? AppColors.borderDark : AppColors.borderLight),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Text(
            label.toUpperCase(),
            textAlign: TextAlign.center,
            style: AppTypography.labelSmall(
              color: isSelected
                  ? color
                  : (isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.textSecondaryLight),
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummarySection(
    bool isDark,
    Color textColor,
    Color secondaryTextColor, {
    bool isLocked = false,
  }) {
    return PitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.rate_review_outlined,
                size: 20,
                color: AppColors.accentRed,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MASTER INSPECTION SUMMARY & RECOMMENDATIONS',
                  style: AppTypography.labelLarge(
                    color: textColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Provide overall diagnostic findings that will appear on the customer estimate package.',
            style: AppTypography.bodySmall(color: secondaryTextColor),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('inspection-summary-input'),
            controller: _summaryController,
            enabled: !isLocked,
            readOnly: isLocked,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: 'e.g. Powertrain and battery are in healthy condition. Front brake rotors have heat glazing and need resurfacing. Air filter replacement recommended.',
              filled: true,
              fillColor: isDark
                  ? AppColors.surfaceContainerDark
                  : AppColors.surfaceContainerLight,
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
                borderSide: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
            ),
            style: AppTypography.bodyMedium(color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitBar(bool isDark, {bool isLocked = false}) {
    final complete = _isChecklistComplete;
    final catCount = _activeCategories.length;
    final warningIconColor = isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final requirementText = _isUsingStandardFullChecklist
        ? 'Completeness requirement: Evaluate at least 1 item in each of the 5 categories (${_touchedCategories.length}/5 touched) before submission.'
        : 'Completeness requirement: Evaluate at least 1 item in each of the $catCount ${catCount == 1 ? "category" : "categories"} (${_touchedCategories.length}/$catCount touched) before submission.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!complete && !isLocked)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: AppSpacing.roundedSmall,
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: warningIconColor,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    requirementText,
                    style: AppTypography.bodySmall(
                      color: isDark
                          ? AppColors.warningDark
                          : AppColors.graphitePrimary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        SizedBox(
          height: 52,
          child: ElevatedButton(
            key: const Key('btn_submit_inspection'),
            onPressed: (_isSubmitting || isLocked) ? null : _submitInspection,
            style: ElevatedButton.styleFrom(
              backgroundColor: complete
                  ? AppColors.racingRed
                  : AppColors.graphiteSecondary,
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
              elevation: 0,
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.5,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.assignment_turned_in_outlined, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'FINISH & SUBMIT INSPECTION',
                          style: AppTypography.labelLarge(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _CustomizeChecklistSheet extends StatefulWidget {
  const _CustomizeChecklistSheet({
    required this.inspectionId,
    required this.initialItems,
    required this.initialTemplateId,
    required this.initialTemplateName,
    required this.templateRepository,
    required this.inspectionRepository,
  });

  final String inspectionId;
  final List<InspectionCheckItem> initialItems;
  final String? initialTemplateId;
  final String initialTemplateName;
  final IServiceTemplateRepository templateRepository;
  final IInspectionRepository inspectionRepository;

  @override
  State<_CustomizeChecklistSheet> createState() =>
      _CustomizeChecklistSheetState();
}

class _CustomizeChecklistSheetState extends State<_CustomizeChecklistSheet> {
  late List<InspectionCheckItem> _draftItems;
  String? _draftTemplateId;
  late String _draftTemplateName;

  bool _isLoadingTemplates = true;
  String? _templatesError;
  List<ServiceTemplateModel> _templates = [];
  int _templateFilterIndex = 0; // 0 = All, 1 = Templates, 2 = Packages

  final TextEditingController _categoryController = TextEditingController();
  final TextEditingController _itemNameController = TextEditingController();
  String? _customCheckError;

  bool _isSaving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _draftItems = List<InspectionCheckItem>.from(widget.initialItems);
    _draftTemplateId = widget.initialTemplateId;
    _draftTemplateName = widget.initialTemplateName;
    if (_draftItems.isNotEmpty) {
      _categoryController.text = _draftItems.first.category;
    } else {
      _categoryController.text = 'General';
    }
    _fetchTemplates();
  }

  @override
  void dispose() {
    _categoryController.dispose();
    _itemNameController.dispose();
    super.dispose();
  }

  Future<void> _fetchTemplates() async {
    setState(() {
      _isLoadingTemplates = true;
      _templatesError = null;
    });

    final result = await widget.templateRepository.fetchTemplates(activeOnly: true);
    if (!mounted) return;
    result.when(
      success: (list) {
        setState(() {
          _templates = list;
          _isLoadingTemplates = false;
        });
      },
      failure: (err) {
        setState(() {
          _templatesError = err.message;
          _isLoadingTemplates = false;
        });
      },
    );
  }

  void _switchToTemplate(ServiceTemplateModel template) {
    if (template.inspectionItems.isEmpty) return;
    setState(() {
      _draftItems = List<InspectionCheckItem>.from(template.inspectionItems);
      _draftTemplateId = template.id;
      _draftTemplateName = template.name;
      _categoryController.text = _draftItems.first.category;
      _saveError = null;
    });
  }

  void _mergeTemplate(ServiceTemplateModel template) {
    if (template.inspectionItems.isEmpty) return;
    final seen = <String>{
      for (final item in _draftItems)
        '${item.category.toLowerCase()}::${item.itemName.toLowerCase()}',
    };
    final updated = List<InspectionCheckItem>.from(_draftItems);
    var added = 0;
    for (final item in template.inspectionItems) {
      final key = '${item.category.toLowerCase()}::${item.itemName.toLowerCase()}';
      if (seen.add(key)) {
        updated.add(item);
        added++;
      }
    }
    setState(() {
      _draftItems = updated;
      _draftTemplateId = null;
      if (!_draftTemplateName.toLowerCase().contains(template.name.toLowerCase())) {
        _draftTemplateName = _draftTemplateName.isEmpty ||
                _draftTemplateName == 'Full 17-Point Inspection'
            ? 'Custom + ${template.name}'
            : '$_draftTemplateName + ${template.name}';
      }
      _saveError = null;
    });
    if (added == 0 && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('All checks from ${template.name} are already included.'),
          ),
        );
    }
  }

  void _expandToFull17Point() {
    ServiceTemplateModel? fullTpl;
    for (final t in _templates) {
      if (t.isFullInspection) {
        fullTpl = t;
        break;
      }
    }
    if (fullTpl != null && fullTpl.inspectionItems.isNotEmpty) {
      _switchToTemplate(fullTpl);
      return;
    }
    setState(() {
      _draftItems = [
        for (final entry in kStandardInspectionCategories.entries)
          for (final itemName in entry.value)
            InspectionCheckItem(category: entry.key, itemName: itemName),
      ];
      _draftTemplateId = null;
      _draftTemplateName = 'Full 17-Point Inspection';
      _categoryController.text = 'Powertrain';
      _saveError = null;
    });
  }

  void _addCustomCheck() {
    final category = _categoryController.text.trim();
    final itemName = _itemNameController.text.trim();
    if (category.isEmpty) {
      setState(() => _customCheckError = 'Enter a diagnostic category.');
      return;
    }
    if (itemName.isEmpty) {
      setState(() => _customCheckError = 'Enter a check item name.');
      return;
    }
    final duplicate = _draftItems.any(
      (item) =>
          item.category.toLowerCase() == category.toLowerCase() &&
          item.itemName.toLowerCase() == itemName.toLowerCase(),
    );
    if (duplicate) {
      setState(
        () => _customCheckError =
            '"$itemName" already exists in $category.',
      );
      return;
    }

    setState(() {
      _draftItems.add(
        InspectionCheckItem(
          category: category,
          itemName: itemName,
          required: true,
        ),
      );
      _draftTemplateId = null;
      if (_draftTemplateName.isEmpty) {
        _draftTemplateName = 'Custom Checklist';
      }
      _itemNameController.clear();
      _customCheckError = null;
      _saveError = null;
    });
  }

  void _removeItemAt(int index) {
    if (_draftItems.length <= 1) return;
    setState(() {
      _draftItems.removeAt(index);
      _draftTemplateId = null;
      _saveError = null;
    });
  }

  Future<void> _saveSchema() async {
    if (_draftItems.isEmpty) {
      setState(() => _saveError = 'Keep at least 1 diagnostic check item.');
      return;
    }
    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    final resolvedName = _draftTemplateName.trim().isNotEmpty
        ? _draftTemplateName.trim()
        : 'Custom Checklist';

    final res = await widget.inspectionRepository.updateChecklistSchema(
      inspectionId: widget.inspectionId,
      checklistSchema: _draftItems,
      templateId: _draftTemplateId,
      templateName: resolvedName,
    );

    if (!mounted) return;
    res.when(
      success: (updated) {
        final normalized = (updated.checklistSchema == null ||
                updated.checklistSchema!.isEmpty)
            ? updated.copyWith(
                checklistSchema: _draftItems,
                templateId: _draftTemplateId,
                templateName: resolvedName,
              )
            : updated;
        Navigator.of(context).pop(normalized);
      },
      failure: (err) {
        setState(() {
          _isSaving = false;
          _saveError = err.message;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBg =
        isDark ? AppColors.surfaceElevatedDark : AppColors.backgroundLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final dangerText = isDark ? AppColors.dangerDark : AppColors.racingRed;
    final infoColor = isDark ? AppColors.infoDark : AppColors.info;

    final filteredTemplates = _templates.where((t) {
      if (_templateFilterIndex == 1) return !t.isPackage;
      if (_templateFilterIndex == 2) return t.isPackage;
      return true;
    }).toList();

    final categorySuggestions = <String>{
      ..._draftItems.map((e) => e.category),
      'Powertrain',
      'Brakes',
      'Electrical & Battery',
      'Tires & Chassis',
      'General',
    }.take(6).toList();

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Material(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Customize Checklist',
                              style: AppTypography.headlineSmall(
                                color: textColor,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Switch or merge templates, add checks, or trim scope.',
                              style: AppTypography.bodySmall(color: mutedColor),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('btn_close_customize_sheet'),
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        tooltip: 'Close',
                        icon: Icon(Icons.close, color: textColor),
                        onPressed:
                            _isSaving ? null : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderColor),

                // Scrollable Body
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Quick Actions & Scope
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            StatusBadge(
                              label: '${_draftItems.length} CHECK ITEMS',
                              type: StatusBadgeType.info,
                            ),
                            OutlinedButton.icon(
                              key: const Key('btn_expand_full_17'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                foregroundColor: infoColor,
                                side: BorderSide(color: infoColor),
                              ),
                              onPressed:
                                  _isSaving ? null : _expandToFull17Point,
                              icon: const Icon(Icons.open_in_full, size: 16),
                              label: const Text('Expand to Full 17-Point'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Switch or Merge Templates / Packages
                        Text(
                          'SWITCH OR MERGE TEMPLATE / PACKAGE',
                          style: AppTypography.labelSmall(
                            color: mutedColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final entry in const [
                              (0, 'All'),
                              (1, 'Templates'),
                              (2, 'Packages'),
                            ])
                              ChoiceChip(
                                key: Key('chip_tpl_filter_${entry.$1}'),
                                materialTapTargetSize:
                                    MaterialTapTargetSize.padded,
                                label: Text(entry.$2),
                                selected: _templateFilterIndex == entry.$1,
                                selectedColor:
                                    AppColors.racingRed.withValues(alpha: 0.14),
                                labelStyle: AppTypography.labelSmall(
                                  color: _templateFilterIndex == entry.$1
                                      ? (isDark
                                          ? AppColors.accentRed
                                          : AppColors.racingRed)
                                      : textColor,
                                  fontWeight: FontWeight.w700,
                                ),
                                onSelected: (_) => setState(
                                  () => _templateFilterIndex = entry.$1,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_isLoadingTemplates)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (_templatesError != null)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.1),
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: AppColors.danger.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Text(
                                  'Unable to load template catalog.',
                                  style: AppTypography.bodySmall(
                                    color: dangerText,
                                  ),
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(44, 44),
                                  ),
                                  onPressed: _fetchTemplates,
                                  icon: const Icon(Icons.refresh, size: 16),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          )
                        else if (filteredTemplates.isEmpty)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(color: borderColor),
                            ),
                            child: Text(
                              'No active templates match this filter.',
                              style: AppTypography.bodySmall(color: mutedColor),
                            ),
                          )
                        else
                          ...filteredTemplates.map((tpl) {
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: cardBg,
                                borderRadius: AppSpacing.roundedSmall,
                                border: Border.all(
                                  color: _draftTemplateId == tpl.id
                                      ? AppColors.racingRed
                                      : borderColor,
                                  width: _draftTemplateId == tpl.id ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        tpl.name,
                                        style: AppTypography.labelMedium(
                                          color: textColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      StatusBadge(
                                        label: tpl.templateKind.label,
                                        type: tpl.isPackage
                                            ? StatusBadgeType.warning
                                            : StatusBadgeType.info,
                                      ),
                                      Text(
                                        '${tpl.checkCount} checks',
                                        style: AppTypography.telemetrySmall(
                                          color: mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      OutlinedButton(
                                        key: Key(
                                          'btn_switch_template_${tpl.id}',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(44, 44),
                                          foregroundColor: isDark
                                              ? AppColors.accentRed
                                              : AppColors.racingRed,
                                          side: BorderSide(
                                            color: isDark
                                                ? AppColors.accentRed
                                                : AppColors.racingRed,
                                          ),
                                        ),
                                        onPressed: _isSaving
                                            ? null
                                            : () => _switchToTemplate(tpl),
                                        child: const Text('Switch'),
                                      ),
                                      OutlinedButton(
                                        key: Key(
                                          'btn_merge_template_${tpl.id}',
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(44, 44),
                                          foregroundColor: infoColor,
                                          side: BorderSide(color: infoColor),
                                        ),
                                        onPressed: _isSaving
                                            ? null
                                            : () => _mergeTemplate(tpl),
                                        child: const Text('+ Merge'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),

                        const SizedBox(height: 16),
                        // Add Custom Check
                        Text(
                          'ADD CUSTOM CHECK',
                          style: AppTypography.labelSmall(
                            color: mutedColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: categorySuggestions.map((cat) {
                            return ActionChip(
                              materialTapTargetSize:
                                  MaterialTapTargetSize.padded,
                              label: Text(
                                cat,
                                style: AppTypography.labelSmall(color: textColor),
                              ),
                              onPressed: _isSaving
                                  ? null
                                  : () => setState(() {
                                        _categoryController.text = cat;
                                        _customCheckError = null;
                                      }),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          key: const Key('input_custom_check_category'),
                          controller: _categoryController,
                          enabled: !_isSaving,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            hintText: 'e.g. Brakes & Suspension',
                            border: OutlineInputBorder(),
                          ),
                          style: AppTypography.bodySmall(color: textColor),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          key: const Key('input_custom_check_item_name'),
                          controller: _itemNameController,
                          enabled: !_isSaving,
                          decoration: const InputDecoration(
                            labelText: 'Check Item Name',
                            hintText: 'e.g. Rear Caliper Slide Play',
                            border: OutlineInputBorder(),
                          ),
                          style: AppTypography.bodySmall(color: textColor),
                        ),
                        if (_customCheckError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _customCheckError!,
                            style: AppTypography.bodySmall(
                              color: dangerText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            key: const Key('btn_add_custom_check'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              foregroundColor: textColor,
                            ),
                            onPressed: _isSaving ? null : _addCustomCheck,
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('+ Add Custom Check'),
                          ),
                        ),

                        const SizedBox(height: 18),
                        // Current Checklist Items
                        Text(
                          'ACTIVE CHECKLIST ITEMS (${_draftItems.length})',
                          style: AppTypography.labelSmall(
                            color: mutedColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ..._draftItems.asMap().entries.map((entry) {
                          final index = entry.key;
                          final item = entry.value;
                          final canRemove = _draftItems.length > 1 && !_isSaving;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.itemName,
                                        style: AppTypography.bodySmall(
                                          color: textColor,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      Text(
                                        item.category,
                                        style: AppTypography.telemetrySmall(
                                          color: mutedColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: Key('btn_remove_check_item_$index'),
                                  constraints: const BoxConstraints(
                                    minWidth: 44,
                                    minHeight: 44,
                                  ),
                                  tooltip: canRemove
                                      ? 'Remove check item'
                                      : 'At least 1 item required',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: canRemove ? dangerText : mutedColor,
                                    size: 20,
                                  ),
                                  onPressed: canRemove
                                      ? () => _removeItemAt(index)
                                      : null,
                                ),
                              ],
                            ),
                          );
                        }),
                        if (_saveError != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.12),
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: AppColors.danger.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              _saveError!,
                              style: AppTypography.bodySmall(
                                color: dangerText,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                // Sticky Footer
                Divider(height: 1, color: borderColor),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton.icon(
                    key: const Key('btn_save_checklist_schema'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.racingRed,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSpacing.roundedSmall,
                      ),
                    ),
                    onPressed: _isSaving ? null : _saveSchema,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : 'Save Checklist (${_draftItems.length} items)',
                      style: AppTypography.labelLarge(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
