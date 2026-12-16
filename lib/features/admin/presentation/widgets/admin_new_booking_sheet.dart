import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';

/// Bottom sheet allowing admins to schedule a new appointment for an existing customer.
class AdminNewBookingSheet extends StatefulWidget {
  const AdminNewBookingSheet({
    super.key,
    required this.bookingRepository,
    required this.onBookingCreated,
  });

  final BookingRepository bookingRepository;
  final ValueChanged<BookingModel> onBookingCreated;

  @override
  State<AdminNewBookingSheet> createState() => _AdminNewBookingSheetState();
}

class _AdminNewBookingSheetState extends State<AdminNewBookingSheet> {
  final _formKey = GlobalKey<FormState>();

  bool _isLoadingCustomers = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<Map<String, dynamic>> _customers = [];
  String? _selectedCustomerId;
  List<Map<String, dynamic>> _customerVehicles = [];
  String? _selectedVehicleId;

  String _selectedServiceType = _serviceTypes.first;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedTimeSlot = _timeSlots.first;
  BookingStatus _initialStatus = BookingStatus.confirmed;

  final _customerNotesController = TextEditingController();
  final _adminNotesController = TextEditingController();

  static const List<String> _serviceTypes = [
    'Periodic Service',
    'Brake Service',
    'Engine Diagnostics',
    'General Repair',
  ];

  static const List<String> _timeSlots = [
    '08:00 - 10:00',
    '10:00 - 12:00',
    '13:00 - 15:00',
    '15:00 - 17:00',
  ];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _customerNotesController.dispose();
    _adminNotesController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    setState(() {
      _isLoadingCustomers = true;
      _errorMessage = null;
    });

    try {
      final loaded = await widget.bookingRepository.fetchCustomersWithVehicles();
      if (!mounted) return;
      setState(() {
        _customers = loaded;
        if (loaded.isNotEmpty) {
          _onCustomerChanged(loaded.first['id'] as String?);
        }
        _isLoadingCustomers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceAll('Exception: ', '');
        _isLoadingCustomers = false;
      });
    }
  }

  void _onCustomerChanged(String? customerId) {
    _selectedCustomerId = customerId;
    final matched = _customers.where((c) => c['id'] == customerId).firstOrNull;
    final rawVehicles = (matched?['vehicles'] as List? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    _customerVehicles = rawVehicles;
    _selectedVehicleId =
        rawVehicles.isNotEmpty ? rawVehicles.first['id'] as String? : null;
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final minDate = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(minDate) ? minDate : _selectedDate,
      firstDate: minDate,
      lastDate: minDate.add(const Duration(days: 90)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false) || _isSubmitting) return;
    if (_selectedCustomerId == null || _selectedVehicleId == null) {
      setState(() {
        _errorMessage =
            'Select an existing customer and a registered vehicle before saving.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final formattedDate =
        '${_selectedDate.year.toString().padLeft(4, '0')}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';

    final custNotes = _customerNotesController.text.trim();
    final adminNotes = _adminNotesController.text.trim();

    try {
      final created = await widget.bookingRepository.createBooking({
        'customer_id': _selectedCustomerId,
        'vehicle_id': _selectedVehicleId,
        'booking_date': formattedDate,
        'time_slot': _selectedTimeSlot,
        'service_type': _selectedServiceType,
        'customer_notes': custNotes.isNotEmpty ? custNotes : null,
        'admin_notes': adminNotes.isNotEmpty ? adminNotes : null,
        'status': _initialStatus.toDbString(),
      });

      if (mounted) {
        Navigator.of(context).pop();
        widget.onBookingCreated(created);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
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
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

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
                      'SCHEDULE NEW BOOKING',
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
                'Create a confirmed or pending workshop appointment for an existing customer.',
                style: AppTypography.bodySmall(color: mutedColor),
              ),
              const SizedBox(height: 16),
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(
                      color: AppColors.danger.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: AppColors.danger,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: AppTypography.bodySmall(color: AppColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (_isLoadingCustomers)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.accentRed),
                  ),
                )
              else if (_customers.isEmpty)
                PitCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No existing customers found in the registry.',
                        style: AppTypography.bodyMedium(color: textColor),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _loadCustomers,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('RETRY'),
                      ),
                    ],
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  key: const Key('admin-new-booking-customer-dropdown'),
                  isExpanded: true,
                  initialValue: _selectedCustomerId,
                  decoration: const InputDecoration(
                    labelText: 'Select Customer *',
                    prefixIcon: Icon(Icons.person_search),
                  ),
                  items: _customers.map((c) {
                    final id = c['id'] as String;
                    final name = (c['full_name'] as String?) ?? 'Customer';
                    final phone = (c['phone_number'] as String?) ?? '';
                    final company = (c['company_name'] as String?) ?? '';
                    final suffix = [
                      if (company.isNotEmpty) company,
                      if (phone.isNotEmpty) phone,
                    ].join(', ');
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(
                        suffix.isNotEmpty ? '$name ($suffix)' : name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _onCustomerChanged(val));
                    }
                  },
                  validator: (val) =>
                      val == null ? 'Please select a customer' : null,
                ),
                const SizedBox(height: 12),
                if (_customerVehicles.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.12),
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      'Selected customer has no registered vehicles. Add a vehicle in Customer Registry or use Walk-in Intake.',
                      style: AppTypography.bodySmall(color: AppColors.warning),
                    ),
                  )
                else
                  KeyedSubtree(
                    key: ValueKey(_selectedCustomerId ?? 'none'),
                    child: DropdownButtonFormField<String>(
                      key: const Key('admin-new-booking-vehicle-dropdown'),
                      isExpanded: true,
                      initialValue: _selectedVehicleId,
                      decoration: const InputDecoration(
                        labelText: 'Select Vehicle *',
                        prefixIcon: Icon(Icons.directions_car),
                      ),
                      items: _customerVehicles.map((v) {
                        final id = v['id'] as String;
                        final plate = (v['license_plate'] as String?) ?? '';
                        final make = (v['make'] as String?) ?? '';
                        final model = (v['model'] as String?) ?? '';
                        final year = v['year'];
                        return DropdownMenuItem<String>(
                          value: id,
                          child: Text(
                            '$make $model${year != null ? ' ($year)' : ''} [$plate]',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() => _selectedVehicleId = val);
                      },
                      validator: (val) =>
                          val == null ? 'Please select a vehicle' : null,
                    ),
                  ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const Key('admin-new-booking-service-dropdown'),
                  isExpanded: true,
                  initialValue: _selectedServiceType,
                  decoration: const InputDecoration(
                    labelText: 'Service Type *',
                    prefixIcon: Icon(Icons.build_circle_outlined),
                  ),
                  items: _serviceTypes
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedServiceType = val);
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('admin-new-booking-date-btn'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(
                    'Booking Date: ${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'TIME SLOT',
                  style: AppTypography.labelSmall(
                    color: mutedColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _timeSlots.map((slot) {
                    final selected = _selectedTimeSlot == slot;
                    return ChoiceChip(
                      key: Key('admin-booking-slot-$slot'),
                      label: Text(slot),
                      selected: selected,
                      onSelected: (val) {
                        if (val) setState(() => _selectedTimeSlot = slot);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                Text(
                  'INITIAL BOOKING STATUS',
                  style: AppTypography.labelSmall(
                    color: mutedColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<BookingStatus>(
                  segments: const [
                    ButtonSegment(
                      value: BookingStatus.confirmed,
                      label: Text('Confirmed'),
                      icon: Icon(Icons.check_circle_outline),
                    ),
                    ButtonSegment(
                      value: BookingStatus.pending,
                      label: Text('Pending Review'),
                      icon: Icon(Icons.hourglass_top),
                    ),
                  ],
                  selected: {_initialStatus},
                  onSelectionChanged: (selection) {
                    setState(() => _initialStatus = selection.first);
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  key: const Key('admin-new-booking-customer-notes'),
                  controller: _customerNotesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Customer Notes / Complaint',
                    hintText: 'e.g. Periodic 20,000 KM service and brake check',
                    prefixIcon: Icon(Icons.notes),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('admin-new-booking-admin-notes'),
                  controller: _adminNotesController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Admin / Dispatch Notes (Optional)',
                    hintText: 'e.g. Scheduled via phone call with client',
                    prefixIcon: Icon(Icons.admin_panel_settings_outlined),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton.icon(
                  key: const Key('submit-admin-new-booking-button'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentRed,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: (_isSubmitting || _customerVehicles.isEmpty)
                      ? null
                      : _submit,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Icon(Icons.check, size: 18),
                  label: Text(
                    _isSubmitting ? 'SAVING BOOKING...' : 'CREATE BOOKING',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
