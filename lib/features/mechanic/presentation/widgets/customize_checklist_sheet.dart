import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/inspections/data/repositories/inspection_repository.dart';
import 'package:pitmate/features/mechanic/presentation/widgets/inspection_workspace_cards.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Bottom sheet letting the mechanic switch or merge inspection templates,
/// expand to the full 17-point standard checklist, or add/remove custom checks.
class CustomizeChecklistSheet extends StatefulWidget {
  const CustomizeChecklistSheet({
    super.key,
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
  State<CustomizeChecklistSheet> createState() => _CustomizeChecklistSheetState();
}

class _CustomizeChecklistSheetState extends State<CustomizeChecklistSheet> {
  late List<InspectionCheckItem> _draftItems;
  String? _draftTemplateId;
  late String _draftTemplateName;

  bool _isLoadingTemplates = true;
  String? _templatesError;
  List<ServiceTemplateModel> _templates = [];
  int _templateFilterIndex = 0; // 0 = All, 1 = Templates, 2 = Packages

  final _categoryController = TextEditingController();
  final _itemNameController = TextEditingController();
  String? _customCheckError;

  bool _isSaving = false;
  String? _saveError;

  @override
  void initState() {
    super.initState();
    _draftItems = List<InspectionCheckItem>.from(widget.initialItems);
    _draftTemplateId = widget.initialTemplateId;
    _draftTemplateName = widget.initialTemplateName;
    _categoryController.text =
        _draftItems.isNotEmpty ? _draftItems.first.category : 'General';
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
      success: (list) => setState(() {
        _templates = list;
        _isLoadingTemplates = false;
      }),
      failure: (err) => setState(() {
        _templatesError = err.message;
        _isLoadingTemplates = false;
      }),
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
          SnackBar(content: Text('All checks from ${template.name} are already included.')),
        );
    }
  }

  void _expandToFull17Point() {
    for (final t in _templates) {
      if (t.isFullInspection && t.inspectionItems.isNotEmpty) {
        _switchToTemplate(t);
        return;
      }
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
      setState(() => _customCheckError = '"$itemName" already exists in $category.');
      return;
    }

    setState(() {
      _draftItems.add(
        InspectionCheckItem(category: category, itemName: itemName, required: true),
      );
      _draftTemplateId = null;
      if (_draftTemplateName.isEmpty) _draftTemplateName = 'Custom Checklist';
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

    final resolvedName =
        _draftTemplateName.trim().isNotEmpty ? _draftTemplateName.trim() : 'Custom Checklist';

    final res = await widget.inspectionRepository.updateChecklistSchema(
      inspectionId: widget.inspectionId,
      checklistSchema: _draftItems,
      templateId: _draftTemplateId,
      templateName: resolvedName,
    );

    if (!mounted) return;
    res.when(
      success: (updated) {
        final normalized =
            (updated.checklistSchema == null || updated.checklistSchema!.isEmpty)
                ? updated.copyWith(
                    checklistSchema: _draftItems,
                    templateId: _draftTemplateId,
                    templateName: resolvedName,
                  )
                : updated;
        Navigator.of(context).pop(normalized);
      },
      failure: (err) => setState(() {
        _isSaving = false;
        _saveError = err.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBg = isDark ? AppColors.surfaceElevatedDark : AppColors.backgroundLight;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor = isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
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
            padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                              style: AppTypography.headlineSmall(color: textColor),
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
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        tooltip: 'Close',
                        icon: Icon(Icons.close, color: textColor),
                        onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: borderColor),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                              onPressed: _isSaving ? null : _expandToFull17Point,
                              icon: const Icon(Icons.open_in_full, size: 16),
                              label: const Text('Expand to Full 17-Point'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'SWITCH OR MERGE TEMPLATE / PACKAGE',
                          style: AppTypography.labelSmall(
                            color: mutedColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildTemplateFilterChips(isDark, textColor),
                        const SizedBox(height: 10),
                        _buildTemplateCatalogList(
                          filteredTemplates: filteredTemplates,
                          isDark: isDark,
                          cardBg: cardBg,
                          borderColor: borderColor,
                          textColor: textColor,
                          mutedColor: mutedColor,
                          dangerText: dangerText,
                          infoColor: infoColor,
                        ),
                        const SizedBox(height: 16),
                        _buildCustomCheckForm(
                          categorySuggestions: categorySuggestions,
                          textColor: textColor,
                          mutedColor: mutedColor,
                          dangerText: dangerText,
                        ),
                        const SizedBox(height: 18),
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
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(color: borderColor),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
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
                                        style: AppTypography.telemetrySmall(color: mutedColor),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: Key('btn_remove_check_item_$index'),
                                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                                  tooltip: canRemove
                                      ? 'Remove check item'
                                      : 'At least 1 item required',
                                  icon: Icon(
                                    Icons.delete_outline,
                                    color: canRemove ? dangerText : mutedColor,
                                    size: 20,
                                  ),
                                  onPressed: canRemove ? () => _removeItemAt(index) : null,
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
                              border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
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
                Divider(height: 1, color: borderColor),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: ElevatedButton.icon(
                    key: const Key('btn_save_checklist_schema'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.racingRed,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(double.infinity, 48),
                      shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
                    ),
                    onPressed: _isSaving ? null : _saveSchema,
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save_outlined, size: 18),
                    label: Text(
                      _isSaving ? 'Saving...' : 'Save Checklist (${_draftItems.length} items)',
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

  Widget _buildTemplateFilterChips(bool isDark, Color textColor) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in const [(0, 'All'), (1, 'Templates'), (2, 'Packages')])
          ChoiceChip(
            key: Key('chip_tpl_filter_${entry.$1}'),
            materialTapTargetSize: MaterialTapTargetSize.padded,
            label: Text(entry.$2),
            selected: _templateFilterIndex == entry.$1,
            selectedColor: AppColors.racingRed.withValues(alpha: 0.14),
            labelStyle: AppTypography.labelSmall(
              color: _templateFilterIndex == entry.$1
                  ? (isDark ? AppColors.accentRed : AppColors.racingRed)
                  : textColor,
              fontWeight: FontWeight.w700,
            ),
            onSelected: (_) => setState(() => _templateFilterIndex = entry.$1),
          ),
      ],
    );
  }

  Widget _buildTemplateCatalogList({
    required List<ServiceTemplateModel> filteredTemplates,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color textColor,
    required Color mutedColor,
    required Color dangerText,
    required Color infoColor,
  }) {
    if (_isLoadingTemplates) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_templatesError != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.danger.withValues(alpha: 0.1),
          borderRadius: AppSpacing.roundedSmall,
          border: Border.all(color: AppColors.danger.withValues(alpha: 0.35)),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            Text('Unable to load template catalog.', style: AppTypography.bodySmall(color: dangerText)),
            TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              onPressed: _fetchTemplates,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (filteredTemplates.isEmpty) {
      return Container(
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
      );
    }

    return Column(
      children: filteredTemplates.map((tpl) {
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: AppSpacing.roundedSmall,
            border: Border.all(
              color: _draftTemplateId == tpl.id ? AppColors.racingRed : borderColor,
              width: _draftTemplateId == tpl.id ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    tpl.name,
                    style: AppTypography.labelMedium(color: textColor, fontWeight: FontWeight.w700),
                  ),
                  StatusBadge(
                    label: tpl.templateKind.label,
                    type: tpl.isPackage ? StatusBadgeType.warning : StatusBadgeType.info,
                  ),
                  Text('${tpl.checkCount} checks', style: AppTypography.telemetrySmall(color: mutedColor)),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    key: Key('btn_switch_template_${tpl.id}'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: isDark ? AppColors.accentRed : AppColors.racingRed,
                      side: BorderSide(color: isDark ? AppColors.accentRed : AppColors.racingRed),
                    ),
                    onPressed: _isSaving ? null : () => _switchToTemplate(tpl),
                    child: const Text('Switch'),
                  ),
                  OutlinedButton(
                    key: Key('btn_merge_template_${tpl.id}'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      foregroundColor: infoColor,
                      side: BorderSide(color: infoColor),
                    ),
                    onPressed: _isSaving ? null : () => _mergeTemplate(tpl),
                    child: const Text('+ Merge'),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildCustomCheckForm({
    required List<String> categorySuggestions,
    required Color textColor,
    required Color mutedColor,
    required Color dangerText,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'ADD CUSTOM CHECK',
          style: AppTypography.labelSmall(color: mutedColor, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: categorySuggestions.map((cat) {
            return ActionChip(
              materialTapTargetSize: MaterialTapTargetSize.padded,
              label: Text(cat, style: AppTypography.labelSmall(color: textColor)),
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
            style: AppTypography.bodySmall(color: dangerText, fontWeight: FontWeight.w600),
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
      ],
    );
  }
}
