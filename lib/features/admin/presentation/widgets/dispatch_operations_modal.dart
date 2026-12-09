import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/service_operations/data/repositories/service_operations_repository.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/features/workshop/data/models/workshop_bay_model.dart';
import 'package:pitmate/features/workshop/data/repositories/workshop_bay_repository.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DispatchOperationsModal extends StatefulWidget {
  const DispatchOperationsModal({
    super.key,
    required this.serviceOrder,
    required this.onDispatched,
    this.operationsRepository,
    this.bayRepository,
    this.templateRepository,
    this.initialMechanics,
    this.initialBays,
    this.initialApprovedItems,
    this.initialDispatchedItemIds,
  });

  final ServiceOrderModel serviceOrder;
  final VoidCallback onDispatched;
  final ServiceOperationsRepository? operationsRepository;
  final WorkshopBayRepository? bayRepository;
  final IServiceTemplateRepository? templateRepository;
  final List<Map<String, dynamic>>? initialMechanics;
  final List<WorkshopBayModel>? initialBays;
  final List<Map<String, dynamic>>? initialApprovedItems;
  final Set<String>? initialDispatchedItemIds;

  @override
  State<DispatchOperationsModal> createState() =>
      _DispatchOperationsModalState();
}

class _DraftOperation {
  _DraftOperation({
    this.estimateItemId,
    this.isSupplementary = false,
    this.isSelected = true,
    String title = '',
    String description = '',
    this.estimatedDurationMinutes = 45,
    this.priority = 'medium',
    List<String>? checklists,
  })  : titleController = TextEditingController(text: title),
        descriptionController = TextEditingController(text: description),
        durationController =
            TextEditingController(text: estimatedDurationMinutes.toString()),
        checklists = checklists ??
            [
              'Verify component tolerances & safety',
              'Complete operation & torque verification',
            ];

  final String? estimateItemId;
  final bool isSupplementary;
  bool isSelected;
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController durationController;
  int estimatedDurationMinutes;
  String priority;
  String? assignedMechanicId;
  final List<String> checklists;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    durationController.dispose();
  }
}

class _DispatchOperationsModalState extends State<DispatchOperationsModal> {
  late final ServiceOperationsRepository _operationsRepo;
  late final WorkshopBayRepository _bayRepo;
  IServiceTemplateRepository? _templateRepo;
  bool _didInitTemplate = false;

  bool _isLoadingData = true;
  bool _isSubmitting = false;
  bool _isAlreadyFullyDispatched = false;
  String? _loadError;

  ServiceTemplateModel? _linkedTemplate;
  List<Map<String, dynamic>> _mechanics = [];
  List<WorkshopBayModel> _bays = [];
  int? _selectedBayNumber;
  String? _selectedLeadMechanicId;
  final Set<String> _selectedHelperMechanicIds = {};
  final List<_DraftOperation> _operations = [];

  @override
  void initState() {
    super.initState();
    _operationsRepo = widget.operationsRepository ?? ServiceOperationsRepository();
    _bayRepo = widget.bayRepository ?? WorkshopBayRepository();
    if (widget.initialMechanics != null && widget.initialBays != null) {
      _initFromInjectedData();
    } else {
      _loadDispatchContext();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitTemplate) {
      _didInitTemplate = true;
      _templateRepo = widget.templateRepository ?? _resolveTemplateRepository();
      _loadLinkedTemplate();
    }
  }

  IServiceTemplateRepository _resolveTemplateRepository() {
    try {
      return ProviderScope.containerOf(context, listen: false)
          .read(serviceTemplateRepositoryProvider);
    } catch (_) {
      return ServiceTemplateRepository();
    }
  }

  Future<void> _loadLinkedTemplate() async {
    final tplId = widget.serviceOrder.serviceTemplateId;
    if (tplId == null || tplId.isEmpty) return;
    if (widget.templateRepository == null && _tryGetClient() == null) return;

    final res = await _templateRepo?.fetchTemplateById(tplId);
    if (!mounted || res == null) return;
    res.when(
      success: (tpl) {
        if (tpl != null) {
          setState(() => _linkedTemplate = tpl);
        }
      },
      failure: (_) {},
    );
  }

  void _applyTemplateOperations() {
    final tpl = _linkedTemplate;
    if (_isAlreadyFullyDispatched ||
        tpl == null ||
        tpl.defaultOperations.isEmpty) {
      return;
    }

    final existingTitles = _operations
        .map((op) => op.titleController.text.trim().toLowerCase())
        .where((t) => t.isNotEmpty)
        .toSet();

    var addedCount = 0;
    final appended = <_DraftOperation>[];
    for (final bp in tpl.defaultOperations) {
      final normalized = bp.title.trim().toLowerCase();
      if (normalized.isEmpty) continue;
      if (existingTitles.add(normalized)) {
        appended.add(
          _DraftOperation(
            title: bp.title,
            description: bp.description,
            estimatedDurationMinutes: bp.estimatedDurationMinutes,
            priority: 'medium',
            checklists: bp.checklists.isNotEmpty
                ? List<String>.from(bp.checklists)
                : [
                    'Verify component tolerances & safety',
                    'Complete operation & torque verification',
                  ],
          ),
        );
        addedCount++;
      }
    }

    if (appended.isNotEmpty) {
      setState(() {
        _operations.addAll(appended);
      });
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            addedCount > 0
                ? 'Added $addedCount operation(s) from ${tpl.name}.'
                : 'All template operations from ${tpl.name} are already listed.',
          ),
          backgroundColor: addedCount > 0 ? AppColors.success : AppColors.info,
        ),
      );
    }
  }

  void _initFromInjectedData() {
    final mechList = List<Map<String, dynamic>>.from(widget.initialMechanics!);
    final baysList = List<WorkshopBayModel>.from(widget.initialBays!);
    final dispatchedIds = widget.initialDispatchedItemIds ?? const <String>{};
    final rawApproved = List<Map<String, dynamic>>.from(
      widget.initialApprovedItems ?? const [],
    );
    final pendingToDispatch = rawApproved
        .where((item) => !dispatchedIds.contains(item['id']))
        .toList();
    final isInProgress =
        widget.serviceOrder.status.toLowerCase() == 'in_progress';

    if (isInProgress && pendingToDispatch.isEmpty) {
      _isAlreadyFullyDispatched = true;
      for (final op in _operations) {
        op.dispose();
      }
      _operations.clear();
    } else if (isInProgress) {
      _isAlreadyFullyDispatched = false;
      _populateDraftOperations(pendingToDispatch, isSupplementary: true);
    } else {
      _isAlreadyFullyDispatched = false;
      _populateDraftOperations(
        pendingToDispatch.isNotEmpty ? pendingToDispatch : rawApproved,
      );
    }
    _mechanics = mechList;
    _bays = baysList;
    _selectedBayNumber = _resolveInitialBayNumber(baysList);
    _selectedLeadMechanicId =
        mechList.isNotEmpty ? mechList.first['id'] as String? : null;
    _isLoadingData = false;
  }

  int? _resolveInitialBayNumber(List<WorkshopBayModel> baysList) {
    for (final bay in baysList) {
      if (bay.currentServiceOrderId == widget.serviceOrder.id) {
        return bay.bayNumber;
      }
    }
    if (widget.serviceOrder.assignedBay != null) {
      final match = RegExp(r'(\d+)').firstMatch(
        widget.serviceOrder.assignedBay!,
      );
      if (match != null) {
        final parsed = int.tryParse(match.group(1) ?? '');
        if (parsed != null && baysList.any((b) => b.bayNumber == parsed)) {
          return parsed;
        }
      }
    }
    if (baysList.isNotEmpty) {
      final availableBay = baysList.cast<WorkshopBayModel?>().firstWhere(
            (b) => b != null && b.isAvailable,
            orElse: () => baysList.first,
          );
      return availableBay?.bayNumber;
    }
    return null;
  }

  void _populateDraftOperations(
    List<Map<String, dynamic>> approvedItems, {
    bool isSupplementary = false,
    Set<String> supplementaryEstimateIds = const <String>{},
  }) {
    for (final op in _operations) {
      op.dispose();
    }
    _operations.clear();

    if (approvedItems.isNotEmpty) {
      for (final item in approvedItems) {
        final desc = (item['description'] as String? ?? '').trim();
        final type = (item['item_type'] as String? ?? 'service').trim();
        final estId = item['estimate_id'] as String?;
        final isSup = isSupplementary ||
            (estId != null && supplementaryEstimateIds.contains(estId));
        _operations.add(
          _DraftOperation(
            estimateItemId: item['id'] as String?,
            isSupplementary: isSup,
            isSelected: true,
            title: desc.isNotEmpty ? desc : 'Approved $type Operation',
            description: 'Execute approved ${type.toUpperCase()} work: $desc',
            estimatedDurationMinutes: type == 'labor' ? 60 : 45,
            priority: 'medium',
            checklists: [
              'Verify specs & prepare components for $desc',
              'Complete work and confirm safety check',
            ],
          ),
        );
      }
    } else {
      _operations.add(
        _DraftOperation(
          title: widget.serviceOrder.customerComplaint.isNotEmpty
              ? 'Service: ${widget.serviceOrder.customerComplaint}'
              : '',
          description: '',
          estimatedDurationMinutes: 60,
          priority: 'medium',
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final op in _operations) {
      op.dispose();
    }
    super.dispose();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadDispatchContext() async {
    setState(() {
      _isLoadingData = true;
      _loadError = null;
    });

    final client = _tryGetClient();
    if (client == null) {
      setState(() {
        _isLoadingData = false;
        _loadError = 'Supabase is not initialized.';
      });
      return;
    }

    try {
      // Load real mechanic profiles and physical bays in parallel
      final mechanicsFuture = client
          .from('profiles')
          .select('id, full_name, phone_number')
          .eq('role', 'mechanic')
          .order('full_name', ascending: true);

      final baysFuture = _bayRepo.fetchBays();

      final approvedEstimatesFuture = client
          .from('estimates')
          .select('id, status, revision_number, is_supplementary')
          .eq('service_order_id', widget.serviceOrder.id)
          .inFilter('status', ['approved', 'partially_approved'])
          .order('revision_number', ascending: true);

      final existingTasksFuture = client
          .from('service_order_tasks')
          .select('estimate_item_id')
          .eq('service_order_id', widget.serviceOrder.id);

      final results = await Future.wait<dynamic>([
        mechanicsFuture.then((r) => r),
        baysFuture,
        approvedEstimatesFuture.then((r) => r),
        existingTasksFuture.then((r) => r),
      ]);

      final mechList = List<Map<String, dynamic>>.from(results[0] as List);
      final baysList = results[1] as List<WorkshopBayModel>;
      final isInProgress =
          widget.serviceOrder.status.toLowerCase() == 'in_progress';
      var estimateRows = List<Map<String, dynamic>>.from(results[2] as List);
      final existingDispatchedItemIds = (results[3] as List)
          .map((r) => (r as Map<String, dynamic>)['estimate_item_id'] as String?)
          .whereType<String>()
          .toSet();

      if (!isInProgress && estimateRows.isEmpty) {
        final fallbackEst = await client
            .from('estimates')
            .select('id, status')
            .eq('service_order_id', widget.serviceOrder.id)
            .neq('status', 'superseded')
            .order('revision_number', ascending: false)
            .limit(1)
            .maybeSingle();
        if (fallbackEst != null) {
          estimateRows = [fallbackEst];
        }
      }

      List<Map<String, dynamic>> approvedItems = [];
      final supplementaryEstimateIds = <String>{
        for (final e in estimateRows)
          if (e['is_supplementary'] == true && e['id'] != null)
            e['id'] as String,
      };
      final estimateIds = estimateRows
          .map((e) => e['id'] as String?)
          .whereType<String>()
          .toList();
      if (estimateIds.isNotEmpty) {
        final itemsRaw = await client
            .from('estimate_items')
            .select()
            .inFilter('estimate_id', estimateIds)
            .eq('authorization_status', 'approved')
            .order('created_at', ascending: true);
        final allApproved = List<Map<String, dynamic>>.from(itemsRaw as List);
        final pendingToDispatch = allApproved
            .where((item) => !existingDispatchedItemIds.contains(item['id']))
            .toList();
        if (isInProgress) {
          approvedItems = pendingToDispatch;
        } else {
          approvedItems = pendingToDispatch.isNotEmpty
              ? pendingToDispatch
              : (existingDispatchedItemIds.isEmpty ? allApproved : []);
        }
      }

      final alreadyDispatched = isInProgress && approvedItems.isEmpty;
      final initialBayNum = _resolveInitialBayNumber(baysList);
      if (alreadyDispatched) {
        for (final op in _operations) {
          op.dispose();
        }
        _operations.clear();
      } else {
        _populateDraftOperations(
          approvedItems,
          isSupplementary: isInProgress,
          supplementaryEstimateIds: supplementaryEstimateIds,
        );
      }

      if (!mounted) return;
      setState(() {
        _isAlreadyFullyDispatched = alreadyDispatched;
        _mechanics = mechList;
        _bays = baysList;
        _selectedBayNumber = initialBayNum;
        _selectedLeadMechanicId =
            mechList.isNotEmpty ? mechList.first['id'] as String? : null;
        _selectedHelperMechanicIds.remove(_selectedLeadMechanicId);
        _isLoadingData = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString();
        _isLoadingData = false;
      });
    }
  }

  void _addOperation() {
    setState(() {
      _operations.add(_DraftOperation());
    });
  }

  void _removeOperation(int index) {
    if (_operations.length <= 1) return;
    setState(() {
      final removed = _operations.removeAt(index);
      removed.dispose();
    });
  }

  Future<void> _addChecklistPrompt(int opIndex) async {
    final controller = TextEditingController();
    final step = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Checklist Step'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. Torque caliper bolts to spec',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('CANCEL'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('ADD'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (step != null && step.isNotEmpty && mounted) {
      setState(() {
        _operations[opIndex].checklists.add(step);
      });
    }
  }

  Future<void> _submitDispatch() async {
    if (_isAlreadyFullyDispatched) {
      return;
    }
    if (_selectedLeadMechanicId == null || _selectedLeadMechanicId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a lead mechanic before dispatching.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    if (_selectedBayNumber == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select a workshop bay before dispatching.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final selectedBay =
        _bays.where((b) => b.bayNumber == _selectedBayNumber).firstOrNull;
    if (selectedBay != null &&
        selectedBay.isMaintenance &&
        selectedBay.currentServiceOrderId != widget.serviceOrder.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selected bay is under maintenance. Choose an available bay.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final selectedOps = _operations.where((op) => op.isSelected).toList();
    if (selectedOps.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select at least one operation to dispatch.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    final payloadTasks = <Map<String, dynamic>>[];
    for (final op in selectedOps) {
      final title = op.titleController.text.trim();
      if (title.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Every operation must have a non-empty title.'),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }
      final mins =
          int.tryParse(op.durationController.text.trim()) ??
          op.estimatedDurationMinutes;
      final cleanChecklists =
          op.checklists.map((c) => c.trim()).where((c) => c.isNotEmpty).toList();
      if (cleanChecklists.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Add at least one checklist step for "$title".'),
            backgroundColor: AppColors.danger,
          ),
        );
        return;
      }

      payloadTasks.add({
        if (op.estimateItemId != null && op.estimateItemId!.isNotEmpty)
          'estimate_item_id': op.estimateItemId,
        'title': title,
        'description': op.descriptionController.text.trim(),
        'assigned_mechanic_id': op.assignedMechanicId ?? _selectedLeadMechanicId,
        'estimated_duration_minutes': mins > 0 ? mins : 30,
        'priority': op.priority,
        'checklists': cleanChecklists,
      });
    }

    setState(() => _isSubmitting = true);
    try {
      await _operationsRepo.dispatchOperations(
        serviceOrderId: widget.serviceOrder.id,
        leadMechanicId: _selectedLeadMechanicId,
        bayNumber: _selectedBayNumber,
        helperMechanicIds: _selectedHelperMechanicIds.toList(),
        tasks: payloadTasks,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Successfully dispatched ${payloadTasks.length} operation(s) to Bay 0$_selectedBayNumber!',
            ),
            backgroundColor: AppColors.success,
          ),
        );
        widget.onDispatched();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Dispatch error: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final surfaceColor =
        isDark ? AppColors.surfaceDark : AppColors.surfaceLight;

    return Dialog(
      backgroundColor: surfaceColor,
      shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedLarge),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 740),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DISPATCH REPAIR OPERATIONS',
                          style: AppTypography.headlineMedium(color: textColor),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.serviceOrder.orderNumber} - ${widget.serviceOrder.vehicleDescription}',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.accentRed,
                          ),
                        ),
                        if (_linkedTemplate != null ||
                            (widget.serviceOrder.serviceTemplateName ?? '')
                                .trim()
                                .isNotEmpty) ...[
                          const SizedBox(height: 4),
                          StatusBadge.info(
                            _linkedTemplate?.name ??
                                widget.serviceOrder.serviceTemplateName!,
                            icon: Icons.layers_outlined,
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed:
                        _isSubmitting ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(height: 24),
              Expanded(
                child: _isLoadingData
                    ? const Center(child: CircularProgressIndicator())
                    : _loadError != null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: AppColors.danger,
                                  size: 36,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _loadError!,
                                  textAlign: TextAlign.center,
                                  style: AppTypography.bodySmall(
                                    color: AppColors.danger,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton(
                                  onPressed: _loadDispatchContext,
                                  child: const Text('RETRY'),
                                ),
                              ],
                            ),
                          )
                        : SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (_isAlreadyFullyDispatched) ...[
                                  Container(
                                    key: const Key('banner_dispatch_already_completed'),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: AppColors.warning.withValues(alpha: 0.14),
                                      borderRadius: AppSpacing.roundedSmall,
                                      border: Border.all(
                                        color: AppColors.warning.withValues(alpha: 0.45),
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
                                            'All approved estimate items for this service order have already been dispatched.',
                                            style: AppTypography.bodyMedium(
                                              color: isDark
                                                  ? AppColors.warningDark
                                                  : AppColors.warning,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                ],
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final isNarrow = constraints.maxWidth < 520;
                                    final bayField = _buildBayDropdown(
                                      isDark,
                                      textColor,
                                    );
                                    final mechField = _buildMechanicDropdown(
                                      isDark,
                                      textColor,
                                    );
                                    if (isNarrow) {
                                      return Column(
                                        children: [
                                          bayField,
                                          const SizedBox(height: 12),
                                          mechField,
                                        ],
                                      );
                                    }
                                    return Row(
                                      children: [
                                        Expanded(child: bayField),
                                        const SizedBox(width: 16),
                                        Expanded(child: mechField),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                                _buildHelperMechanicsSelector(isDark, textColor),
                                const SizedBox(height: 20),
                                if (!_isAlreadyFullyDispatched &&
                                    _linkedTemplate != null &&
                                    _linkedTemplate!
                                        .defaultOperations.isNotEmpty) ...[
                                  Container(
                                    key: const Key(
                                      'banner_apply_template_operations',
                                    ),
                                    padding: const EdgeInsets.all(12),
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color:
                                          AppColors.info.withValues(alpha: 0.1),
                                      borderRadius: AppSpacing.roundedSmall,
                                      border: Border.all(
                                        color: AppColors.info
                                            .withValues(alpha: 0.35),
                                      ),
                                    ),
                                    child: Wrap(
                                      spacing: 12,
                                      runSpacing: 8,
                                      alignment: WrapAlignment.spaceBetween,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.layers_outlined,
                                              size: 18,
                                              color: AppColors.info,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                '${_linkedTemplate!.name}: ${_linkedTemplate!.defaultOperations.length} blueprint operation(s)',
                                                style: AppTypography.bodySmall(
                                                  color: textColor,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        OutlinedButton.icon(
                                          key: const Key(
                                            'btn_apply_template_operations',
                                          ),
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(44, 44),
                                            foregroundColor: AppColors.info,
                                            side: const BorderSide(
                                              color: AppColors.info,
                                            ),
                                          ),
                                          onPressed: _applyTemplateOperations,
                                          icon: const Icon(
                                            Icons.playlist_add,
                                            size: 18,
                                          ),
                                          label: const Text(
                                            'Apply Template Operations',
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      'OPERATIONS & CHECKLISTS (${_operations.length})',
                                      style: AppTypography.labelSmall(
                                        color: textColor,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (!_isAlreadyFullyDispatched)
                                      TextButton.icon(
                                        key: const Key('btn_add_dispatch_op'),
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(44, 44),
                                        ),
                                        onPressed: _addOperation,
                                        icon: const Icon(Icons.add, size: 16),
                                        label: const Text('ADD OPERATION'),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                ...List.generate(_operations.length, (idx) {
                                  return _buildOperationEditor(
                                    idx,
                                    isDark,
                                    textColor,
                                  );
                                }),
                              ],
                            ),
                          ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed:
                        _isSubmitting ? null : () => Navigator.pop(context),
                    child: const Text('CANCEL'),
                  ),
                  ElevatedButton.icon(
                    key: const Key('btn_confirm_dispatch'),
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      backgroundColor: AppColors.accentRed,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSpacing.roundedSmall,
                      ),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded, size: 18),
                    label: Text(
                      _isSubmitting
                          ? 'DISPATCHING...'
                          : 'CONFIRM & DISPATCH WORK',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    onPressed:
                        (_isLoadingData ||
                                _isSubmitting ||
                                _isAlreadyFullyDispatched ||
                                _operations.every((op) => !op.isSelected) ||
                                _bays.isEmpty ||
                                _mechanics.isEmpty)
                            ? null
                            : _submitDispatch,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBayDropdown(bool isDark, Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TARGET WORKSHOP BAY',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textMutedDark
                : AppColors.textMutedLight,
          ),
        ),
        const SizedBox(height: 6),
        if (_bays.isEmpty)
          Text(
            'No bays initialized. Initialize bays on Workshop Floor first.',
            style: AppTypography.bodySmall(color: AppColors.danger),
          )
        else
          DropdownButtonFormField<int>(
            key: const Key('dropdown_dispatch_bay'),
            isExpanded: true,
            initialValue: _bays.any((b) => b.bayNumber == _selectedBayNumber)
                ? _selectedBayNumber
                : null,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
            ),
            items: _bays.map((bay) {
              final occupiedElsewhere = bay.isOccupied &&
                  bay.currentServiceOrderId != widget.serviceOrder.id;
              return DropdownMenuItem<int>(
                value: bay.bayNumber,
                child: Text(
                  occupiedElsewhere
                      ? '${bay.name} (Occupied: ${bay.currentOrderNumber ?? ''})'
                      : '${bay.name} (${bay.status.label})',
                  style: TextStyle(fontSize: 13, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _isAlreadyFullyDispatched
                ? null
                : (v) => setState(() => _selectedBayNumber = v),
          ),
      ],
    );
  }

  Widget _buildMechanicDropdown(bool isDark, Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'LEAD MECHANIC',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textMutedDark
                : AppColors.textMutedLight,
          ),
        ),
        const SizedBox(height: 6),
        if (_mechanics.isEmpty)
          Text(
            'No mechanic profiles found.',
            style: AppTypography.bodySmall(color: AppColors.danger),
          )
        else
          DropdownButtonFormField<String>(
            key: const Key('dropdown_dispatch_mechanic'),
            isExpanded: true,
            initialValue: _mechanics.any((m) => m['id'] == _selectedLeadMechanicId)
                ? _selectedLeadMechanicId
                : null,
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: AppSpacing.roundedSmall,
              ),
            ),
            items: _mechanics.map((m) {
              final id = m['id'] as String;
              final name = (m['full_name'] as String?) ?? 'Mechanic';
              return DropdownMenuItem<String>(
                value: id,
                child: Text(
                  name,
                  style: TextStyle(fontSize: 13, color: textColor),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: _isAlreadyFullyDispatched
                ? null
                : (v) => setState(() {
                      _selectedLeadMechanicId = v;
                      if (v != null) {
                        _selectedHelperMechanicIds.remove(v);
                      }
                    }),
          ),
      ],
    );
  }

  Widget _buildHelperMechanicsSelector(bool isDark, Color textColor) {
    final candidates =
        _mechanics.where((m) => m['id'] != _selectedLeadMechanicId).toList();
    if (candidates.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'HELPER MECHANICS (OPTIONAL)',
          style: AppTypography.labelSmall(
            color: isDark
                ? AppColors.textMutedDark
                : AppColors.textMutedLight,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: candidates.map((m) {
            final id = m['id'] as String;
            final name = (m['full_name'] as String?) ?? 'Mechanic';
            final selected = _selectedHelperMechanicIds.contains(id);
            return FilterChip(
              key: Key('chip_helper_mechanic_$id'),
              label: Text(name),
              selected: selected,
              onSelected: _isAlreadyFullyDispatched
                  ? null
                  : (isSelected) {
                      setState(() {
                        if (isSelected) {
                          _selectedHelperMechanicIds.add(id);
                        } else {
                          _selectedHelperMechanicIds.remove(id);
                        }
                      });
                    },
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildOperationEditor(int idx, bool isDark, Color textColor) {
    final op = _operations[idx];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PitCard(
        padding: const EdgeInsets.all(14),
        accentBorderLeft:
            op.isSupplementary ? AppColors.warning : AppColors.info,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (op.isSupplementary)
                      Checkbox(
                        key: Key('checkbox_dispatch_op_$idx'),
                        value: op.isSelected,
                        onChanged: (val) {
                          setState(() => op.isSelected = val ?? true);
                        },
                      ),
                    Text(
                      'TASK ${idx + 1}',
                      style: AppTypography.labelSmall(
                        color: op.isSupplementary
                            ? AppColors.warning
                            : AppColors.info,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (op.isSupplementary) ...[
                      const SizedBox(width: 8),
                      StatusBadge.warning('NEW SUPPLEMENTARY'),
                    ],
                  ],
                ),
                if (_operations.length > 1)
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 18,
                      color: AppColors.danger,
                    ),
                    tooltip: 'Remove Operation',
                    onPressed: () => _removeOperation(idx),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              key: Key('input_dispatch_op_title_$idx'),
              controller: op.titleController,
              decoration: const InputDecoration(
                labelText: 'Operation Title',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: Key('input_dispatch_op_desc_$idx'),
              controller: op.descriptionController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Instructions / Technical Notes',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: op.durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Est. Minutes',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: op.priority,
                    decoration: const InputDecoration(
                      labelText: 'Priority',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'low', child: Text('LOW')),
                      DropdownMenuItem(value: 'medium', child: Text('MEDIUM')),
                      DropdownMenuItem(value: 'high', child: Text('HIGH')),
                      DropdownMenuItem(value: 'urgent', child: Text('URGENT')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => op.priority = val);
                      }
                    },
                  ),
                ),
              ],
            ),
            if (_mechanics.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: Key('dropdown_op_mechanic_$idx'),
                initialValue: op.assignedMechanicId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Assigned Mechanic',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'Default: Lead Mechanic',
                      style: TextStyle(fontSize: 13, color: textColor),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  ..._mechanics.map((m) {
                    final id = m['id'] as String;
                    final name = (m['full_name'] as String?) ?? 'Mechanic';
                    return DropdownMenuItem<String?>(
                      value: id,
                      child: Text(
                        name,
                        style: TextStyle(fontSize: 13, color: textColor),
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }),
                ],
                onChanged: (val) {
                  setState(() => op.assignedMechanicId = val);
                },
              ),
            ],
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'CHECKLIST ITEMS (${op.checklists.length}):',
                  style: AppTypography.labelSmall(
                    color: isDark
                        ? AppColors.textMutedDark
                        : AppColors.textMutedLight,
                  ),
                ),
                TextButton(
                  onPressed: () => _addChecklistPrompt(idx),
                  child: const Text('+ Add Step'),
                ),
              ],
            ),
            ...op.checklists.asMap().entries.map((entry) {
              final stepIdx = entry.key;
              final stepLabel = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  children: [
                    const Icon(
                      Icons.check_box_outline_blank,
                      size: 14,
                      color: AppColors.info,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        stepLabel,
                        style: AppTypography.bodySmall(color: textColor),
                      ),
                    ),
                    if (op.checklists.length > 1)
                      IconButton(
                        constraints: const BoxConstraints(),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close, size: 14),
                        onPressed: () {
                          setState(() => op.checklists.removeAt(stepIdx));
                        },
                      ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
