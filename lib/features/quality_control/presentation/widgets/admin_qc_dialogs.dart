import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';

/// Dialog collecting mandatory defect notes when failing QC and returning to repair.
class QcCorrectionDialog extends StatefulWidget {
  const QcCorrectionDialog({super.key});

  @override
  State<QcCorrectionDialog> createState() => _QcCorrectionDialogState();
}

class _QcCorrectionDialogState extends State<QcCorrectionDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      title: Row(
        children: [
          const Icon(
            Icons.assignment_return_outlined,
            color: AppColors.accentRed,
            size: 26,
          ),
          const SizedBox(width: AppSpacing.space8),
          Text(
            'FAIL & RETURN TO REPAIR',
            style: AppTypography.headlineSmall(color: AppColors.accentRed),
          ),
        ],
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Specify the defect or required rework for the assigned mechanic. The service order will revert to in_progress.',
                  style: AppTypography.bodySmall(),
                ),
                const SizedBox(height: AppSpacing.space12),
                TextFormField(
                  key: const Key('qc_correction_notes_input'),
                  controller: _controller,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Correction Notes / Defect Details',
                    hintText:
                        'e.g. Brake pedal spongy under heavy pressure. Bleed lines again.',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length < 5) {
                      return 'Please enter detailed correction notes (min 5 characters).';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text('CANCEL', style: AppTypography.labelMedium()),
        ),
        ElevatedButton(
          key: const Key('qc_confirm_return_button'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop(_controller.text.trim());
            }
          },
          child: Text(
            'RETURN TO REPAIR',
            style: AppTypography.labelMedium(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

/// Dialog for appending an ad-hoc verification item to the active QC checklist.
class AddCustomQcCheckDialog extends StatefulWidget {
  const AddCustomQcCheckDialog({
    super.key,
    required this.categories,
  });

  final List<String> categories;

  @override
  State<AddCustomQcCheckDialog> createState() => _AddCustomQcCheckDialogState();
}

class _AddCustomQcCheckDialogState extends State<AddCustomQcCheckDialog> {
  final _formKey = GlobalKey<FormState>();
  final _itemController = TextEditingController();
  late String _selectedCategory;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.categories.contains('Custom QC')
        ? 'Custom QC'
        : widget.categories.first;
  }

  @override
  void dispose() {
    _itemController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? AppColors.surfaceDark
          : AppColors.surfaceLight,
      title: Text('ADD CUSTOM QC CHECK', style: AppTypography.headlineSmall()),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('dropdown_custom_qc_category'),
                  initialValue: _selectedCategory,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items: widget.categories
                      .map(
                        (cat) => DropdownMenuItem(value: cat, child: Text(cat)),
                      )
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('input_custom_qc_item_name'),
                  controller: _itemController,
                  decoration: const InputDecoration(
                    labelText: 'Verification Item *',
                    hintText: 'e.g. Road test vibration free at 80 km/h',
                    border: OutlineInputBorder(),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().length < 2) {
                      return 'Enter a verification item name.';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_add_custom_qc'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.racingRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(44, 44),
          ),
          onPressed: () {
            if (_formKey.currentState?.validate() ?? false) {
              Navigator.of(context).pop((
                category: _selectedCategory,
                itemName: _itemController.text.trim(),
              ));
            }
          },
          child: const Text('ADD QC CHECK'),
        ),
      ],
    );
  }
}
