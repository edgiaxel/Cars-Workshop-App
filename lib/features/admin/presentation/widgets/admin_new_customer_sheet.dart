import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_customer_cards.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Bottom sheet for creating either a Walk-in Guest or a Registered Customer + vehicle.
class AdminNewCustomerSheet extends StatefulWidget {
  const AdminNewCustomerSheet({
    super.key,
    required this.onCustomerAdded,
    this.onAddCustomerOverride,
  });

  final ValueChanged<AdminCustomerEntry> onCustomerAdded;
  final Future<AdminCustomerEntry> Function(Map<String, dynamic> payload)?
      onAddCustomerOverride;

  @override
  State<AdminNewCustomerSheet> createState() => _AdminNewCustomerSheetState();
}

class _AdminNewCustomerSheetState extends State<AdminNewCustomerSheet> {
  final _formKey = GlobalKey<FormState>();

  int _intakeMode = 0;
  bool _isSubmitting = false;
  String? _submitError;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _plateController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController();
  final _mileageController = TextEditingController();
  final _companyNameController = TextEditingController();
  String _customerType = 'individual';

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _plateController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _mileageController.dispose();
    _companyNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final plate = _plateController.text.trim().toUpperCase();
    final isGuest = _intakeMode == 0;
    final custType = isGuest ? 'individual' : _customerType;
    final compName = (!isGuest && custType == 'company')
        ? _companyNameController.text.trim()
        : null;

    try {
      if (widget.onAddCustomerOverride != null) {
        final created = await widget.onAddCustomerOverride!({
          'full_name': name,
          'phone_number': phone,
          'email': email,
          'customer_type': custType,
          'company_name': compName,
          'is_guest': isGuest,
          'license_plate': plate,
          'make': _makeController.text.trim(),
          'model': _modelController.text.trim(),
        });
        widget.onCustomerAdded(created);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final client = Supabase.instance.client;
      final customerInsert = await client
          .from('customers')
          .insert({
            'full_name': name,
            'phone_number': phone.isNotEmpty ? phone : null,
            'email': email.isNotEmpty ? email : null,
            'customer_type': custType,
            'company_name':
                (compName != null && compName.isNotEmpty) ? compName : null,
            'is_guest': isGuest,
          })
          .select()
          .single();

      final customerId = customerInsert['id'] as String;

      if (plate.isNotEmpty) {
        await client.from('vehicles').insert({
          'customer_id': customerId,
          'license_plate': plate,
          'make': _makeController.text.trim().isNotEmpty
              ? _makeController.text.trim()
              : 'Vehicle',
          'model': _modelController.text.trim().isNotEmpty
              ? _modelController.text.trim()
              : 'Standard',
          'year': int.tryParse(_yearController.text.trim()) ?? DateTime.now().year,
          'mileage': int.tryParse(_mileageController.text.trim()) ?? 0,
          'notes': isGuest ? 'Walk-in Intake' : 'Admin Registered Customer',
        });
      }

      final newEntry = AdminCustomerEntry(
        id: customerId,
        fullName: name,
        phoneNumber: phone.isNotEmpty ? phone : '-',
        email: email.isNotEmpty ? email : (isGuest ? 'Walk-in Guest' : '-'),
        customerType: isGuest ? CustomerType.guest : CustomerType.registered,
        accountTier: custType,
        companyName:
            (compName != null && compName.isNotEmpty) ? compName : null,
        vehicles: plate.isNotEmpty ? [plate] : [],
        totalVisits: 0,
        lastVisitDate: 'No visits yet',
      );

      widget.onCustomerAdded(newEntry);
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
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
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
                  Expanded(
                    child: Text(
                      _intakeMode == 0
                          ? 'WALK-IN GUEST INTAKE'
                          : 'MANUAL CUSTOMER REGISTRATION',
                      style: AppTypography.headlineSmall(
                        color: isDark
                            ? AppColors.textPrimaryDark
                            : AppColors.graphitePrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_submitError != null) ...[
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
                    _submitError!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    label: Text('Walk-in Guest'),
                    icon: Icon(Icons.directions_walk),
                  ),
                  ButtonSegment(
                    value: 1,
                    label: Text('Register Customer'),
                    icon: Icon(Icons.how_to_reg),
                  ),
                ],
                selected: {_intakeMode},
                onSelectionChanged: (val) {
                  setState(() => _intakeMode = val.first);
                },
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _intakeMode == 0
                      ? AppColors.warning.withValues(alpha: 0.12)
                      : AppColors.info.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: _intakeMode == 0
                        ? AppColors.warning.withValues(alpha: 0.3)
                        : AppColors.info.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  _intakeMode == 0
                      ? 'Walk-in guest intake is permitted for individual private customers. Corporate accounts must be registered.'
                      : 'Admin manual registration adds a customer directly to the system (individual or company fleet).',
                  style: AppTypography.bodySmall(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_intakeMode == 1) ...[
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Individual Account'),
                        selected: _customerType == 'individual',
                        onSelected: (_) =>
                            setState(() => _customerType = 'individual'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: const Text('Company / Fleet'),
                        selected: _customerType == 'company',
                        onSelected: (_) =>
                            setState(() => _customerType = 'company'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (_customerType == 'company') ...[
                  TextFormField(
                    controller: _companyNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Company / Fleet Name',
                      hintText: 'e.g. Aston Martin Racing',
                      prefixIcon: Icon(Icons.business_outlined, size: 20),
                    ),
                    validator: (val) => val == null || val.trim().isEmpty
                        ? 'Company name required'
                        : null,
                  ),
                  const SizedBox(height: 14),
                ],
              ],
              TextFormField(
                key: const Key('guest-name-input'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: _intakeMode == 1 && _customerType == 'company'
                      ? 'Contact Person Name'
                      : 'Customer Full Name',
                  hintText: 'e.g. Budi Santoso',
                  prefixIcon: const Icon(Icons.person_outline, size: 20),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? 'Name is required'
                    : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                key: const Key('guest-phone-input'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  hintText: '+6281234567890',
                  prefixIcon: Icon(Icons.phone_outlined, size: 20),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? 'Phone number is required'
                    : null,
              ),
              const SizedBox(height: 14),
              if (_intakeMode == 1) ...[
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email Address',
                    hintText: 'client@company.com',
                    prefixIcon: Icon(Icons.email_outlined, size: 20),
                  ),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) {
                      return 'Email is required';
                    }
                    if (!val.contains('@')) return 'Valid email required';
                    return null;
                  },
                ),
                const SizedBox(height: 14),
              ],
              Text(
                'INITIAL VEHICLE INTAKE',
                style: AppTypography.labelMedium(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('guest-plate-input'),
                controller: _plateController,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s]')),
                  TextInputFormatter.withFunction(
                    (oldVal, newVal) => TextEditingValue(
                      text: newVal.text.toUpperCase(),
                      selection: newVal.selection,
                    ),
                  ),
                ],
                decoration: const InputDecoration(
                  labelText: 'License Plate (e.g. B 1234 XYZ)',
                  hintText: 'B 1234 XYZ',
                  prefixIcon: Icon(Icons.directions_car_outlined, size: 20),
                ),
                validator: (val) {
                  if (_intakeMode == 0 && (val == null || val.trim().isEmpty)) {
                    return 'Vehicle plate required for walk-in intake';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _makeController,
                      decoration: const InputDecoration(
                        labelText: 'Make',
                        hintText: 'Honda',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _modelController,
                      decoration: const InputDecoration(
                        labelText: 'Model',
                        hintText: 'Civic RS',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _yearController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Year',
                        hintText: '2024',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _mileageController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Mileage (KM)',
                        hintText: '15000',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              ElevatedButton(
                key: const Key('submit-guest-intake-button'),
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        _intakeMode == 0
                            ? 'CREATE WALK-IN GUEST RECORD'
                            : 'REGISTER CUSTOMER RECORD',
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
