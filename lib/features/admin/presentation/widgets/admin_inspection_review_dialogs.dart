import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/inspections/data/models/inspection_model.dart';
import 'package:pitmate/features/inspections/data/repositories/inspection_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

/// Dialog for assigning an inspection mechanic to the active inspection record.
class AssignInspectionMechanicDialog extends StatefulWidget {
  const AssignInspectionMechanicDialog({
    super.key,
    required this.orderNumber,
    required this.currentMechanicId,
    required this.mechanics,
  });

  final String orderNumber;
  final String? currentMechanicId;
  final List<Map<String, dynamic>> mechanics;

  @override
  State<AssignInspectionMechanicDialog> createState() =>
      _AssignInspectionMechanicDialogState();
}

class _AssignInspectionMechanicDialogState
    extends State<AssignInspectionMechanicDialog> {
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

/// Dialog for dispatching a follow-up inspection when mid-repair issues arise.
class AssignAdditionalInspectionDialog extends StatefulWidget {
  const AssignAdditionalInspectionDialog({
    super.key,
    required this.orderNumber,
    required this.mechanics,
    required this.onAssign,
  });

  final String orderNumber;
  final List<Map<String, dynamic>> mechanics;
  final Future<void> Function(String mechanicId, String? notes) onAssign;

  @override
  State<AssignAdditionalInspectionDialog> createState() =>
      _AssignAdditionalInspectionDialogState();
}

class _AssignAdditionalInspectionDialogState
    extends State<AssignAdditionalInspectionDialog> {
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
          onPressed: (_isSaving || widget.mechanics.isEmpty) ? null : _submit,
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

/// Dialog for pricing mid-repair additional findings into a supplementary estimate.
class SupplementaryEstimateDialog extends StatefulWidget {
  const SupplementaryEstimateDialog({
    super.key,
    required this.orderNumber,
    required this.additionalFindings,
    required this.taxPercent,
    required this.onSubmit,
    this.onApproveAtCounter,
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
  final Future<void> Function({
    required List<Map<String, dynamic>> items,
    required int subtotalCents,
    required int taxCents,
    required int totalCents,
    required String? notes,
  })? onApproveAtCounter;

  @override
  State<SupplementaryEstimateDialog> createState() =>
      _SupplementaryEstimateDialogState();
}

class _SupplementaryEstimateDialogState
    extends State<SupplementaryEstimateDialog> {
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
    final seed = unreported.isNotEmpty ? unreported : widget.additionalFindings;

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

  Future<void> _submit({bool approveAtCounter = false}) async {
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
      final handler =
          approveAtCounter && widget.onApproveAtCounter != null
              ? widget.onApproveAtCounter!
              : widget.onSubmit;
      await handler(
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
        if (widget.onApproveAtCounter != null)
          ElevatedButton(
            key: const Key('btn_approve_supplementary_at_counter'),
            onPressed:
                _isSaving ? null : () => _submit(approveAtCounter: true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 48),
            ),
            child: const Text('APPROVE AT COUNTER'),
          ),
        ElevatedButton(
          key: const Key('btn_publish_supplementary_estimate'),
          onPressed: _isSaving ? null : () => _submit(),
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

/// Dialog for loading template presets or customizing inspection checklist items.
class EditChecklistScopeDialog extends StatefulWidget {
  const EditChecklistScopeDialog({
    super.key,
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
  State<EditChecklistScopeDialog> createState() =>
      _EditChecklistScopeDialogState();
}

class _EditChecklistScopeDialogState extends State<EditChecklistScopeDialog> {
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
    _scopeNameController.text = widget.inspection.templateName ??
        widget.initialScopeName ??
        'Custom Checklist';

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
                  initialValue:
                      _templates.any((t) => t.id == _selectedTemplateId)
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
