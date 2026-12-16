import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_inspection_review_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_inspection_review_dialogs.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/inspections/data/models/inspection_finding_model.dart';
import 'package:pitmate/features/inspections/data/models/inspection_model.dart';
import 'package:pitmate/features/inspections/data/models/service_order_telemetry.dart';
import 'package:pitmate/features/inspections/data/repositories/inspection_repository.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Inspection & Diagnostic Review Screen.
///
/// Data flow: `_loadReviewData` loads the selected service order's inspection,
/// findings, mid-repair additional findings, active mechanics, and primary
/// estimate lock status, then coordinates UI cards and dialogs from
/// `admin_inspection_review_cards.dart` and `admin_inspection_review_dialogs.dart`.
class AdminInspectionReviewScreen extends ConsumerStatefulWidget {
  const AdminInspectionReviewScreen({
    super.key,
    this.serviceOrderId,
    this.inspectionId,
    this.repository,
    this.templateRepository,
    this.onCreateEstimate,
    this.initialAdditionalFindings,
    this.initialMechanics,
    this.initialPrimaryEstimates,
    this.onAssignAdditionalInspectionOverride,
    this.onCreateSupplementaryEstimateOverride,
    this.onAssignInspectionMechanicOverride,
    this.onUpdateAdditionalFindingStatusOverride,
  });

  final String? serviceOrderId;
  final String? inspectionId;
  final IInspectionRepository? repository;
  final IServiceTemplateRepository? templateRepository;
  final VoidCallback? onCreateEstimate;
  final List<Map<String, dynamic>>? initialAdditionalFindings;
  final List<Map<String, dynamic>>? initialMechanics;
  final List<Map<String, dynamic>>? initialPrimaryEstimates;
  final Future<void> Function(
    String serviceOrderId,
    String mechanicId,
    String? notes,
  )? onAssignAdditionalInspectionOverride;
  final Future<void> Function({
    required String serviceOrderId,
    required List<Map<String, dynamic>> items,
    required double taxPercent,
    String? notes,
  })? onCreateSupplementaryEstimateOverride;
  final Future<void> Function(
    String inspectionId,
    String mechanicId,
  )? onAssignInspectionMechanicOverride;
  final Future<void> Function(
    String findingId,
    String status,
  )? onUpdateAdditionalFindingStatusOverride;

  @override
  ConsumerState<AdminInspectionReviewScreen> createState() =>
      _AdminInspectionReviewScreenState();
}

class _AdminInspectionReviewScreenState
    extends ConsumerState<AdminInspectionReviewScreen> {
  static const Set<String> _activeEstimateStatuses = {
    'sent',
    'approved',
    'partially_approved',
  };

  static const Set<String> _lockedOrderStatuses = {
    'estimate_approved',
    'in_progress',
    'qc_pending',
    'completed',
    'closed',
    'cancelled',
  };

  late final IInspectionRepository _repository;
  late final IServiceTemplateRepository _templateRepository;
  bool _isLoading = true;
  bool _isAssigningMechanic = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _availableInspections = [];
  String? _selectedInspectionId;
  String? _selectedOrderId;

  InspectionModel? _inspection;
  ServiceOrderTelemetry? _telemetry;
  List<InspectionFinding> _findings = [];
  List<Map<String, dynamic>> _additionalFindings = [];
  List<Map<String, dynamic>> _mechanics = [];
  List<Map<String, dynamic>> _primaryEstimates = [];
  final Set<String> _updatingFindingIds = {};
  double _taxPercent = 11.0;
  String _activeFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? ref.read(inspectionRepositoryProvider);
    _templateRepository = widget.templateRepository ??
        ref.read(serviceTemplateRepositoryProvider);
    if (widget.initialAdditionalFindings != null) {
      _additionalFindings = widget.initialAdditionalFindings!
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (widget.initialMechanics != null) {
      _mechanics = widget.initialMechanics!
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    if (widget.initialPrimaryEstimates != null) {
      _primaryEstimates = widget.initialPrimaryEstimates!
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) => e['is_supplementary'] != true)
          .toList();
    }
    _loadReviewData();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  bool get _hasSupabaseOrInjectedRepo =>
      widget.repository != null || _tryGetClient() != null;

  Future<void> _loadReviewData({
    String? overrideOrderId,
    String? overrideInspectionId,
    bool silent = false,
  }) async {
    if (!_hasSupabaseOrInjectedRepo) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      String? targetOrderId =
          overrideOrderId ?? _selectedOrderId ?? widget.serviceOrderId;
      String? targetInspectionId =
          overrideInspectionId ?? _selectedInspectionId ?? widget.inspectionId;
      if (!silent) {
        targetOrderId = overrideOrderId ?? widget.serviceOrderId;
        targetInspectionId = overrideInspectionId ?? widget.inspectionId;
      }

      if (targetOrderId == null && targetInspectionId == null) {
        final listRes = await _repository.fetchInspectionsList();
        if (listRes.isFailure) {
          if (mounted) {
            setState(() {
              _errorMessage = listRes.exceptionOrNull?.message ??
                  'Failed to load inspections.';
              _isLoading = false;
            });
          }
          return;
        }

        final list = listRes.dataOrNull ?? [];
        _availableInspections = list;
        if (list.isEmpty) {
          if (mounted) {
            setState(() {
              _telemetry = null;
              _inspection = null;
              _findings = [];
              if (widget.initialAdditionalFindings == null) {
                _additionalFindings = [];
              }
              if (widget.initialPrimaryEstimates == null) {
                _primaryEstimates = [];
              }
              _selectedInspectionId = null;
              _selectedOrderId = null;
              _isLoading = false;
            });
          }
          return;
        }

        final preferred = list.firstWhere(
          (row) => row['status'] == 'completed',
          orElse: () => list.first,
        );
        targetInspectionId = preferred['id'] as String?;
        targetOrderId = preferred['service_order_id'] as String?;
      } else if (_availableInspections.isEmpty) {
        final listRes = await _repository.fetchInspectionsList();
        if (listRes.isSuccess) {
          _availableInspections = listRes.dataOrNull ?? [];
        }
      }

      _selectedInspectionId = targetInspectionId;
      _selectedOrderId = targetOrderId;

      if (targetOrderId == null || targetOrderId.isEmpty) {
        if (mounted) {
          setState(() {
            _telemetry = null;
            _inspection = null;
            _findings = [];
            if (widget.initialAdditionalFindings == null) {
              _additionalFindings = [];
            }
            if (widget.initialPrimaryEstimates == null) {
              _primaryEstimates = [];
            }
            _isLoading = false;
          });
        }
        return;
      }

      final telemetryResult =
          await _repository.fetchOrderTelemetry(targetOrderId);
      if (telemetryResult.isFailure) {
        if (mounted) {
          setState(() {
            _errorMessage = telemetryResult.exceptionOrNull?.message ??
                'Failed to load service order telemetry.';
            _isLoading = false;
          });
        }
        return;
      }
      _telemetry = telemetryResult.dataOrNull;

      if (targetInspectionId != null && targetInspectionId.isNotEmpty) {
        final inspRes =
            await _repository.fetchInspectionById(targetInspectionId);
        if (inspRes.isFailure) {
          if (mounted) {
            setState(() {
              _errorMessage = inspRes.exceptionOrNull?.message ??
                  'Failed to load inspection record.';
              _isLoading = false;
            });
          }
          return;
        }
        _inspection = inspRes.dataOrNull;
      } else {
        final inspRes =
            await _repository.fetchInspectionByOrderId(targetOrderId);
        if (inspRes.isFailure) {
          if (mounted) {
            setState(() {
              _errorMessage = inspRes.exceptionOrNull?.message ??
                  'Failed to load inspection for order.';
              _isLoading = false;
            });
          }
          return;
        }
        _inspection = inspRes.dataOrNull;
      }

      if (_inspection != null) {
        _selectedInspectionId = _inspection!.id;
        final findingsRes =
            await _repository.fetchInspectionFindings(_inspection!.id);
        if (findingsRes.isSuccess) {
          _findings = findingsRes.dataOrNull ?? [];
        } else {
          _findings = [];
          _errorMessage = findingsRes.exceptionOrNull?.message;
        }
      } else {
        _findings = [];
      }

      await _loadAdditionalContext(targetOrderId);

      if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load inspection review: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<List<Map<String, dynamic>>> _fetchActiveMechanics(
    SupabaseClient client,
  ) async {
    final mechRows = await client
        .from('profiles')
        .select('id, full_name, phone_number')
        .eq('role', 'mechanic')
        .order('full_name', ascending: true);
    return List<Map<String, dynamic>>.from(mechRows as List);
  }

  Future<void> _loadAdditionalContext(String orderId) async {
    final client = _tryGetClient();
    if (client == null) return;

    if (widget.initialPrimaryEstimates == null) {
      try {
        final estRows = await client
            .from('estimates')
            .select(
              'id, service_order_id, status, revision_number, is_supplementary, created_at',
            )
            .eq('service_order_id', orderId)
            .order('revision_number', ascending: false);
        _primaryEstimates = List<Map<String, dynamic>>.from(estRows as List)
            .where((row) => row['is_supplementary'] != true)
            .toList();
      } catch (_) {}
    }

    if (widget.initialAdditionalFindings == null) {
      try {
        final addRows = await client
            .from('service_order_additional_findings')
            .select(
              'id, service_order_id, task_id, reported_by, title, description, severity, status, created_at, profiles(full_name)',
            )
            .eq('service_order_id', orderId)
            .order('created_at', ascending: false);
        _additionalFindings = (addRows as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      } catch (_) {}
    }

    if (widget.initialMechanics == null && _mechanics.isEmpty) {
      try {
        _mechanics = await _fetchActiveMechanics(client);
      } catch (_) {}
    }

    try {
      final settings = await client
          .from('workshop_settings')
          .select('tax_percent')
          .limit(1)
          .maybeSingle();
      final rawTax = settings?['tax_percent'];
      if (rawTax is num) {
        _taxPercent = rawTax.toDouble();
      }
    } catch (_) {}
  }

  Map<String, dynamic>? get _activePrimaryEstimate {
    for (final est in _primaryEstimates) {
      if (est['is_supplementary'] == true) continue;
      final status = (est['status'] as String? ?? '').toLowerCase().trim();
      if (_activeEstimateStatuses.contains(status)) {
        return est;
      }
    }
    return null;
  }

  bool get _isPrimaryEstimateLocked {
    if (_activePrimaryEstimate != null) return true;
    final orderStatus = (_telemetry?.status ?? '').toLowerCase().trim();
    return _lockedOrderStatuses.contains(orderStatus);
  }

  bool get _isPrimaryEstimatePendingApproval {
    final activeStatus = (_activePrimaryEstimate?['status'] as String? ?? '')
        .toLowerCase()
        .trim();
    if (activeStatus == 'sent') return true;
    final orderStatus = (_telemetry?.status ?? '').toLowerCase().trim();
    return orderStatus == 'estimate_pending';
  }

  bool get _canAssignInspectionMechanic =>
      _inspection != null &&
      _inspection!.status != InspectionStatus.completed &&
      _inspection!.status != InspectionStatus.reviewed;

  bool get _canEditChecklistScope =>
      _inspection != null &&
      (_inspection!.status == InspectionStatus.assigned ||
          _inspection!.status == InspectionStatus.inProgress);

  String _resolveWorkflowBadgeLabel() {
    final insp = _inspection;
    final tel = _telemetry;
    final rawName =
        (insp?.templateName ?? tel?.serviceTemplateName ?? '').trim();
    final checkCount = insp?.checklistSchema?.length;
    final baseName = rawName.isNotEmpty
        ? rawName
        : switch (tel?.workflowMode) {
            'full' => 'Full 17-Point Inspection',
            'custom' => 'Custom Checklist',
            _ => 'Scoped Inspection',
          };
    if (checkCount != null && checkCount > 0) {
      return '$baseName ($checkCount checks)';
    }
    return baseName;
  }

  Future<void> _openEditChecklistScopeDialog() async {
    final inspection = _inspection;
    if (inspection == null || !_canEditChecklistScope) return;

    final updated = await showDialog<InspectionModel>(
      context: context,
      builder: (_) => EditChecklistScopeDialog(
        inspection: inspection,
        orderNumber: _telemetry?.orderNumber ?? inspection.serviceOrderId,
        inspectionRepository: _repository,
        templateRepository: _templateRepository,
        initialScopeName:
            _telemetry?.serviceTemplateName ?? inspection.templateName,
      ),
    );

    if (updated != null && mounted) {
      setState(() {
        _inspection = updated;
        for (var i = 0; i < _availableInspections.length; i++) {
          if (_availableInspections[i]['id'] == updated.id) {
            _availableInspections[i] = {
              ..._availableInspections[i],
              'template_id': updated.templateId,
              'template_name': updated.templateName,
              'checklist_schema':
                  updated.checklistSchema?.map((e) => e.toJson()).toList(),
            };
          }
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Checklist scope updated (${updated.checklistSchema?.length ?? 0} checks).',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  String? get _resolvedInspectionMechanicName {
    final mechId = _inspection?.mechanicId;
    if (mechId == null || mechId.isEmpty) return null;
    for (final m in _mechanics) {
      if (m['id'] == mechId) {
        final name = (m['full_name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    for (final row in _availableInspections) {
      if (row['id'] == _inspection?.id) {
        final mech = row['mechanic'] as Map<String, dynamic>?;
        final name = (mech?['full_name'] as String?)?.trim();
        if (name != null && name.isNotEmpty) return name;
      }
    }
    return mechId;
  }

  int get _criticalCount =>
      _findings.where((f) => f.condition == FindingCondition.critical).length;
  int get _fairCount =>
      _findings.where((f) => f.condition == FindingCondition.fair).length;
  int get _goodCount =>
      _findings.where((f) => f.condition == FindingCondition.good).length;

  List<InspectionFinding> get _filteredFindings {
    switch (_activeFilter) {
      case 'CRITICAL':
        return _findings
            .where((f) => f.condition == FindingCondition.critical)
            .toList();
      case 'FAIR':
        return _findings
            .where((f) => f.condition == FindingCondition.fair)
            .toList();
      case 'GOOD':
        return _findings
            .where((f) => f.condition == FindingCondition.good)
            .toList();
      default:
        return _findings;
    }
  }

  Future<void> _openAssignInspectionMechanicDialog() async {
    final inspection = _inspection;
    if (inspection == null || !_canAssignInspectionMechanic) return;

    final client = _tryGetClient();
    if (_mechanics.isEmpty && client != null && widget.initialMechanics == null) {
      try {
        final loadedMechanics = await _fetchActiveMechanics(client);
        if (mounted) {
          setState(() => _mechanics = loadedMechanics);
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final selectedMechanicId = await showDialog<String>(
      context: context,
      builder: (_) => AssignInspectionMechanicDialog(
        orderNumber: _telemetry?.orderNumber ?? inspection.serviceOrderId,
        currentMechanicId: inspection.mechanicId,
        mechanics: _mechanics,
      ),
    );

    if (selectedMechanicId == null || selectedMechanicId.isEmpty || !mounted) {
      return;
    }

    setState(() => _isAssigningMechanic = true);
    try {
      if (widget.onAssignInspectionMechanicOverride != null) {
        await widget.onAssignInspectionMechanicOverride!(
          inspection.id,
          selectedMechanicId,
        );
        if (mounted) {
          setState(() {
            _inspection = inspection.copyWith(mechanicId: selectedMechanicId);
          });
        }
      } else {
        final baseRepo = _repository;
        final repo = baseRepo is InspectionRepository
            ? baseRepo
            : InspectionRepository(client);
        final res = await repo.assignInspectionMechanic(
          inspectionId: inspection.id,
          mechanicId: selectedMechanicId,
        );
        if (res.isFailure) {
          throw StateError(
            res.exceptionOrNull?.message ?? 'Failed to assign mechanic.',
          );
        }
        if (mounted && res.dataOrNull != null) {
          setState(() => _inspection = res.dataOrNull);
        }
        if (client != null) {
          final listRes = await _repository.fetchInspectionsList();
          if (listRes.isSuccess && mounted) {
            _availableInspections = listRes.dataOrNull ?? [];
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Inspection mechanic assigned.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to assign mechanic: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isAssigningMechanic = false);
    }
  }

  Future<void> _updateAdditionalFindingStatus(
    String findingId,
    String nextStatus, {
    bool showFeedback = true,
  }) async {
    if (findingId.isEmpty) return;
    if (mounted) {
      setState(() => _updatingFindingIds.add(findingId));
    }
    try {
      if (widget.onUpdateAdditionalFindingStatusOverride != null) {
        await widget.onUpdateAdditionalFindingStatusOverride!(
          findingId,
          nextStatus,
        );
      } else {
        final client = _tryGetClient();
        if (client == null) {
          throw StateError('Supabase client is not initialized.');
        }
        await ServiceOperationsRepository(client: client)
            .updateAdditionalFindingStatus(
          findingId: findingId,
          status: nextStatus,
        );
      }

      if (mounted) {
        setState(() {
          for (var i = 0; i < _additionalFindings.length; i++) {
            if (_additionalFindings[i]['id'] == findingId) {
              _additionalFindings[i] = {
                ..._additionalFindings[i],
                'status': nextStatus,
              };
            }
          }
        });
        if (showFeedback) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Finding marked as $nextStatus.'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted && showFeedback) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to update finding: $e'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _updatingFindingIds.remove(findingId));
      }
    }
  }

  void _navigateToEstimate() {
    if (widget.onCreateEstimate != null) {
      widget.onCreateEstimate!();
      return;
    }

    final orderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId ?? '';
    final orderNum = _telemetry?.orderNumber ?? orderId;
    final inspId = _inspection?.id ?? '';

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.calculate_outlined,
              color: AppColors.accentRed,
              size: 28,
            ),
            const SizedBox(width: 8),
            Text('CREATE ESTIMATE', style: AppTypography.headlineSmall()),
          ],
        ),
        content: Text(
          'Diagnostic findings from inspection ${inspId.isNotEmpty ? inspId : orderNum} will be loaded into Estimate Builder for Service Order $orderNum.\n\n• $_criticalCount Critical items requiring immediate authorization\n• $_fairCount Fair items recommended for maintenance',
          style: AppTypography.bodyMedium(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'CANCEL',
              style: AppTypography.labelLarge(
                color: AppColors.textSecondaryLight,
              ),
            ),
          ),
          ElevatedButton(
            key: const Key('confirm-create-estimate-button'),
            onPressed: () {
              Navigator.of(ctx).pop();
              context.go('${RoutePaths.adminEstimateBuilder}?orderId=$orderId');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
            ),
            child: Text(
              'PROCEED TO ESTIMATE',
              style: AppTypography.labelLarge(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openAssignAdditionalInspectionDialog() async {
    final orderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId;
    if (orderId == null || orderId.isEmpty) return;

    final client = _tryGetClient();
    if (_mechanics.isEmpty && client != null && widget.initialMechanics == null) {
      try {
        final loadedMechanics = await _fetchActiveMechanics(client);
        if (mounted) {
          setState(() => _mechanics = loadedMechanics);
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final assigned = await showDialog<bool>(
      context: context,
      builder: (_) => AssignAdditionalInspectionDialog(
        orderNumber: _telemetry?.orderNumber ?? orderId,
        mechanics: _mechanics,
        onAssign: (mechanicId, notes) async {
          if (widget.onAssignAdditionalInspectionOverride != null) {
            await widget.onAssignAdditionalInspectionOverride!(
              orderId,
              mechanicId,
              notes,
            );
            return;
          }
          final supabase = _tryGetClient();
          if (supabase == null) {
            throw StateError('Supabase client is not initialized.');
          }
          await supabase.rpc(
            'create_additional_inspection',
            params: {
              'p_service_order_id': orderId,
              'p_mechanic_id': mechanicId,
              'p_notes': notes?.isNotEmpty == true ? notes : null,
            },
          );
        },
      ),
    );

    if (assigned == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Additional inspection assigned to technician.'),
          backgroundColor: AppColors.success,
        ),
      );
      if (widget.repository != null || client != null) {
        final listRes = await _repository.fetchInspectionsList();
        if (listRes.isSuccess && mounted) {
          _availableInspections = listRes.dataOrNull ?? [];
        }
        await _loadReviewData(
          overrideOrderId: orderId,
          overrideInspectionId: _selectedInspectionId,
        );
      }
    }
  }

  Future<void> _openSupplementaryEstimateDialog({
    List<Map<String, dynamic>>? targetFindings,
  }) async {
    final orderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId;
    final seedSource = targetFindings ?? _additionalFindings;
    if (orderId == null || orderId.isEmpty || seedSource.isEmpty) {
      return;
    }

    final unresolved = seedSource.where((f) {
      final status = (f['status'] as String? ?? 'reported').toLowerCase();
      return status == 'reported' || status == 'reviewed';
    }).toList();
    final findingsForDialog = unresolved.isNotEmpty ? unresolved : seedSource;
    final linkedFindingIds = findingsForDialog
        .where((f) {
          final status = (f['status'] as String? ?? 'reported').toLowerCase();
          return status == 'reported' || status == 'reviewed';
        })
        .map((f) => f['id'] as String?)
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toList();

    var approvedAtCounter = false;

    Future<void> persistSupplementary({
      required List<Map<String, dynamic>> items,
      required int subtotalCents,
      required int taxCents,
      required int totalCents,
      required String? notes,
      required bool authorizeNow,
    }) async {
      if (widget.onCreateSupplementaryEstimateOverride != null) {
        await widget.onCreateSupplementaryEstimateOverride!(
          serviceOrderId: orderId,
          items: items,
          taxPercent: _taxPercent,
          notes: notes,
        );
        return;
      }
      final supabase = _tryGetClient();
      if (supabase == null) {
        throw StateError('Supabase client is not initialized.');
      }
      final revRows = await supabase
          .from('estimates')
          .select('revision_number')
          .eq('service_order_id', orderId)
          .order('revision_number', ascending: false)
          .limit(1);
      final maxRev = revRows.isNotEmpty
          ? (revRows.first['revision_number'] as num?)?.toInt() ?? 0
          : 0;

      final createdEst = await supabase
          .from('estimates')
          .insert({
            'service_order_id': orderId,
            'inspection_id': _inspection?.id,
            'revision_number': maxRev + 1,
            'status': 'draft',
            'is_supplementary': true,
            'tax_percent': _taxPercent,
            'subtotal_cents': subtotalCents,
            'tax_cents': taxCents,
            'discount_cents': 0,
            'total_cents': totalCents,
            'notes': notes?.isNotEmpty == true ? notes : null,
            'created_by': supabase.auth.currentUser?.id,
          })
          .select()
          .single();

      final estId = createdEst['id'] as String;
      final insertedItems = await supabase
          .from('estimate_items')
          .insert(
            items
                .map(
                  (item) => {
                    'estimate_id': estId,
                    'item_type': item['item_type'],
                    'description': item['description'],
                    'quantity': item['quantity'],
                    'unit_price_cents': item['unit_price_cents'],
                    'total_price_cents': item['total_price_cents'],
                    'is_optional': false,
                    'authorization_status': 'pending',
                  },
                )
                .toList(),
          )
          .select('id');

      await supabase.rpc(
        'publish_estimate_to_customer',
        params: {'p_estimate_id': estId},
      );

      if (authorizeNow) {
        approvedAtCounter = true;
        final itemIds = (insertedItems as List)
            .map((r) => (r as Map<String, dynamic>)['id'] as String?)
            .whereType<String>()
            .toList();
        await supabase.rpc(
          'authorize_estimate_items',
          params: {
            'p_estimate_id': estId,
            'p_approved_item_ids': itemIds,
            'p_rejected_item_ids': <String>[],
            'p_notes': notes?.isNotEmpty == true
                ? notes
                : 'Supplementary estimate approved at admin counter',
            'p_preferred_payment_method': null,
          },
        );
      }
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => SupplementaryEstimateDialog(
        orderNumber: _telemetry?.orderNumber ?? orderId,
        additionalFindings: findingsForDialog,
        taxPercent: _taxPercent,
        onSubmit: ({
          required List<Map<String, dynamic>> items,
          required int subtotalCents,
          required int taxCents,
          required int totalCents,
          required String? notes,
        }) =>
            persistSupplementary(
          items: items,
          subtotalCents: subtotalCents,
          taxCents: taxCents,
          totalCents: totalCents,
          notes: notes,
          authorizeNow: false,
        ),
        onApproveAtCounter: ({
          required List<Map<String, dynamic>> items,
          required int subtotalCents,
          required int taxCents,
          required int totalCents,
          required String? notes,
        }) =>
            persistSupplementary(
          items: items,
          subtotalCents: subtotalCents,
          taxCents: taxCents,
          totalCents: totalCents,
          notes: notes,
          authorizeNow: true,
        ),
      ),
    );

    if (saved == true && mounted) {
      final client = _tryGetClient();
      for (final findingId in linkedFindingIds) {
        if (widget.onUpdateAdditionalFindingStatusOverride != null ||
            client != null) {
          await _updateAdditionalFindingStatus(
            findingId,
            'estimated',
            showFeedback: false,
          );
        } else {
          setState(() {
            for (var i = 0; i < _additionalFindings.length; i++) {
              if (_additionalFindings[i]['id'] == findingId) {
                _additionalFindings[i] = {
                  ..._additionalFindings[i],
                  'status': 'estimated',
                };
              }
            }
          });
        }
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approvedAtCounter
                ? 'Supplementary estimate approved at Admin Counter.'
                : 'Supplementary estimate published to customer.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      if (widget.initialAdditionalFindings == null && client != null) {
        await _loadReviewData(
          overrideOrderId: orderId,
          overrideInspectionId: _selectedInspectionId,
        );
      }
    }
  }

  String _buildLockExplanation() {
    final activeEst = _activePrimaryEstimate;
    final orderStatus = (_telemetry?.status ?? '').toLowerCase().trim();
    if (activeEst != null) {
      final rev = activeEst['revision_number'] ?? 1;
      final estStatus = (activeEst['status'] as String? ?? 'sent')
          .toUpperCase()
          .replaceAll('_', ' ');
      return 'A primary estimate (Revision #$rev, $estStatus) already exists for this service order. Creating a duplicate primary estimate is locked.';
    }
    final orderLabel = orderStatus.toUpperCase().replaceAll('_', ' ');
    return 'Service order status is $orderLabel. Repair execution or authorization is already underway, so creating a new primary estimate is locked.';
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _loadReviewData(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryTextColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    return ResponsiveRoleScaffold(
      roleTitle: 'Diagnostic Review',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 4,
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.adminNavItems,
        i,
        currentIndex: 4,
      ),
      navItems: RoleNavigation.adminNavItems,
      showBackButton: true,
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(RoutePaths.adminWorkshopFloor);
        }
      },
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      telemetryNotice: _inspection != null
          ? 'STATUS: ${_inspection!.status.displayName.toUpperCase()}'
          : 'NO ACTIVE INSPECTION',
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh Inspections',
          onPressed: () => _loadReviewData(),
        ),
        if (_inspection != null && MediaQuery.sizeOf(context).width >= 600)
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Center(
              child: StatusBadge(
                label: _inspection!.status.displayName.toUpperCase(),
                type: _inspection!.status.isCompleted
                    ? StatusBadgeType.success
                    : StatusBadgeType.inProgress,
              ),
            ),
          ),
      ],
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _buildBodyContent(textColor, secondaryTextColor),
    );
  }

  Widget _buildBodyContent(Color textColor, Color secondaryTextColor) {
    if (_errorMessage != null && _telemetry == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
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
                    'Unable to Load Inspection Review',
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _errorMessage!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall(color: secondaryTextColor),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => _loadReviewData(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('RETRY'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_telemetry == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: PitCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.fact_check_outlined,
                    size: 48,
                    color: AppColors.textMutedDark,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No vehicle inspections recorded yet',
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Check in a vehicle on the Workshop Floor and complete a mechanic inspection to review diagnostic findings here.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium(color: secondaryTextColor),
                  ),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => _loadReviewData(),
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('REFRESH'),
                      ),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentRed,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () =>
                            context.go(RoutePaths.adminWorkshopFloor),
                        icon: const Icon(Icons.warehouse_outlined, size: 18),
                        label: const Text('OPEN WORKSHOP FLOOR'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final activeOrderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId;
    final hasEstimatePendingFindings = _additionalFindings.any((f) {
      final s = (f['status'] as String? ?? 'reported').toLowerCase().trim();
      return s == 'reported' || s == 'reviewed';
    });

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_errorMessage != null) ...[
                PitCard(
                  accentBorderLeft: AppColors.danger,
                  child: Text(
                    _errorMessage!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_availableInspections.isNotEmpty) ...[
                AdminInspectionSelectorCard(
                  availableInspections: _availableInspections,
                  selectedInspectionId: _selectedInspectionId,
                  onSelectInspection: (nextId, orderId) => _loadReviewData(
                    overrideOrderId: orderId,
                    overrideInspectionId: nextId,
                  ),
                ),
                const SizedBox(height: 16),
              ],
              AdminInspectionHeaderCard(
                telemetry: _telemetry!,
                inspection: _inspection,
                workflowBadgeLabel: _resolveWorkflowBadgeLabel(),
                inspectorName: _resolvedInspectionMechanicName,
                canEditChecklistScope: _canEditChecklistScope,
                canAssignInspectionMechanic: _canAssignInspectionMechanic,
                isAssigningMechanic: _isAssigningMechanic,
                onEditChecklistScope: _openEditChecklistScopeDialog,
                onAssignMechanic: _openAssignInspectionMechanicDialog,
              ),
              const SizedBox(height: 16),
              AdminInspectionSummaryCounters(
                totalCount: _findings.length,
                criticalCount: _criticalCount,
                fairCount: _fairCount,
                goodCount: _goodCount,
              ),
              const SizedBox(height: 16),
              if (_inspection?.summary != null &&
                  _inspection!.summary!.isNotEmpty) ...[
                PitCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.assignment_outlined,
                            size: 20,
                            color: AppColors.accentRed,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'TECHNICIAN MASTER SUMMARY',
                              style: AppTypography.labelLarge(
                                color: textColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _inspection!.summary!,
                        style: AppTypography.bodyMedium(
                          color: textColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              AdminAdditionalFindingsReviewSection(
                additionalFindings: _additionalFindings,
                updatingFindingIds: _updatingFindingIds,
                activeOrderId: activeOrderId,
                onAssignFollowUp: _openAssignAdditionalInspectionDialog,
                onMarkReviewed: (id) =>
                    _updateAdditionalFindingStatus(id, 'reviewed'),
                onCreateSupplementaryEstimate: (finding) =>
                    _openSupplementaryEstimateDialog(targetFindings: [finding]),
                onDismissFinding: (id) =>
                    _updateAdditionalFindingStatus(id, 'dismissed'),
              ),
              const SizedBox(height: 16),
              AdminInspectionFindingsList(
                allFindings: _findings,
                filteredFindings: _filteredFindings,
                activeFilter: _activeFilter,
                onSelectFilter: (filter) =>
                    setState(() => _activeFilter = filter),
              ),
              const SizedBox(height: 24),
              AdminInspectionActionBar(
                hasOrder: _telemetry != null ||
                    (_selectedOrderId != null && _selectedOrderId!.isNotEmpty),
                hasTelemetry: _telemetry != null,
                orderId: activeOrderId ?? '',
                isPrimaryEstimateLocked: _isPrimaryEstimateLocked,
                isPrimaryEstimatePendingApproval:
                    _isPrimaryEstimatePendingApproval,
                lockExplanation: _buildLockExplanation(),
                hasEstimatePendingFindings: hasEstimatePendingFindings,
                onCreateEstimate: _navigateToEstimate,
                onAssignAdditionalInspection:
                    _openAssignAdditionalInspectionDialog,
                onCreateSupplementaryEstimate: () =>
                    _openSupplementaryEstimateDialog(),
                onViewLockedEstimate: () {
                  GoRouter.maybeOf(context)?.go(
                    '${RoutePaths.adminEstimateBuilder}?orderId=$activeOrderId',
                  );
                },
                onApproveAtCounter: () {
                  final estId = _activePrimaryEstimate?['id'] as String?;
                  final query = (estId != null && estId.isNotEmpty)
                      ? 'orderId=$activeOrderId&estimateId=$estId'
                      : 'orderId=$activeOrderId';
                  GoRouter.maybeOf(context)?.go(
                    '${RoutePaths.adminEstimateBuilder}?$query',
                  );
                },
                onOpenWorkshopFloor: () {
                  GoRouter.maybeOf(context)?.go(RoutePaths.adminWorkshopFloor);
                },
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }
}
