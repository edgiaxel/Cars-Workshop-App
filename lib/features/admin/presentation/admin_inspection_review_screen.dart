import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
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
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Inspection & Diagnostic Review Screen (UI-A08).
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
    _templateRepository =
        widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);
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
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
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
      } catch (_) {
        // Preserve existing state or leave empty when additional findings table is inaccessible.
      }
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
    final rawName = (insp?.templateName ?? tel?.serviceTemplateName ?? '').trim();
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
      builder: (ctx) => _EditChecklistScopeDialog(
        inspection: inspection,
        orderNumber: _telemetry?.orderNumber ?? inspection.serviceOrderId,
        inspectionRepository: _repository,
        templateRepository: _templateRepository,
        initialScopeName: _telemetry?.serviceTemplateName ?? inspection.templateName,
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
      builder: (ctx) => _AssignInspectionMechanicDialog(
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
          setState(() {
            _mechanics = loadedMechanics;
          });
        }
      } catch (_) {}
    }

    if (!mounted) return;
    final assigned = await showDialog<bool>(
      context: context,
      builder: (ctx) => _AssignAdditionalInspectionDialog(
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

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _SupplementaryEstimateDialog(
        orderNumber: _telemetry?.orderNumber ?? orderId,
        additionalFindings: findingsForDialog,
        taxPercent: _taxPercent,
        onSubmit: ({
          required List<Map<String, dynamic>> items,
          required int subtotalCents,
          required int taxCents,
          required int totalCents,
          required String? notes,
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
          await supabase.from('estimate_items').insert(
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
          );

          await supabase.rpc(
            'publish_estimate_to_customer',
            params: {'p_estimate_id': estId},
          );
        },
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
        const SnackBar(
          content: Text('Supplementary estimate published to customer.'),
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
          : _buildBodyContent(isDark, textColor, secondaryTextColor),
    );
  }

  Widget _buildBodyContent(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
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
                _buildInspectionSelector(isDark, textColor, secondaryTextColor),
                const SizedBox(height: 16),
              ],
              _buildHeaderCard(isDark, textColor, secondaryTextColor),
              const SizedBox(height: 16),
              _buildSummaryCounters(isDark, textColor),
              const SizedBox(height: 16),
              if (_inspection?.summary != null &&
                  _inspection!.summary!.isNotEmpty) ...[
                _buildMasterSummaryCard(isDark, textColor, secondaryTextColor),
                const SizedBox(height: 16),
              ],
              _buildAdditionalFindingsSection(
                isDark,
                textColor,
                secondaryTextColor,
              ),
              const SizedBox(height: 16),
              _buildFilterRow(isDark),
              const SizedBox(height: 12),
              _buildFindingsList(isDark, textColor, secondaryTextColor),
              const SizedBox(height: 24),
              _buildActionBar(),
              const SizedBox(height: 32),
            ],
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
    final currentValue = _availableInspections.any(
            (row) => row['id'] == _selectedInspectionId)
        ? _selectedInspectionId
        : null;

    return PitCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.directions_car, size: 18, color: secondaryTextColor),
          const SizedBox(width: 10),
          Text(
            'INSPECTION RECORD',
            style: AppTypography.labelSmall(
              color: secondaryTextColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                key: const Key('dropdown_inspection_selector'),
                value: currentValue,
                isExpanded: true,
                items: _availableInspections.map((row) {
                  final id = row['id'] as String? ?? '';
                  final so = row['service_orders'] as Map<String, dynamic>?;
                  final veh = so?['vehicles'] as Map<String, dynamic>?;
                  final orderNum =
                      so?['order_number'] as String? ?? 'Service Order';
                  final plate = veh?['license_plate'] as String? ?? '';
                  final model = veh?['model'] as String? ?? '';
                  final tplMap = so?['service_templates'] as Map<String, dynamic>?;
                  final tplName = (row['template_name'] as String?) ??
                      (tplMap?['name'] as String?) ??
                      '';
                  final schemaRaw = row['checklist_schema'] as List?;
                  final schemaLabel = tplName.isNotEmpty
                      ? (schemaRaw != null && schemaRaw.isNotEmpty
                          ? '$tplName (${schemaRaw.length})'
                          : tplName)
                      : (schemaRaw != null && schemaRaw.isNotEmpty
                          ? '${schemaRaw.length} checks'
                          : '');
                  final status =
                      (row['status'] as String? ?? '').toUpperCase();
                  final label = [
                    orderNum,
                    if (plate.isNotEmpty) plate,
                    if (model.isNotEmpty) model,
                    if (schemaLabel.isNotEmpty) schemaLabel,
                    if (status.isNotEmpty) '[$status]',
                  ].join(' - ');

                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(
                      label,
                      style: AppTypography.bodyMedium(
                        color: textColor,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (nextId) {
                  if (nextId == null) return;
                  final row = _availableInspections.firstWhere(
                    (r) => r['id'] == nextId,
                    orElse: () => <String, dynamic>{},
                  );
                  final orderId = row['service_order_id'] as String?;
                  if (orderId != null) {
                    _loadReviewData(
                      overrideOrderId: orderId,
                      overrideInspectionId: nextId,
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

  Widget _buildHeaderCard(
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
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                label: telemetry.orderNumber,
                type: StatusBadgeType.neutral,
              ),
              KeyedSubtree(
                key: const Key('badge_inspection_template_scope'),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: StatusBadge.info(
                    _resolveWorkflowBadgeLabel(),
                    icon: Icons.layers_outlined,
                  ),
                ),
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
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.speed, size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Text(
                    telemetry.formattedOdometer,
                    style: AppTypography.telemetrySmall(
                      color: secondaryTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_outline,
                      size: 16, color: secondaryTextColor),
                  const SizedBox(width: 4),
                  Text(
                    telemetry.customerName,
                    style: AppTypography.bodySmall(
                      color: secondaryTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Divider(height: 20),
          Text(
            'INTAKE COMPLAINT: ${telemetry.customerComplaint}',
            style: AppTypography.bodySmall(
              color: secondaryTextColor,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (_inspection != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.engineering_outlined,
                      size: 16,
                      color: _resolvedInspectionMechanicName == null
                          ? AppColors.warning
                          : secondaryTextColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Inspector: ${_resolvedInspectionMechanicName ?? 'Unassigned'}',
                      key: const Key('text_inspection_mechanic'),
                      style: AppTypography.bodySmall(
                        color: _resolvedInspectionMechanicName == null
                            ? AppColors.warning
                            : textColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_canEditChecklistScope)
                      OutlinedButton.icon(
                        key: const Key('btn_edit_inspection_checklist_scope'),
                        onPressed: _openEditChecklistScopeDialog,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.info,
                          side: const BorderSide(color: AppColors.info),
                        ),
                        icon: const Icon(Icons.checklist_rtl, size: 16),
                        label: const Text('EDIT CHECKLIST SCOPE'),
                      ),
                    if (_canAssignInspectionMechanic)
                      OutlinedButton.icon(
                        key: const Key('btn_assign_inspection_mechanic'),
                        onPressed: _isAssigningMechanic
                            ? null
                            : _openAssignInspectionMechanicDialog,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                          foregroundColor: AppColors.accentRed,
                          side: const BorderSide(color: AppColors.accentRed),
                        ),
                        icon: _isAssigningMechanic
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.person_add_alt_1_outlined, size: 16),
                        label: const Text('ASSIGN MECHANIC'),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSummaryCounters(bool isDark, Color textColor) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 420) {
          return Column(
            children: [
              Row(
                children: [
                  _buildCounterCard(
                    label: 'TOTAL CHECKED',
                    count: _findings.length,
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildCounterCard(
                    label: 'CRITICAL ITEMS',
                    count: _criticalCount,
                    color: AppColors.danger,
                    isDark: isDark,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  _buildCounterCard(
                    label: 'FAIR ITEMS',
                    count: _fairCount,
                    color: AppColors.warning,
                    isDark: isDark,
                  ),
                  const SizedBox(width: 8),
                  _buildCounterCard(
                    label: 'GOOD ITEMS',
                    count: _goodCount,
                    color: AppColors.success,
                    isDark: isDark,
                  ),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            _buildCounterCard(
              label: 'TOTAL CHECKED',
              count: _findings.length,
              color:
                  isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
              isDark: isDark,
            ),
            const SizedBox(width: 8),
            _buildCounterCard(
              label: 'CRITICAL ITEMS',
              count: _criticalCount,
              color: AppColors.danger,
              isDark: isDark,
            ),
            const SizedBox(width: 8),
            _buildCounterCard(
              label: 'FAIR ITEMS',
              count: _fairCount,
              color: AppColors.warning,
              isDark: isDark,
            ),
            const SizedBox(width: 8),
            _buildCounterCard(
              label: 'GOOD ITEMS',
              count: _goodCount,
              color: AppColors.success,
              isDark: isDark,
            ),
          ],
        );
      },
    );
  }

  Widget _buildCounterCard({
    required String label,
    required int count,
    required Color color,
    required bool isDark,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 8.0),
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: AppSpacing.roundedSmall,
          border: Border.all(
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: AppTypography.telemetryLarge(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppTypography.labelSmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterSummaryCard(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    return PitCard(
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
    );
  }

  Widget _buildFilterRow(bool isDark) {
    const filters = ['ALL', 'CRITICAL', 'FAIR', 'GOOD'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: filters.map((filter) {
          final isSelected = _activeFilter == filter;
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: InkWell(
              key: Key('filter-tab-$filter'),
              onTap: () => setState(() => _activeFilter = filter),
              borderRadius: AppSpacing.roundedSmall,
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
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
                  ),
                ),
                child: Center(
                  child: Text(
                    filter,
                    style: AppTypography.labelSmall(
                      color: isSelected
                          ? Colors.white
                          : (isDark
                              ? AppColors.textPrimaryDark
                              : AppColors.graphitePrimary),
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildFindingsList(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    if (_findings.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24.0),
        alignment: Alignment.center,
        child: Text(
          'No diagnostic findings recorded for this inspection yet.',
          style: AppTypography.bodyMedium(color: secondaryTextColor),
        ),
      );
    }

    final findings = _filteredFindings;

    if (findings.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24.0),
        alignment: Alignment.center,
        child: Text(
          'No findings found matching filter "$_activeFilter".',
          style: AppTypography.bodyMedium(color: secondaryTextColor),
        ),
      );
    }

    return Column(
      children: findings.map((finding) {
        Color conditionColor;
        switch (finding.condition) {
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
            accentBorderLeft: conditionColor,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          finding.category.toUpperCase(),
                          style: AppTypography.labelSmall(
                            color: secondaryTextColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          finding.itemName,
                          style: AppTypography.bodyLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        StatusBadge(
                          label: finding.condition.displayName.toUpperCase(),
                          color: conditionColor,
                        ),
                        if (finding.condition != FindingCondition.good)
                          StatusBadge(
                            label:
                                '${finding.severity.displayName.toUpperCase()} PRIORITY',
                            type: finding.severity == SeverityLevel.urgent
                                ? StatusBadgeType.danger
                                : StatusBadgeType.warning,
                          ),
                      ],
                    ),
                  ],
                ),
                if (finding.notes != null && finding.notes!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Notes: ${finding.notes}',
                    style: AppTypography.bodySmall(color: textColor),
                  ),
                ],
                if (finding.recommendedAction != null &&
                    finding.recommendedAction!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppColors.surfaceContainerDark
                          : AppColors.surfaceContainerLight,
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color: finding.condition == FindingCondition.critical
                            ? AppColors.danger.withValues(alpha: 0.4)
                            : (isDark
                                ? AppColors.borderDark
                                : AppColors.borderLight),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.build_circle_outlined,
                          size: 16,
                          color: AppColors.accentRed,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Action: ${finding.recommendedAction}',
                            style: AppTypography.bodySmall(
                              color: textColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  StatusBadgeType _findingStatusBadgeType(String statusLower) {
    switch (statusLower) {
      case 'reported':
        return StatusBadgeType.warning;
      case 'reviewed':
        return StatusBadgeType.info;
      case 'estimated':
        return StatusBadgeType.inProgress;
      case 'resolved':
      case 'approved':
        return StatusBadgeType.success;
      case 'dismissed':
      default:
        return StatusBadgeType.neutral;
    }
  }

  Widget _buildAdditionalFindingsSection(
    bool isDark,
    Color textColor,
    Color secondaryTextColor,
  ) {
    final activeOrderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId;
    final openCount = _additionalFindings.where((f) {
      final s = (f['status'] as String? ?? 'reported').toLowerCase();
      return s == 'reported' || s == 'reviewed';
    }).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: AppColors.warning,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'ADDITIONAL MID-REPAIR FINDINGS',
                style: AppTypography.labelLarge(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (_additionalFindings.isNotEmpty) ...[
              const SizedBox(width: 8),
              StatusBadge(
                label: openCount > 0
                    ? '$openCount OPEN'
                    : '${_additionalFindings.length} PROCESSED',
                type: openCount > 0
                    ? StatusBadgeType.warning
                    : StatusBadgeType.success,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (_additionalFindings.isEmpty)
          PitCard(
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'No mid-repair additional findings reported for this service order.',
                  style: AppTypography.bodySmall(color: secondaryTextColor),
                ),
                if (activeOrderId != null && activeOrderId.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: _openAssignAdditionalInspectionDialog,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    icon: const Icon(Icons.assignment_ind_outlined, size: 16),
                    label: const Text('REQUEST FOLLOW-UP CHECK'),
                  ),
              ],
            ),
          )
        else
          ..._additionalFindings.map((finding) {
            final findingId = (finding['id'] as String?) ?? '';
            final severity =
                (finding['severity'] as String? ?? 'medium').toLowerCase();
            final statusLower =
                (finding['status'] as String? ?? 'reported').toLowerCase().trim();
            final status = statusLower.toUpperCase();
            final isResolved =
                statusLower == 'resolved' || statusLower == 'dismissed';
            final isUpdating = _updatingFindingIds.contains(findingId);
            final title = (finding['title'] as String?) ?? 'Additional Finding';
            final description = (finding['description'] as String?) ?? '';
            final profileMap = finding['profiles'] as Map<String, dynamic>?;
            final reporterMap = finding['reporter'] as Map<String, dynamic>?;
            final reporterName = (profileMap?['full_name'] as String?) ??
                (reporterMap?['full_name'] as String?) ??
                (finding['reporter_name'] as String?) ??
                'Technician';

            final Color severityColor;
            final StatusBadgeType severityBadge;
            if (severity == 'urgent' || severity == 'high') {
              severityColor = AppColors.danger;
              severityBadge = StatusBadgeType.danger;
            } else if (severity == 'medium') {
              severityColor = AppColors.warning;
              severityBadge = StatusBadgeType.warning;
            } else {
              severityColor = AppColors.info;
              severityBadge = StatusBadgeType.info;
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PitCard(
                accentBorderLeft: severityColor,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            title,
                            style: AppTypography.bodyLarge(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              StatusBadge(
                                label: severity.toUpperCase(),
                                type: severityBadge,
                              ),
                              StatusBadge(
                                key: Key('badge_finding_status_$findingId'),
                                label: status,
                                type: _findingStatusBadgeType(statusLower),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        description,
                        style: AppTypography.bodySmall(color: textColor),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      'Reported by: $reporterName',
                      style: AppTypography.labelSmall(
                        color: secondaryTextColor,
                      ),
                    ),
                    if (!isResolved && findingId.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (statusLower == 'reported')
                            OutlinedButton.icon(
                              key: Key('btn_mark_reviewed_finding_$findingId'),
                              onPressed: isUpdating
                                  ? null
                                  : () => _updateAdditionalFindingStatus(
                                        findingId,
                                        'reviewed',
                                      ),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(44, 44),
                              ),
                              icon: const Icon(
                                Icons.fact_check_outlined,
                                size: 16,
                              ),
                              label: const Text('MARK REVIEWED'),
                            ),
                          if (statusLower == 'reported' ||
                              statusLower == 'reviewed')
                            ElevatedButton.icon(
                              key: Key(
                                'btn_supplementary_estimate_finding_$findingId',
                              ),
                              onPressed: isUpdating
                                  ? null
                                  : () => _openSupplementaryEstimateDialog(
                                        targetFindings: [finding],
                                      ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.warning,
                                foregroundColor: Colors.black,
                                minimumSize: const Size(44, 44),
                                elevation: 0,
                              ),
                              icon: const Icon(Icons.post_add_outlined, size: 16),
                              label: const Text('SUPPLEMENTARY ESTIMATE'),
                            ),
                          TextButton.icon(
                            key: Key('btn_dismiss_finding_$findingId'),
                            onPressed: isUpdating
                                ? null
                                : () => _updateAdditionalFindingStatus(
                                      findingId,
                                      'dismissed',
                                    ),
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              minimumSize: const Size(44, 44),
                            ),
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('DISMISS'),
                          ),
                        ],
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

  Widget _buildActionBar() {
    final hasOrder = _telemetry != null ||
        (_selectedOrderId != null && _selectedOrderId!.isNotEmpty);
    final orderId =
        _telemetry?.orderId ?? _selectedOrderId ?? widget.serviceOrderId ?? '';
    final activeEst = _activePrimaryEstimate;
    final orderStatus = (_telemetry?.status ?? '').toLowerCase().trim();
    final hasEstimatePendingFindings = _additionalFindings.any((f) {
      final s = (f['status'] as String? ?? 'reported').toLowerCase().trim();
      return s == 'reported' || s == 'reviewed';
    });

    final String lockExplanation;
    if (activeEst != null) {
      final rev = activeEst['revision_number'] ?? 1;
      final estStatus =
          (activeEst['status'] as String? ?? 'sent').toUpperCase().replaceAll('_', ' ');
      lockExplanation =
          'A primary estimate (Revision #$rev, $estStatus) already exists for this service order. Creating a duplicate primary estimate is locked.';
    } else {
      final orderLabel = orderStatus.toUpperCase().replaceAll('_', ' ');
      lockExplanation =
          'Service order status is $orderLabel. Repair execution or authorization is already underway, so creating a new primary estimate is locked.';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isPrimaryEstimateLocked) ...[
          PitCard(
            key: const Key('banner_estimate_locked'),
            accentBorderLeft: AppColors.info,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.lock_outline,
                      size: 20,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'PRIMARY ESTIMATE LOCKED',
                        style: AppTypography.labelLarge(
                          color: AppColors.info,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  lockExplanation,
                  style: AppTypography.bodySmall(),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (orderId.isNotEmpty)
                      ElevatedButton.icon(
                        key: const Key('btn_view_locked_estimate'),
                        onPressed: () {
                          GoRouter.maybeOf(context)?.go(
                            '${RoutePaths.adminEstimateBuilder}?orderId=$orderId',
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.info,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(44, 44),
                          elevation: 0,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 18),
                        label: const Text('VIEW ESTIMATE'),
                      ),
                    OutlinedButton.icon(
                      key: const Key('btn_open_workshop_floor_from_review'),
                      onPressed: () {
                        GoRouter.maybeOf(context)
                            ?.go(RoutePaths.adminWorkshopFloor);
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      icon: const Icon(Icons.warehouse_outlined, size: 18),
                      label: const Text('OPEN WORKSHOP FLOOR'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            if (!_isPrimaryEstimateLocked)
              ElevatedButton.icon(
                key: const Key('create-estimate-button'),
                onPressed: _telemetry == null ? null : _navigateToEstimate,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.calculate_outlined, size: 20),
                label: Text(
                  'CREATE ESTIMATE FROM FINDINGS',
                  style: AppTypography.labelLarge(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            OutlinedButton.icon(
              key: const Key('btn_assign_additional_inspection'),
              onPressed:
                  hasOrder ? _openAssignAdditionalInspectionDialog : null,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: AppSpacing.roundedSmall,
                ),
              ),
              icon: const Icon(Icons.person_search_outlined, size: 20),
              label: Text(
                'ASSIGN ADDITIONAL INSPECTION',
                style: AppTypography.labelLarge(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (hasEstimatePendingFindings)
              ElevatedButton.icon(
                key: const Key('btn_create_supplementary_estimate'),
                onPressed:
                    hasOrder ? () => _openSupplementaryEstimateDialog() : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.black,
                  minimumSize: const Size(44, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: AppSpacing.roundedSmall,
                  ),
                  elevation: 0,
                ),
                icon: const Icon(Icons.post_add_outlined, size: 20),
                label: Text(
                  'CREATE SUPPLEMENTARY ESTIMATE',
                  style: AppTypography.labelLarge(
                    color: Colors.black,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _AssignInspectionMechanicDialog extends StatefulWidget {
  const _AssignInspectionMechanicDialog({
    required this.orderNumber,
    required this.currentMechanicId,
    required this.mechanics,
  });

  final String orderNumber;
  final String? currentMechanicId;
  final List<Map<String, dynamic>> mechanics;

  @override
  State<_AssignInspectionMechanicDialog> createState() =>
      _AssignInspectionMechanicDialogState();
}

class _AssignInspectionMechanicDialogState
    extends State<_AssignInspectionMechanicDialog> {
  String? _selectedMechanicId;

  @override
  void initState() {
    super.initState();
    final hasCurrent = widget.currentMechanicId != null &&
        widget.mechanics.any((m) => m['id'] == widget.currentMechanicId);
    if (hasCurrent) {
      _selectedMechanicId = widget.currentMechanicId;
    } else if (widget.mechanics.isNotEmpty) {
      _selectedMechanicId = widget.mechanics.first['id'] as String?;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        'ASSIGN INSPECTION MECHANIC',
        style: AppTypography.headlineSmall(),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Service Order: ${widget.orderNumber}',
              style: AppTypography.bodySmall(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (widget.mechanics.isEmpty)
              const Text(
                'No active mechanics found. Please add or configure a mechanic account first.',
              )
            else
              DropdownButtonFormField<String>(
                key: const Key('dropdown_inspection_mechanic'),
                initialValue: _selectedMechanicId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Technician *',
                  border: OutlineInputBorder(),
                ),
                items: widget.mechanics.map((m) {
                  final id = m['id'] as String? ?? '';
                  final name = (m['full_name'] as String?) ??
                      (m['phone_number'] as String?) ??
                      id;
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: (val) => setState(() => _selectedMechanicId = val),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_inspection_mechanic'),
          onPressed: widget.mechanics.isEmpty || _selectedMechanicId == null
              ? null
              : () => Navigator.of(context).pop(_selectedMechanicId),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          child: const Text('CONFIRM MECHANIC'),
        ),
      ],
    );
  }
}

class _AssignAdditionalInspectionDialog extends StatefulWidget {
  const _AssignAdditionalInspectionDialog({
    required this.orderNumber,
    required this.mechanics,
    required this.onAssign,
  });

  final String orderNumber;
  final List<Map<String, dynamic>> mechanics;
  final Future<void> Function(String mechanicId, String? notes) onAssign;

  @override
  State<_AssignAdditionalInspectionDialog> createState() =>
      _AssignAdditionalInspectionDialogState();
}

class _AssignAdditionalInspectionDialogState
    extends State<_AssignAdditionalInspectionDialog> {
  final TextEditingController _notesController = TextEditingController();
  String? _selectedMechanicId;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.mechanics.isNotEmpty) {
      _selectedMechanicId = widget.mechanics.first['id'] as String?;
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final mechanicId = _selectedMechanicId;
    if (mechanicId == null || mechanicId.isEmpty) {
      setState(() => _error = 'Please select a mechanic.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onAssign(mechanicId, _notesController.text.trim());
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to assign additional inspection: $e';
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        'ASSIGN ADDITIONAL INSPECTION',
        style: AppTypography.headlineSmall(),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Service Order: ${widget.orderNumber}',
              style: AppTypography.bodySmall(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (_error != null) ...[
              Text(
                _error!,
                style: AppTypography.bodySmall(color: AppColors.danger),
              ),
              const SizedBox(height: 8),
            ],
            if (widget.mechanics.isEmpty)
              const Text(
                'No active mechanics found. Please add or configure a mechanic account first.',
              )
            else
              DropdownButtonFormField<String>(
                key: const Key('dropdown_additional_inspection_mechanic'),
                initialValue: _selectedMechanicId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Technician *',
                  border: OutlineInputBorder(),
                ),
                items: widget.mechanics.map((m) {
                  final id = m['id'] as String? ?? '';
                  final name = (m['full_name'] as String?) ??
                      (m['phone_number'] as String?) ??
                      id;
                  return DropdownMenuItem<String>(
                    value: id,
                    child: Text(name, overflow: TextOverflow.ellipsis),
                  );
                }).toList(),
                onChanged: _isSaving
                    ? null
                    : (val) => setState(() => _selectedMechanicId = val),
              ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('input_additional_inspection_notes'),
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Inspection Instructions (Optional)',
                hintText:
                    'Specify components or mid-repair symptoms to verify...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_additional_inspection'),
          onPressed:
              (_isSaving || widget.mechanics.isEmpty) ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('ASSIGN INSPECTION'),
        ),
      ],
    );
  }
}

class _SupplementaryRowDraft {
  _SupplementaryRowDraft({
    required this.itemType,
    required String description,
    required int quantity,
    required int unitPriceIdr,
  })  : descCtrl = TextEditingController(text: description),
        qtyCtrl = TextEditingController(text: quantity.toString()),
        priceCtrl = TextEditingController(text: unitPriceIdr.toString());

  String itemType;
  final TextEditingController descCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;

  void dispose() {
    descCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }
}

class _SupplementaryEstimateDialog extends StatefulWidget {
  const _SupplementaryEstimateDialog({
    required this.orderNumber,
    required this.additionalFindings,
    required this.taxPercent,
    required this.onSubmit,
  });

  final String orderNumber;
  final List<Map<String, dynamic>> additionalFindings;
  final double taxPercent;
  final Future<void> Function({
    required List<Map<String, dynamic>> items,
    required int subtotalCents,
    required int taxCents,
    required int totalCents,
    required String? notes,
  }) onSubmit;

  @override
  State<_SupplementaryEstimateDialog> createState() =>
      _SupplementaryEstimateDialogState();
}

class _SupplementaryEstimateDialogState
    extends State<_SupplementaryEstimateDialog> {
  final TextEditingController _notesController = TextEditingController(
    text: 'Supplementary estimate for additional mid-repair findings',
  );
  final List<_SupplementaryRowDraft> _rows = [];
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final unreported = widget.additionalFindings.where((f) {
      final status = (f['status'] as String? ?? 'reported').toLowerCase();
      return status == 'reported' || status == 'reviewed';
    }).toList();
    final seed =
        unreported.isNotEmpty ? unreported : widget.additionalFindings;

    for (final f in seed) {
      final title = (f['title'] as String? ?? '').trim();
      final desc = (f['description'] as String? ?? '').trim();
      final combined = [
        if (title.isNotEmpty) title,
        if (desc.isNotEmpty && desc != title) desc,
      ].join(': ');
      _rows.add(
        _SupplementaryRowDraft(
          itemType: 'part',
          description: combined.isNotEmpty ? combined : 'Additional work',
          quantity: 1,
          unitPriceIdr: 0,
        ),
      );
    }
    if (_rows.isEmpty) {
      _rows.add(
        _SupplementaryRowDraft(
          itemType: 'part',
          description: '',
          quantity: 1,
          unitPriceIdr: 0,
        ),
      );
    }
  }

  @override
  void dispose() {
    _notesController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  int _computeSubtotalCents() {
    var sum = 0;
    for (final row in _rows) {
      final qty = int.tryParse(row.qtyCtrl.text.trim()) ?? 0;
      final unitIdr = int.tryParse(row.priceCtrl.text.trim()) ?? 0;
      if (qty > 0 && unitIdr >= 0) {
        sum += qty * unitIdr * 100;
      }
    }
    return sum;
  }

  String _formatTaxLabel(double taxPercent) => taxPercent % 1 == 0
      ? '${taxPercent.toInt()}%'
      : '${taxPercent.toStringAsFixed(1)}%';

  Future<void> _submit() async {
    if (_rows.isEmpty) {
      setState(() => _error = 'Add at least one line item.');
      return;
    }

    final parsedItems = <Map<String, dynamic>>[];
    var subtotalCents = 0;
    for (var i = 0; i < _rows.length; i++) {
      final row = _rows[i];
      final desc = row.descCtrl.text.trim();
      final qty = int.tryParse(row.qtyCtrl.text.trim()) ?? 0;
      final unitIdr = int.tryParse(row.priceCtrl.text.trim()) ?? -1;
      if (desc.isEmpty) {
        setState(() => _error = 'Item ${i + 1} description cannot be empty.');
        return;
      }
      if (qty < 1) {
        setState(() => _error = 'Item ${i + 1} quantity must be at least 1.');
        return;
      }
      if (unitIdr <= 0) {
        setState(
          () => _error = 'Item ${i + 1} unit price must be greater than Rp 0.',
        );
        return;
      }
      final unitPriceCents = unitIdr * 100;
      final lineTotalCents = unitPriceCents * qty;
      subtotalCents += lineTotalCents;
      parsedItems.add({
        'item_type': row.itemType,
        'description': desc,
        'quantity': qty,
        'unit_price_cents': unitPriceCents,
        'total_price_cents': lineTotalCents,
      });
    }

    final taxCents = (subtotalCents * widget.taxPercent / 100).round();
    final totalCents = subtotalCents + taxCents;

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      await widget.onSubmit(
        items: parsedItems,
        subtotalCents: subtotalCents,
        taxCents: taxCents,
        totalCents: totalCents,
        notes: _notesController.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Failed to create supplementary estimate: $e';
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotalCents = _computeSubtotalCents();
    final taxCents = (subtotalCents * widget.taxPercent / 100).round();
    final totalCents = subtotalCents + taxCents;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        'SUPPLEMENTARY ESTIMATE',
        style: AppTypography.headlineSmall(),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Order ${widget.orderNumber}: Price additional findings for customer authorization.',
                style: AppTypography.bodySmall(),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: AppTypography.bodySmall(color: AppColors.danger),
                ),
                const SizedBox(height: 8),
              ],
              ...List.generate(_rows.length, (i) {
                final row = _rows[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.borderLight),
                      borderRadius: AppSpacing.roundedSmall,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            DropdownButton<String>(
                              value: row.itemType,
                              items: const [
                                DropdownMenuItem(
                                  value: 'part',
                                  child: Text('PART'),
                                ),
                                DropdownMenuItem(
                                  value: 'labor',
                                  child: Text('LABOR'),
                                ),
                                DropdownMenuItem(
                                  value: 'package',
                                  child: Text('PACKAGE'),
                                ),
                              ],
                              onChanged: _isSaving
                                  ? null
                                  : (val) {
                                      if (val != null) {
                                        setState(() => row.itemType = val);
                                      }
                                    },
                            ),
                            if (_rows.length > 1)
                              IconButton(
                                onPressed: _isSaving
                                    ? null
                                    : () {
                                        setState(() {
                                          final removed = _rows.removeAt(i);
                                          removed.dispose();
                                        });
                                      },
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: AppColors.danger,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          key: Key('supplementary_item_desc_$i'),
                          controller: row.descCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Description *',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              flex: 2,
                              child: TextField(
                                key: Key('supplementary_item_qty_$i'),
                                controller: row.qtyCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Qty *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 4,
                              child: TextField(
                                key: Key('supplementary_item_price_$i'),
                                controller: row.priceCtrl,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                onChanged: (_) => setState(() {}),
                                decoration: const InputDecoration(
                                  labelText: 'Unit Price (Rp) *',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              }),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('btn_add_supplementary_row'),
                  onPressed: _isSaving
                      ? null
                      : () {
                          setState(() {
                            _rows.add(
                              _SupplementaryRowDraft(
                                itemType: 'part',
                                description: '',
                                quantity: 1,
                                unitPriceIdr: 0,
                              ),
                            );
                          });
                        },
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('ADD LINE ITEM'),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('input_supplementary_notes'),
                controller: _notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Customer Notes (Optional)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLight.withValues(alpha: 0.4),
                  borderRadius: AppSpacing.roundedSmall,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text('Subtotal', style: AppTypography.bodySmall()),
                        Text(
                          CurrencyFormatter.formatIdr(subtotalCents),
                          style: AppTypography.bodySmall(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_formatTaxLabel(widget.taxPercent)} PPN',
                          style: AppTypography.bodySmall(),
                        ),
                        Text(
                          CurrencyFormatter.formatIdr(taxCents),
                          style: AppTypography.bodySmall(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Supplementary',
                          style: AppTypography.labelLarge(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          CurrencyFormatter.formatIdr(totalCents),
                          style: AppTypography.labelLarge(
                            color: AppColors.accentRed,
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
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_publish_supplementary_estimate'),
          onPressed: _isSaving ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('PUBLISH TO CUSTOMER'),
        ),
      ],
    );
  }
}

class _ScopeCheckDraft {
  _ScopeCheckDraft({
    required String category,
    required String itemName,
    this.required = true,
  })  : categoryController = TextEditingController(text: category),
        itemNameController = TextEditingController(text: itemName);

  final TextEditingController categoryController;
  final TextEditingController itemNameController;
  bool required;

  void dispose() {
    categoryController.dispose();
    itemNameController.dispose();
  }
}

class _EditChecklistScopeDialog extends StatefulWidget {
  const _EditChecklistScopeDialog({
    required this.inspection,
    required this.orderNumber,
    required this.inspectionRepository,
    required this.templateRepository,
    this.initialScopeName,
  });

  final InspectionModel inspection;
  final String orderNumber;
  final IInspectionRepository inspectionRepository;
  final IServiceTemplateRepository templateRepository;
  final String? initialScopeName;

  @override
  State<_EditChecklistScopeDialog> createState() =>
      _EditChecklistScopeDialogState();
}

class _EditChecklistScopeDialogState extends State<_EditChecklistScopeDialog> {
  final TextEditingController _scopeNameController = TextEditingController();
  final List<_ScopeCheckDraft> _rows = [];

  List<ServiceTemplateModel> _templates = [];
  String? _selectedTemplateId;
  bool _isLoadingTemplates = false;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedTemplateId = widget.inspection.templateId;
    _scopeNameController.text =
        widget.inspection.templateName ?? widget.initialScopeName ?? 'Custom Checklist';

    final existing = widget.inspection.checklistSchema ?? const [];
    if (existing.isNotEmpty) {
      for (final item in existing) {
        _rows.add(
          _ScopeCheckDraft(
            category: item.category,
            itemName: item.itemName,
            required: item.required,
          ),
        );
      }
    } else {
      _rows.add(_ScopeCheckDraft(category: 'General', itemName: ''));
    }

    _loadTemplates();
  }

  @override
  void dispose() {
    _scopeNameController.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    setState(() => _isLoadingTemplates = true);
    final res = await widget.templateRepository.fetchTemplates(activeOnly: true);
    if (!mounted) return;
    res.when(
      success: (list) {
        setState(() {
          _templates = list;
          _isLoadingTemplates = false;
        });
      },
      failure: (_) {
        setState(() => _isLoadingTemplates = false);
      },
    );
  }

  void _applyTemplatePreset(ServiceTemplateModel tpl) {
    setState(() {
      _selectedTemplateId = tpl.id;
      _scopeNameController.text = tpl.name;
      for (final row in _rows) {
        row.dispose();
      }
      _rows.clear();
      for (final item in tpl.inspectionItems) {
        _rows.add(
          _ScopeCheckDraft(
            category: item.category,
            itemName: item.itemName,
            required: item.required,
          ),
        );
      }
      if (_rows.isEmpty) {
        _rows.add(_ScopeCheckDraft(category: 'General', itemName: ''));
      }
      _error = null;
    });
  }

  Future<void> _save() async {
    final checks = _rows
        .map(
          (r) => InspectionCheckItem(
            category: r.categoryController.text.trim().isEmpty
                ? 'General'
                : r.categoryController.text.trim(),
            itemName: r.itemNameController.text.trim(),
            required: r.required,
          ),
        )
        .where((item) => item.itemName.isNotEmpty)
        .toList();

    if (checks.isEmpty) {
      setState(() {
        _error = 'Add at least one non-empty check item.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    final scopeName = _scopeNameController.text.trim().isEmpty
        ? 'Custom Checklist'
        : _scopeNameController.text.trim();

    final res = await widget.inspectionRepository.updateChecklistSchema(
      inspectionId: widget.inspection.id,
      checklistSchema: checks,
      templateId: _selectedTemplateId,
      templateName: scopeName,
    );

    if (!mounted) return;

    res.when(
      success: (updated) {
        Navigator.of(context).pop(updated);
      },
      failure: (err) {
        setState(() {
          _error = err.message;
          _isSaving = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        'EDIT CHECKLIST SCOPE',
        style: AppTypography.headlineSmall(),
      ),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Order ${widget.orderNumber}: Adjust template scope or inline check items before mechanic submission.',
                style: AppTypography.bodySmall(),
              ),
              const SizedBox(height: 12),
              if (_error != null) ...[
                Text(
                  _error!,
                  style: AppTypography.bodySmall(color: AppColors.danger),
                ),
                const SizedBox(height: 8),
              ],
              if (_isLoadingTemplates)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: LinearProgressIndicator(color: AppColors.racingRed),
                )
              else if (_templates.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  key: const Key('dropdown_scope_template_preset'),
                  isExpanded: true,
                  initialValue: _templates.any((t) => t.id == _selectedTemplateId)
                      ? _selectedTemplateId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Load Preset from Service Catalog (Optional)',
                    border: OutlineInputBorder(),
                  ),
                  items: _templates.map((tpl) {
                    return DropdownMenuItem<String>(
                      value: tpl.id,
                      child: Text(
                        '${tpl.name} (${tpl.checkCount} checks)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: _isSaving
                      ? null
                      : (id) {
                          if (id == null) return;
                          final tpl = _templates
                              .where((t) => t.id == id)
                              .firstOrNull;
                          if (tpl != null) _applyTemplatePreset(tpl);
                        },
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('input_scope_template_name'),
                controller: _scopeNameController,
                decoration: const InputDecoration(
                  labelText: 'Checklist Scope Label',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ..._rows.asMap().entries.map((entry) {
                final idx = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('scope_check_category_$idx'),
                          controller: row.categoryController,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: Key('scope_check_name_$idx'),
                          controller: row.itemNameController,
                          decoration: const InputDecoration(
                            labelText: 'Item Name *',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('btn_remove_scope_check_$idx'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove Check',
                        onPressed: _isSaving || _rows.length <= 1
                            ? null
                            : () {
                                setState(() {
                                  final removed = _rows.removeAt(idx);
                                  removed.dispose();
                                });
                              },
                      ),
                    ],
                  ),
                );
              }),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('btn_add_scope_check'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: _isSaving
                      ? null
                      : () {
                          setState(() {
                            _rows.add(
                              _ScopeCheckDraft(
                                category: _rows.isNotEmpty
                                    ? _rows.last.categoryController.text
                                    : 'General',
                                itemName: '',
                              ),
                            );
                          });
                        },
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('ADD CHECK ITEM'),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(null),
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_save_checklist_scope'),
          onPressed: _isSaving ? null : _save,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.racingRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 48),
          ),
          child: _isSaving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('SAVE CHECKLIST SCOPE'),
        ),
      ],
    );
  }
}
