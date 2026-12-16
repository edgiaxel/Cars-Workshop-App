import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_customer_cards.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Bottom sheet to edit customer profile details or add a vehicle to their fleet.
class AdminEditCustomerSheet extends StatefulWidget {
  const AdminEditCustomerSheet({
    super.key,
    required this.customer,
    this.initialTab = 0,
    required this.onCustomerUpdated,
    required this.onVehicleAdded,
    this.onEditCustomerOverride,
    this.onAddVehicleOverride,
  });

  final AdminCustomerEntry customer;
  final int initialTab;
  final ValueChanged<AdminCustomerEntry> onCustomerUpdated;
  final ValueChanged<String> onVehicleAdded;
  final Future<AdminCustomerEntry> Function(
    String customerId,
    Map<String, dynamic> payload,
  )? onEditCustomerOverride;
  final Future<void> Function(
    String customerId,
    Map<String, dynamic> payload,
  )? onAddVehicleOverride;

  @override
  State<AdminEditCustomerSheet> createState() => _AdminEditCustomerSheetState();
}

class _AdminEditCustomerSheetState extends State<AdminEditCustomerSheet> {
  final _profileFormKey = GlobalKey<FormState>();
  final _vehicleFormKey = GlobalKey<FormState>();

  late int _activeTab;
  bool _isSubmitting = false;
  String? _submitError;

  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _emailController;
  late final TextEditingController _companyNameController;
  late String _customerType;

  final _plateController = TextEditingController();
  final _makeController = TextEditingController();
  final _modelController = TextEditingController();
  final _yearController = TextEditingController(
    text: DateTime.now().year.toString(),
  );
  final _engineTypeController = TextEditingController();
  final _vinController = TextEditingController();
  final _mileageController = TextEditingController(text: '0');
  final _colorController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _nameController = TextEditingController(text: widget.customer.fullName);
    final rawPhone = widget.customer.phoneNumber;
    _phoneController = TextEditingController(
      text: rawPhone == '-' ? '' : rawPhone,
    );
    final rawEmail = widget.customer.email;
    _emailController = TextEditingController(
      text: (rawEmail == '-' || rawEmail == 'Walk-in Guest') ? '' : rawEmail,
    );
    _customerType = widget.customer.accountTier == 'company'
        ? 'company'
        : 'individual';
    _companyNameController = TextEditingController(
      text: widget.customer.companyName ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _companyNameController.dispose();
    _plateController.dispose();
    _makeController.dispose();
    _modelController.dispose();
    _yearController.dispose();
    _engineTypeController.dispose();
    _vinController.dispose();
    _mileageController.dispose();
    _colorController.dispose();
    super.dispose();
  }

  Future<void> _submitCustomerUpdate() async {
    if (!(_profileFormKey.currentState?.validate() ?? false) || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final fullName = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final compName = _customerType == 'company'
        ? _companyNameController.text.trim()
        : null;

    final payload = <String, dynamic>{
      'full_name': fullName,
      'phone_number': phone.isNotEmpty ? phone : null,
      'email': email.isNotEmpty ? email : null,
      'customer_type': _customerType,
      'company_name':
          (compName != null && compName.isNotEmpty) ? compName : null,
      'updated_at': DateTime.now().toIso8601String(),
    };

    try {
      if (widget.onEditCustomerOverride != null) {
        final updated = await widget.onEditCustomerOverride!(
          widget.customer.id,
          payload,
        );
        widget.onCustomerUpdated(updated);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      await Supabase.instance.client
          .from('customers')
          .update(payload)
          .eq('id', widget.customer.id);

      final updated = AdminCustomerEntry(
        id: widget.customer.id,
        fullName: fullName,
        phoneNumber: phone.isNotEmpty ? phone : '-',
        email: email.isNotEmpty
            ? email
            : (widget.customer.customerType == CustomerType.guest
                ? 'Walk-in Guest'
                : '-'),
        customerType: widget.customer.customerType,
        accountTier: _customerType,
        companyName:
            (compName != null && compName.isNotEmpty) ? compName : null,
        vehicles: widget.customer.vehicles,
        totalVisits: widget.customer.totalVisits,
        lastVisitDate: widget.customer.lastVisitDate,
      );

      widget.onCustomerUpdated(updated);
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

  Future<void> _submitAddVehicle() async {
    if (!(_vehicleFormKey.currentState?.validate() ?? false) || _isSubmitting) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final plate = _plateController.text.trim().toUpperCase();
    final make = _makeController.text.trim();
    final model = _modelController.text.trim();
    final year = int.tryParse(_yearController.text.trim()) ?? DateTime.now().year;
    final engineType = _engineTypeController.text.trim();
    final vin = _vinController.text.trim().toUpperCase();
    final mileage = int.tryParse(_mileageController.text.trim()) ?? 0;
    final color = _colorController.text.trim();

    final payload = <String, dynamic>{
      'customer_id': widget.customer.id,
      'license_plate': plate,
      'make': make,
      'model': model,
      'year': year,
      'engine_type': engineType.isNotEmpty ? engineType : null,
      'vin': vin.isNotEmpty ? vin : null,
      'mileage': mileage,
      'color': color.isNotEmpty ? color : null,
    };

    try {
      if (widget.onAddVehicleOverride != null) {
        await widget.onAddVehicleOverride!(widget.customer.id, payload);
        widget.onVehicleAdded(plate);
        if (mounted) Navigator.of(context).pop();
        return;
      }

      await Supabase.instance.client.from('vehicles').insert(payload);

      widget.onVehicleAdded(plate);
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
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;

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
                    _activeTab == 0
                        ? 'EDIT CUSTOMER RECORD'
                        : 'ADD VEHICLE TO CUSTOMER',
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed:
                      _isSubmitting ? null : () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Client: ${widget.customer.fullName}',
              style: AppTypography.bodySmall(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 14),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(
                  value: 0,
                  label: Text('Customer Details'),
                  icon: Icon(Icons.person_outline),
                ),
                ButtonSegment(
                  value: 1,
                  label: Text('Add Vehicle'),
                  icon: Icon(Icons.directions_car_outlined),
                ),
              ],
              selected: {_activeTab},
              onSelectionChanged: _isSubmitting
                  ? null
                  : (selection) {
                      setState(() {
                        _activeTab = selection.first;
                        _submitError = null;
                      });
                    },
            ),
            const SizedBox(height: 16),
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
            if (_activeTab == 0)
              _buildEditProfileForm()
            else
              _buildAddVehicleForm(),
          ],
        ),
      ),
    );
  }

  Widget _buildEditProfileForm() {
    return Form(
      key: _profileFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('edit-customer-type-individual'),
                label: const Text('Individual Account'),
                selected: _customerType == 'individual',
                onSelected: (_) =>
                    setState(() => _customerType = 'individual'),
              ),
              ChoiceChip(
                key: const Key('edit-customer-type-company'),
                label: const Text('Company / Fleet'),
                selected: _customerType == 'company',
                onSelected: (_) => setState(() => _customerType = 'company'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_customerType == 'company') ...[
            TextFormField(
              key: const Key('edit-customer-company-input'),
              controller: _companyNameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Company / Fleet Name',
                prefixIcon: Icon(Icons.business_outlined, size: 20),
              ),
              validator: (val) => (_customerType == 'company' &&
                      (val == null || val.trim().isEmpty))
                  ? 'Company name is required'
                  : null,
            ),
            const SizedBox(height: 14),
          ],
          TextFormField(
            key: const Key('edit-customer-name-input'),
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Full Name',
              prefixIcon: Icon(Icons.person_outline, size: 20),
            ),
            validator: (val) => (val == null || val.trim().isEmpty)
                ? 'Full name is required'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('edit-customer-phone-input'),
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Phone Number',
              hintText: '+6281234567890',
              prefixIcon: Icon(Icons.phone_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('edit-customer-email-input'),
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              hintText: 'client@domain.com',
              prefixIcon: Icon(Icons.email_outlined, size: 20),
            ),
            validator: (val) {
              if (val != null && val.trim().isNotEmpty && !val.contains('@')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            key: const Key('submit-edit-customer-button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _isSubmitting ? null : _submitCustomerUpdate,
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('SAVE CUSTOMER CHANGES'),
          ),
        ],
      ),
    );
  }

  Widget _buildAddVehicleForm() {
    return Form(
      key: _vehicleFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            key: const Key('add-vehicle-plate-input'),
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
              labelText: 'License Plate *',
              hintText: 'B 1234 XYZ',
              prefixIcon: Icon(Icons.directions_car_outlined, size: 20),
            ),
            validator: (val) => (val == null || val.trim().isEmpty)
                ? 'License plate is required'
                : null,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('add-vehicle-make-input'),
                  controller: _makeController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Make *',
                    hintText: 'Toyota',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Required'
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('add-vehicle-model-input'),
                  controller: _modelController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Model *',
                    hintText: 'GR Yaris',
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Required'
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  key: const Key('add-vehicle-year-input'),
                  controller: _yearController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Year *',
                    hintText: '2024',
                  ),
                  validator: (val) {
                    final parsed = int.tryParse(val?.trim() ?? '');
                    if (parsed == null ||
                        parsed < 1900 ||
                        parsed > DateTime.now().year + 1) {
                      return 'Valid year';
                    }
                    return null;
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('add-vehicle-mileage-input'),
                  controller: _mileageController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Mileage (KM)',
                    hintText: '12500',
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
                  key: const Key('add-vehicle-engine-input'),
                  controller: _engineTypeController,
                  decoration: const InputDecoration(
                    labelText: 'Engine Type',
                    hintText: '1.6L Turbo',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  key: const Key('add-vehicle-color-input'),
                  controller: _colorController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Color',
                    hintText: 'Pearl White',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('add-vehicle-vin-input'),
            controller: _vinController,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'VIN / Chassis Number (Optional)',
              hintText: 'JTD...',
              prefixIcon: Icon(Icons.qr_code_2, size: 20),
            ),
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            key: const Key('submit-add-vehicle-button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.accentRed,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _isSubmitting ? null : _submitAddVehicle,
            child: _isSubmitting
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : const Text('SAVE VEHICLE TO CUSTOMER'),
          ),
        ],
      ),
    );
  }
}
