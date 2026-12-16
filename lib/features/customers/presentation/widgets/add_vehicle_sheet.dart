import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/customers/models/customer_vehicle.dart';

/// Bottom sheet form for registering a new vehicle in the customer's garage.
/// Checks [existingPlates] live to prevent duplicate license plate submissions.
class AddVehicleSheet extends StatefulWidget {
  const AddVehicleSheet({
    super.key,
    required this.existingPlates,
    required this.onVehicleAdded,
  });

  final List<String> existingPlates;
  final Future<void> Function(CustomerVehicle) onVehicleAdded;

  @override
  State<AddVehicleSheet> createState() => _AddVehicleSheetState();
}

class _AddVehicleSheetState extends State<AddVehicleSheet> {
  final _formKey = GlobalKey<FormState>();
  final _plateController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _mileageController = TextEditingController();
  final _trimController = TextEditingController();
  final _colorController = TextEditingController();

  bool _isDuplicate = false;
  bool _isSubmitting = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _plateController.addListener(_checkDuplicatePlate);
  }

  @override
  void dispose() {
    _plateController.removeListener(_checkDuplicatePlate);
    _plateController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _mileageController.dispose();
    _trimController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  String _normalizePlate(String text) =>
      text.trim().toUpperCase().replaceAll(RegExp(r'\s+'), ' ');

  void _checkDuplicatePlate() {
    final current = _normalizePlate(_plateController.text);
    if (current.isEmpty) {
      if (_isDuplicate) setState(() => _isDuplicate = false);
      return;
    }

    final exists = widget.existingPlates.any((p) => _normalizePlate(p) == current);
    if (exists != _isDuplicate) {
      setState(() => _isDuplicate = exists);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_isDuplicate || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final vehicle = CustomerVehicle(
      id: 'v-${DateTime.now().millisecondsSinceEpoch}',
      make: _makeController.text.trim(),
      model: _modelController.text.trim(),
      year: int.tryParse(_yearController.text.trim()) ?? DateTime.now().year,
      licensePlate: _normalizePlate(_plateController.text),
      mileageKm: int.tryParse(_mileageController.text.trim()) ?? 0,
      trim: _trimController.text.trim(),
      colorName: _colorController.text.trim(),
      status: VehicleStatus.ready,
    );

    try {
      await widget.onVehicleAdded(vehicle);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitError = e.toString().replaceAll('Exception: ', '');
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 1,
        ),
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ADD VEHICLE TO GARAGE',
                    style: AppTypography.headlineSmall(
                      color: isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_submitError != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                  ),
                  child: Text(
                    _submitError!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ),
                const SizedBox(height: 12),
              ],

              TextFormField(
                key: const Key('vehicle-plate-input'),
                controller: _plateController,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s]')),
                  _UpperCaseTextFormatter(),
                ],
                decoration: InputDecoration(
                  labelText: 'License Plate (e.g. B 1234 XYZ)',
                  hintText: 'B 1234 PM',
                  prefixIcon: const Icon(Icons.confirmation_number_outlined, size: 20),
                  suffixIcon:
                      _isDuplicate ? const Icon(Icons.warning_amber, color: AppColors.danger) : null,
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'License plate is required';
                  if (_isDuplicate) return 'This plate is already registered in PitMate registry';
                  return null;
                },
              ),

              if (_isDuplicate) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('duplicate-plate-warning'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.danger, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'DUPLICATE WARNING: Vehicle with plate "${_normalizePlate(_plateController.text)}" already exists in PitMate.',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-make-input'),
                      controller: _makeController,
                      decoration: const InputDecoration(labelText: 'Make', hintText: 'Honda'),
                      validator: (val) =>
                          val == null || val.trim().isEmpty ? 'Make required' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-model-input'),
                      controller: _modelController,
                      decoration: const InputDecoration(labelText: 'Model', hintText: 'Civic RS'),
                      validator: (val) =>
                          val == null || val.trim().isEmpty ? 'Model required' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-year-input'),
                      controller: _yearController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(labelText: 'Year', hintText: '2024'),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Year required';
                        final parsed = int.tryParse(val.trim());
                        if (parsed == null || parsed < 1950 || parsed > DateTime.now().year + 2) {
                          return 'Valid year required';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-mileage-input'),
                      controller: _mileageController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Mileage (km)',
                        hintText: '15000',
                      ),
                      validator: (val) =>
                          val == null || val.trim().isEmpty ? 'Mileage required' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-trim-input'),
                      controller: _trimController,
                      decoration: const InputDecoration(
                        labelText: 'Engine / Trim',
                        hintText: '1.5L Turbo',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      key: const Key('vehicle-color-input'),
                      controller: _colorController,
                      decoration: const InputDecoration(
                        labelText: 'Color',
                        hintText: 'Platinum White',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),

              ElevatedButton(
                key: const Key('submit-add-vehicle-button'),
                onPressed: (_isDuplicate || _isSubmitting) ? null : _submit,
                style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('REGISTER VEHICLE TO GARAGE'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    return TextEditingValue(text: newValue.text.toUpperCase(), selection: newValue.selection);
  }
}
