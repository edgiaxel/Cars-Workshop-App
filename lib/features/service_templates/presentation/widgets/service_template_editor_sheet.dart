import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class _DraftInspectionCheckRow {
  _DraftInspectionCheckRow({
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

class _DraftEstimateLineRow {
  _DraftEstimateLineRow({
    this.itemType = 'labor',
    required String description,
    int quantity = 1,
    int unitPriceIdr = 0,
  })  : descriptionController = TextEditingController(text: description),
        quantityController = TextEditingController(text: quantity.toString()),
        priceController = TextEditingController(text: unitPriceIdr.toString());

  String itemType;
  final TextEditingController descriptionController;
  final TextEditingController quantityController;
  final TextEditingController priceController;

  void dispose() {
    descriptionController.dispose();
    quantityController.dispose();
    priceController.dispose();
  }
}

class _DraftOperationRow {
  _DraftOperationRow({
    required String title,
    String description = '',
    int durationMinutes = 45,
    List<String> checklists = const [],
  })  : titleController = TextEditingController(text: title),
        descriptionController = TextEditingController(text: description),
        durationController =
            TextEditingController(text: durationMinutes.toString()),
        checklistsController =
            TextEditingController(text: checklists.join('\n'));

  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController durationController;
  final TextEditingController checklistsController;

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    durationController.dispose();
    checklistsController.dispose();
  }
}

class _DraftQcItemRow {
  _DraftQcItemRow({
    required String category,
    required String itemName,
  })  : categoryController = TextEditingController(text: category),
        itemNameController = TextEditingController(text: itemName);

  final TextEditingController categoryController;
  final TextEditingController itemNameController;

  void dispose() {
    categoryController.dispose();
    itemNameController.dispose();
  }
}

/// Bottom sheet editor for creating or updating a service template or package.
///
/// Configures metadata alongside four nested blueprints: inspection check
/// items, default estimate seed lines, workshop operations, and QC checks.
class ServiceTemplateEditorSheet extends StatefulWidget {
  const ServiceTemplateEditorSheet({
    super.key,
    required this.repository,
    this.existing,
  });

  final IServiceTemplateRepository repository;
  final ServiceTemplateModel? existing;

  @override
  State<ServiceTemplateEditorSheet> createState() =>
      _ServiceTemplateEditorSheetState();
}

class _ServiceTemplateEditorSheetState
    extends State<ServiceTemplateEditorSheet> {
  static const List<String> _commonCategories = [
    'oil',
    'brakes',
    'tires',
    'maintenance',
    'component',
    'cleanup',
    'tune_up',
    'engine',
    'general',
  ];

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _codeController;
  late final TextEditingController _categoryController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;
  late final TextEditingController _basePriceController;
  late final TextEditingController _sortOrderController;

  late TemplateKind _templateKind;
  late bool _isActive;

  final List<_DraftInspectionCheckRow> _inspectionRows = [];
  final List<_DraftEstimateLineRow> _estimateRows = [];
  final List<_DraftOperationRow> _operationRows = [];
  final List<_DraftQcItemRow> _qcRows = [];

  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameController = TextEditingController(text: e?.name ?? '');
    _codeController = TextEditingController(text: e?.code ?? '');
    _categoryController =
        TextEditingController(text: e?.category ?? 'general');
    _descriptionController =
        TextEditingController(text: e?.description ?? '');
    _durationController = TextEditingController(
      text: (e?.estimatedDurationMinutes ?? 45).toString(),
    );
    _basePriceController = TextEditingController(
      text: e != null
          ? CurrencyFormatter.centsToIdr(e.baseLaborPriceCents).toString()
          : '150000',
    );
    _sortOrderController = TextEditingController(
      text: (e?.sortOrder ?? 100).toString(),
    );
    _templateKind = e?.templateKind ?? TemplateKind.template;
    _isActive = e?.isActive ?? true;

    if (e != null && e.inspectionItems.isNotEmpty) {
      for (final item in e.inspectionItems) {
        _inspectionRows.add(
          _DraftInspectionCheckRow(
            category: item.category,
            itemName: item.itemName,
            required: item.required,
          ),
        );
      }
    } else {
      _inspectionRows.add(
        _DraftInspectionCheckRow(
          category: 'General',
          itemName: '',
          required: true,
        ),
      );
    }

    if (e != null) {
      for (final line in e.defaultEstimateItems) {
        _estimateRows.add(
          _DraftEstimateLineRow(
            itemType: line.itemType,
            description: line.description,
            quantity: line.quantity,
            unitPriceIdr: CurrencyFormatter.centsToIdr(line.unitPriceCents),
          ),
        );
      }
      for (final op in e.defaultOperations) {
        _operationRows.add(
          _DraftOperationRow(
            title: op.title,
            description: op.description,
            durationMinutes: op.estimatedDurationMinutes,
            checklists: op.checklists,
          ),
        );
      }
      for (final qc in e.defaultQcItems) {
        _qcRows.add(
          _DraftQcItemRow(
            category: qc.category,
            itemName: qc.itemName,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    _categoryController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    _basePriceController.dispose();
    _sortOrderController.dispose();
    for (final row in _inspectionRows) {
      row.dispose();
    }
    for (final row in _estimateRows) {
      row.dispose();
    }
    for (final row in _operationRows) {
      row.dispose();
    }
    for (final row in _qcRows) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false) || _isSaving) return;

    final inspectionItems = _inspectionRows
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

    if (inspectionItems.isEmpty) {
      setState(() {
        _errorMessage = 'Define at least one non-empty inspection check item.';
      });
      return;
    }

    final estimateLines = _estimateRows
        .where((r) => r.descriptionController.text.trim().isNotEmpty)
        .map((r) {
          final qty = int.tryParse(r.quantityController.text.trim()) ?? 1;
          final unitIdr = int.tryParse(r.priceController.text.trim()) ?? 0;
          return TemplateEstimateLine(
            itemType: r.itemType,
            description: r.descriptionController.text.trim(),
            quantity: qty > 0 ? qty : 1,
            unitPriceCents: CurrencyFormatter.idrToCents(unitIdr < 0 ? 0 : unitIdr),
          );
        })
        .toList();

    final operations = _operationRows
        .where((r) => r.titleController.text.trim().isNotEmpty)
        .map((r) {
          final mins = int.tryParse(r.durationController.text.trim()) ?? 45;
          final steps = r.checklistsController.text
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          return TemplateOperationBlueprint(
            title: r.titleController.text.trim(),
            description: r.descriptionController.text.trim(),
            estimatedDurationMinutes: mins > 0 ? mins : 45,
            checklists: steps,
          );
        })
        .toList();

    final qcItems = _qcRows
        .where((r) => r.itemNameController.text.trim().isNotEmpty)
        .map(
          (r) => TemplateQcItem(
            category: r.categoryController.text.trim().isEmpty
                ? 'Safety'
                : r.categoryController.text.trim(),
            itemName: r.itemNameController.text.trim(),
          ),
        )
        .toList();

    final durationMins = int.tryParse(_durationController.text.trim()) ?? 60;
    final baseIdr = int.tryParse(_basePriceController.text.trim()) ?? 0;
    final sortOrder = int.tryParse(_sortOrderController.text.trim()) ?? 100;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final result = await widget.repository.upsertTemplate(
      id: widget.existing?.id,
      code: _codeController.text.trim().isNotEmpty
          ? _codeController.text.trim()
          : null,
      name: _nameController.text.trim(),
      templateKind: _templateKind,
      category: _categoryController.text.trim().isEmpty
          ? 'general'
          : _categoryController.text.trim(),
      description: _descriptionController.text.trim().isNotEmpty
          ? _descriptionController.text.trim()
          : null,
      estimatedDurationMinutes: durationMins > 0 ? durationMins : 60,
      baseLaborPriceCents:
          CurrencyFormatter.idrToCents(baseIdr < 0 ? 0 : baseIdr),
      inspectionItems: inspectionItems,
      defaultEstimateItems: estimateLines,
      defaultOperations: operations,
      defaultQcItems: qcItems,
      isActive: _isActive,
      sortOrder: sortOrder,
    );

    if (!mounted) return;

    result.when(
      success: (saved) => Navigator.of(context).pop(saved),
      failure: (err) {
        setState(() {
          _errorMessage = err.message;
          _isSaving = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final isEdit = widget.existing != null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(color: borderColor),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        isEdit
                            ? 'EDIT SERVICE TEMPLATE'
                            : 'CREATE SERVICE TEMPLATE',
                        style: AppTypography.headlineSmall(color: textColor),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_errorMessage != null) ...[
                  Container(
                    key: const Key('template-editor-error'),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.12),
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: AppTypography.bodySmall(color: AppColors.danger),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: TemplateKind.values.map((kind) {
                    return ChoiceChip(
                      key: Key('template-kind-${kind.name}'),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      label: Text(kind.label),
                      selected: _templateKind == kind,
                      onSelected: (selected) {
                        if (selected) setState(() => _templateKind = kind);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('template-name-input'),
                  controller: _nameController,
                  decoration: const InputDecoration(
                    labelText: 'Template / Package Name *',
                    hintText: 'e.g. Oil Change Service',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Name is required'
                      : null,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('template-code-input'),
                        controller: _codeController,
                        decoration: const InputDecoration(
                          labelText: 'Code (Optional)',
                          hintText: 'TPL-OIL',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const Key('template-category-input'),
                        controller: _categoryController,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          hintText: 'oil, brakes, tires',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _commonCategories.map((cat) {
                    return ActionChip(
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      label: Text(cat),
                      onPressed: () {
                        setState(() => _categoryController.text = cat);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const Key('template-description-input'),
                  controller: _descriptionController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('template-duration-input'),
                        controller: _durationController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Duration (min) *',
                        ),
                        validator: (val) {
                          final mins = int.tryParse(val?.trim() ?? '');
                          if (mins == null || mins <= 0) {
                            return 'Enter > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        key: const Key('template-price-input'),
                        controller: _basePriceController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Base Price (Rp)',
                          prefixText: 'Rp ',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 82,
                      child: TextFormField(
                        key: const Key('template-sort-input'),
                        controller: _sortOrderController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(labelText: 'Order'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Active in Catalog & Customer Booking'),
                  value: _isActive,
                  onChanged: (val) => setState(() => _isActive = val),
                ),
                const Divider(height: 24),
                _buildInspectionChecksSection(textColor, borderColor),
                const SizedBox(height: 14),
                _buildEstimateLinesSection(textColor, borderColor),
                const SizedBox(height: 14),
                _buildOperationsSection(textColor, borderColor),
                const SizedBox(height: 14),
                _buildQcSection(textColor),
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    key: const Key('btn-save-template'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.racingRed,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _isSaving ? null : _save,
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
                          ? 'SAVING TEMPLATE...'
                          : (isEdit ? 'SAVE CHANGES' : 'CREATE TEMPLATE'),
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

  Widget _buildInspectionChecksSection(Color textColor, Color borderColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          title: 'INSPECTION CHECK ITEMS (${_inspectionRows.length})',
          addKey: const Key('btn-add-inspection-check'),
          addLabel: 'Add Check',
          onAdd: () {
            setState(() {
              _inspectionRows.add(
                _DraftInspectionCheckRow(
                  category: _inspectionRows.isNotEmpty
                      ? _inspectionRows.last.categoryController.text
                      : 'General',
                  itemName: '',
                  required: true,
                ),
              );
            });
          },
          textColor: textColor,
        ),
        const SizedBox(height: 8),
        ..._inspectionRows.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: TextField(
                          key: Key('tpl-check-category-$idx'),
                          controller: row.categoryController,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: Key('tpl-check-name-$idx'),
                          controller: row.itemNameController,
                          decoration: const InputDecoration(
                            labelText: 'Check Item Name *',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('tpl-check-remove-$idx'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove Check',
                        onPressed: _inspectionRows.length <= 1
                            ? null
                            : () {
                                setState(() {
                                  final removed = _inspectionRows.removeAt(idx);
                                  removed.dispose();
                                });
                              },
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Required Check'),
                    value: row.required,
                    onChanged: (val) =>
                        setState(() => row.required = val ?? true),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildEstimateLinesSection(Color textColor, Color borderColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          title: 'DEFAULT ESTIMATE LINES (${_estimateRows.length})',
          addKey: const Key('btn-add-estimate-line'),
          addLabel: 'Add Line',
          onAdd: () {
            setState(() {
              _estimateRows.add(
                _DraftEstimateLineRow(
                  itemType: 'labor',
                  description: '',
                  quantity: 1,
                  unitPriceIdr: 0,
                ),
              );
            });
          },
          textColor: textColor,
        ),
        const SizedBox(height: 8),
        ..._estimateRows.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      DropdownButton<String>(
                        key: Key('tpl-est-type-$idx'),
                        value: row.itemType,
                        items: const [
                          DropdownMenuItem(
                            value: 'labor',
                            child: Text('LABOR'),
                          ),
                          DropdownMenuItem(value: 'part', child: Text('PART')),
                          DropdownMenuItem(
                            value: 'package',
                            child: Text('PACKAGE'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => row.itemType = val);
                        },
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: Key('tpl-est-desc-$idx'),
                          controller: row.descriptionController,
                          decoration: const InputDecoration(
                            labelText: 'Line Description',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('tpl-est-remove-$idx'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove Line',
                        onPressed: () {
                          setState(() {
                            final removed = _estimateRows.removeAt(idx);
                            removed.dispose();
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      SizedBox(
                        width: 84,
                        child: TextField(
                          key: Key('tpl-est-qty-$idx'),
                          controller: row.quantityController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Qty',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: Key('tpl-est-price-$idx'),
                          controller: row.priceController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Unit Price (Rp)',
                            prefixText: 'Rp ',
                            isDense: true,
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
      ],
    );
  }

  Widget _buildOperationsSection(Color textColor, Color borderColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          title: 'DEFAULT OPERATIONS (${_operationRows.length})',
          addKey: const Key('btn-add-default-operation'),
          addLabel: 'Add Operation',
          onAdd: () {
            setState(() {
              _operationRows.add(_DraftOperationRow(title: ''));
            });
          },
          textColor: textColor,
        ),
        const SizedBox(height: 8),
        ..._operationRows.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          key: Key('tpl-op-title-$idx'),
                          controller: row.titleController,
                          decoration: const InputDecoration(
                            labelText: 'Operation Title',
                            isDense: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 84,
                        child: TextField(
                          key: Key('tpl-op-duration-$idx'),
                          controller: row.durationController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Min',
                            isDense: true,
                          ),
                        ),
                      ),
                      IconButton(
                        key: Key('tpl-op-remove-$idx'),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.danger,
                        ),
                        tooltip: 'Remove Operation',
                        onPressed: () {
                          setState(() {
                            final removed = _operationRows.removeAt(idx);
                            removed.dispose();
                          });
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: Key('tpl-op-desc-$idx'),
                    controller: row.descriptionController,
                    decoration: const InputDecoration(
                      labelText: 'Operation Instructions',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: Key('tpl-op-checklists-$idx'),
                    controller: row.checklistsController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Checklist Steps (one per line)',
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildQcSection(Color textColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          title: 'DEFAULT QC CHECKS (${_qcRows.length})',
          addKey: const Key('btn-add-default-qc'),
          addLabel: 'Add QC Check',
          onAdd: () {
            setState(() {
              _qcRows.add(_DraftQcItemRow(category: 'Safety', itemName: ''));
            });
          },
          textColor: textColor,
        ),
        const SizedBox(height: 8),
        ..._qcRows.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: Key('tpl-qc-category-$idx'),
                    controller: row.categoryController,
                    decoration: const InputDecoration(
                      labelText: 'QC Category',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 3,
                  child: TextField(
                    key: Key('tpl-qc-name-$idx'),
                    controller: row.itemNameController,
                    decoration: const InputDecoration(
                      labelText: 'QC Check Name',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('tpl-qc-remove-$idx'),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  tooltip: 'Remove QC Check',
                  onPressed: () {
                    setState(() {
                      final removed = _qcRows.removeAt(idx);
                      removed.dispose();
                    });
                  },
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required Key addKey,
    required String addLabel,
    required VoidCallback onAdd,
    required Color textColor,
  }) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Text(
          title,
          style: AppTypography.labelMedium(
            color: textColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        OutlinedButton.icon(
          key: addKey,
          style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
          onPressed: onAdd,
          icon: const Icon(Icons.add, size: 16),
          label: Text(addLabel),
        ),
      ],
    );
  }
}
