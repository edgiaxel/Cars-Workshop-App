import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/core/utils/currency_formatter.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/service_orders/data/models/service_order_model.dart';
import 'package:pitmate/features/service_orders/data/repositories/service_order_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _IntakeScopeTab {
  focused,
  packages,
  full,
  custom,
}

class _CustomCheckDraft {
  _CustomCheckDraft({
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

class CustomerLookupItem {
  const CustomerLookupItem({
    required this.id,
    required this.fullName,
    required this.phoneNumber,
    this.vehicles = const [],
  });

  final String id;
  final String fullName;
  final String phoneNumber;
  final List<VehicleLookupItem> vehicles;
}

class VehicleLookupItem {
  const VehicleLookupItem({
    required this.id,
    required this.licensePlate,
    required this.make,
    required this.model,
    required this.year,
    this.mileage = 0,
  });

  final String id;
  final String licensePlate;
  final String make;
  final String model;
  final int year;
  final int mileage;

  String get displayName => '$make $model ($year) [$licensePlate]';
}

class _UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    return TextEditingValue(
      text: newValue.text.toUpperCase(),
      selection: newValue.selection,
    );
  }
}

/// Customer & Vehicle Intake Modal Sheet (UI-A06) backed by live Supabase queries and RPCs.
class CustomerIntakeModal extends StatefulWidget {
  const CustomerIntakeModal({
    super.key,
    this.booking,
    this.initialCustomerId,
    this.initialVehicleId,
    this.initialTemplateId,
    this.onIntakeCompleted,
    this.serviceOrderRepository,
    this.templateRepository,
    this.initialCustomers,
    this.initialMechanics,
  });

  final BookingModel? booking;
  final String? initialCustomerId;
  final String? initialVehicleId;
  final String? initialTemplateId;
  final ValueChanged<ServiceOrderModel>? onIntakeCompleted;
  final ServiceOrderRepository? serviceOrderRepository;
  final IServiceTemplateRepository? templateRepository;
  final List<CustomerLookupItem>? initialCustomers;
  final List<Map<String, dynamic>>? initialMechanics;

  @override
  State<CustomerIntakeModal> createState() => _CustomerIntakeModalState();
}

class _CustomerIntakeModalState extends State<CustomerIntakeModal> {
  static const Color _lightMutedText = Color(0xFF535961);
  static const Color _lightWarningText = Color(0xFF9A6210);

  final _formKey = GlobalKey<FormState>();
  late final ServiceOrderRepository _repo;
  IServiceTemplateRepository? _templateRepo;
  bool _didInitTemplates = false;

  int _clientMode = 0;
  bool _isLoadingLookups = false;
  bool _isLoadingTemplates = false;
  String? _templatesError;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<ServiceTemplateModel> _templates = [];
  _IntakeScopeTab _scopeTab = _IntakeScopeTab.focused;
  String? _selectedTemplateId;
  bool _isCustomizingSelected = false;
  final List<_CustomCheckDraft> _customCheckRows = [];

  List<CustomerLookupItem> _customers = [];
  String? _selectedCustomerId;
  List<VehicleLookupItem> _customerVehicles = [];
  String? _selectedVehicleId;

  List<Map<String, dynamic>> _mechanics = [];
  String? _selectedMechanicId;

  final _guestNameController = TextEditingController();
  final _guestPhoneController = TextEditingController();
  final _guestPlateController = TextEditingController();
  final _guestMakeController = TextEditingController();
  final _guestModelController = TextEditingController();
  final _guestYearController = TextEditingController();

  final _odometerController = TextEditingController();
  final _complaintController = TextEditingController();
  final _initialNotesController = TextEditingController();
  String _selectedFuelLevel = '1/2';
  List<String> _bayOptions = ['Unassigned'];
  String _selectedBay = 'Unassigned';

  static const List<String> _fuelLevels = ['1/4', '1/2', '3/4', 'Full'];

  bool get _isUnconfirmedBooking =>
      widget.booking != null && widget.booking!.status != BookingStatus.confirmed;

  @override
  void initState() {
    super.initState();
    _repo = widget.serviceOrderRepository ?? ServiceOrderRepository();
    if (widget.initialMechanics != null) {
      _mechanics = List<Map<String, dynamic>>.from(widget.initialMechanics!);
    }

    if (widget.booking != null) {
      _complaintController.text =
          widget.booking!.customerNotes ?? widget.booking!.serviceType;
      _selectedCustomerId = widget.booking!.customerId;
      _selectedVehicleId = widget.booking!.vehicleId;
    } else {
      _selectedCustomerId = widget.initialCustomerId;
      _selectedVehicleId = widget.initialVehicleId;
    }
    _selectedTemplateId =
        widget.initialTemplateId ?? widget.booking?.serviceTemplateId;

    if (widget.initialCustomers != null) {
      _customers = List.from(widget.initialCustomers!);
      _syncCustomerSelection();
    } else {
      _loadLookupData();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitTemplates) {
      _didInitTemplates = true;
      _templateRepo = widget.templateRepository ?? _resolveTemplateRepository();
      _loadTemplates();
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

  Future<void> _loadTemplates() async {
    final repo = _templateRepo;
    if (repo == null) return;

    if (widget.templateRepository == null && _tryGetClient() == null) {
      if (mounted) {
        setState(() {
          _isLoadingTemplates = false;
          _templatesError = null;
        });
      }
      return;
    }

    setState(() {
      _isLoadingTemplates = true;
      _templatesError = null;
    });

    final res = await repo.fetchTemplates(activeOnly: true);
    if (!mounted) return;

    res.when(
      success: (loaded) {
        setState(() {
          _templates = loaded;
          _isLoadingTemplates = false;
          _templatesError = null;
          _applyInitialTemplateSelection();
        });
      },
      failure: (err) {
        setState(() {
          _isLoadingTemplates = false;
          _templatesError = err.message;
        });
      },
    );
  }

  void _applyInitialTemplateSelection() {
    final targetId =
        _selectedTemplateId ?? widget.initialTemplateId ?? widget.booking?.serviceTemplateId;
    if (targetId == null || targetId.isEmpty) return;

    final match = _templates.where((t) => t.id == targetId).firstOrNull;
    if (match == null) return;

    _selectedTemplateId = match.id;
    _isCustomizingSelected = false;
    if (match.isFullInspection) {
      _scopeTab = _IntakeScopeTab.full;
    } else if (match.isPackage) {
      _scopeTab = _IntakeScopeTab.packages;
    } else {
      _scopeTab = _IntakeScopeTab.focused;
    }
  }

  void _clearCustomRows() {
    for (final row in _customCheckRows) {
      row.dispose();
    }
    _customCheckRows.clear();
  }

  void _seedCustomRows(List<InspectionCheckItem> items) {
    _clearCustomRows();
    if (items.isEmpty) {
      _customCheckRows.add(
        _CustomCheckDraft(category: 'General', itemName: ''),
      );
    } else {
      for (final item in items) {
        _customCheckRows.add(
          _CustomCheckDraft(
            category: item.category,
            itemName: item.itemName,
            required: item.required,
          ),
        );
      }
    }
  }

  ServiceTemplateModel? get _selectedTemplate {
    if (_selectedTemplateId == null) return null;
    return _templates.where((t) => t.id == _selectedTemplateId).firstOrNull;
  }

  ServiceTemplateModel? get _fullInspectionTemplate =>
      _templates.where((t) => t.isFullInspection).firstOrNull;

  List<ServiceTemplateModel> get _focusedTemplates =>
      _templates.where((t) => !t.isPackage && !t.isFullInspection).toList();

  List<ServiceTemplateModel> get _packageTemplates =>
      _templates.where((t) => t.isPackage).toList();

  List<InspectionCheckItem> get _validCustomChecks => _customCheckRows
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

  void _syncCustomerSelection() {
    if (_customers.isEmpty) {
      _customerVehicles = [];
      _selectedVehicleId = null;
      return;
    }
    _selectedCustomerId ??= _customers.first.id;
    final match = _customers.where((c) => c.id == _selectedCustomerId).firstOrNull ??
        _customers.first;
    _selectedCustomerId = match.id;
    _customerVehicles = match.vehicles;
    if (_selectedVehicleId == null ||
        !_customerVehicles.any((v) => v.id == _selectedVehicleId)) {
      _selectedVehicleId = _customerVehicles.firstOrNull?.id;
    }
    final selectedVeh =
        _customerVehicles.where((v) => v.id == _selectedVehicleId).firstOrNull;
    if (selectedVeh != null && selectedVeh.mileage > 0) {
      _odometerController.text = selectedVeh.mileage.toString();
    }
  }

  @override
  void dispose() {
    _guestNameController.dispose();
    _guestPhoneController.dispose();
    _guestPlateController.dispose();
    _guestMakeController.dispose();
    _guestModelController.dispose();
    _guestYearController.dispose();
    _odometerController.dispose();
    _complaintController.dispose();
    _initialNotesController.dispose();
    _clearCustomRows();
    super.dispose();
  }

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _loadMechanicsSafely(
    SupabaseClient client,
  ) async {
    try {
      final mechRes = await client
          .from('profiles')
          .select('id, full_name, phone_number')
          .eq('role', 'mechanic')
          .order('full_name', ascending: true);
      return List<Map<String, dynamic>>.from(mechRes as List);
    } catch (_) {
      return List<Map<String, dynamic>>.from(_mechanics);
    }
  }

  Future<void> _loadLookupData() async {
    final client = _tryGetClient();
    if (client == null) {
      if (mounted) setState(() => _isLoadingLookups = false);
      return;
    }

    setState(() {
      _isLoadingLookups = true;
      _errorMessage = null;
    });

    try {
      final baysRes = await client
          .from('workshop_bays')
          .select('name, bay_number, status')
          .order('bay_number', ascending: true);

      final availableBays = (baysRes as List)
          .where((row) => (row['status'] as String? ?? 'available') == 'available')
          .map((row) => (row['name'] as String?) ?? 'Bay ${row['bay_number']}')
          .toList();

      final loadedMechanics = await _loadMechanicsSafely(client);

      if (widget.booking != null) {
        final vehRow = await client
            .from('vehicles')
            .select('mileage')
            .eq('id', widget.booking!.vehicleId)
            .maybeSingle();
        final currentKm = (vehRow?['mileage'] as int?) ?? 0;

        if (mounted) {
          setState(() {
            _mechanics = loadedMechanics;
            if (_selectedMechanicId != null &&
                !_mechanics.any((m) => m['id'] == _selectedMechanicId)) {
              _selectedMechanicId = null;
            }
            _bayOptions = ['Unassigned', ...availableBays];
            _selectedBay =
                availableBays.isNotEmpty ? availableBays.first : 'Unassigned';
            if (currentKm > 0 && _odometerController.text.isEmpty) {
              _odometerController.text = currentKm.toString();
            }
            _isLoadingLookups = false;
          });
        }
        return;
      }

      final customerData = await client
          .from('customers')
          .select(
            'id, full_name, phone_number, vehicles(id, license_plate, make, model, year, mileage)',
          )
          .order('full_name');

      final loaded = (customerData as List).map((row) {
        final vList = (row['vehicles'] as List? ?? []).map((v) {
          return VehicleLookupItem(
            id: v['id'] as String,
            licensePlate: (v['license_plate'] as String?) ?? '',
            make: (v['make'] as String?) ?? 'Vehicle',
            model: (v['model'] as String?) ?? '',
            year: (v['year'] as int?) ?? DateTime.now().year,
            mileage: (v['mileage'] as int?) ?? 0,
          );
        }).toList();

        return CustomerLookupItem(
          id: row['id'] as String,
          fullName: (row['full_name'] as String?) ?? 'Customer',
          phoneNumber: (row['phone_number'] as String?) ?? '',
          vehicles: vList,
        );
      }).toList();

      if (mounted) {
        setState(() {
          _customers = loaded;
          _mechanics = loadedMechanics;
          if (_selectedMechanicId != null &&
              !_mechanics.any((m) => m['id'] == _selectedMechanicId)) {
            _selectedMechanicId = null;
          }
          _bayOptions = ['Unassigned', ...availableBays];
          _selectedBay =
              availableBays.isNotEmpty ? availableBays.first : 'Unassigned';
          _syncCustomerSelection();
          _isLoadingLookups = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoadingLookups = false;
        });
      }
    }
  }

  void _onCustomerSelected(String? customerId) {
    if (customerId == null) return;
    setState(() {
      _selectedCustomerId = customerId;
      final match = _customers.where((c) => c.id == customerId).firstOrNull;
      _customerVehicles = match?.vehicles ?? [];
      _selectedVehicleId = _customerVehicles.firstOrNull?.id;
      if (_customerVehicles.isNotEmpty && _customerVehicles.first.mileage > 0) {
        _odometerController.text = _customerVehicles.first.mileage.toString();
      } else {
        _odometerController.clear();
      }
    });
  }

  Future<void> _submitIntake() async {
    if (_isUnconfirmedBooking) {
      setState(() {
        _errorMessage =
            'Verify booking before check-in. Only confirmed bookings can proceed to intake.';
      });
      return;
    }
    if (!_formKey.currentState!.validate() || _isSubmitting) return;

    final isBooking = widget.booking != null;
    if (!isBooking && _clientMode == 0 &&
        (_selectedCustomerId == null || _selectedVehicleId == null)) {
      setState(() {
        _errorMessage = 'Please select both a registered customer and a vehicle.';
      });
      return;
    }

    final usingCustomChecklist =
        _scopeTab == _IntakeScopeTab.custom || _isCustomizingSelected;
    final customItems = _validCustomChecks;
    if (usingCustomChecklist && customItems.isEmpty) {
      setState(() {
        _errorMessage =
            'Add at least one custom check item or select a template.';
      });
      return;
    }

    final selectedTpl = _selectedTemplate;
    String? resolvedTemplateId;
    String resolvedWorkflowMode = 'scoped';
    List<Map<String, dynamic>>? resolvedCustomChecklist;

    if (usingCustomChecklist) {
      resolvedTemplateId =
          _scopeTab == _IntakeScopeTab.custom ? null : selectedTpl?.id;
      resolvedWorkflowMode = 'custom';
      resolvedCustomChecklist = customItems.map((e) => e.toJson()).toList();
    } else if (_scopeTab == _IntakeScopeTab.full) {
      final fullTpl = (selectedTpl != null && selectedTpl.isFullInspection)
          ? selectedTpl
          : _fullInspectionTemplate;
      resolvedTemplateId = fullTpl?.id ?? _selectedTemplateId;
      resolvedWorkflowMode = 'full';
    } else {
      resolvedTemplateId =
          selectedTpl?.id ?? _selectedTemplateId ?? widget.booking?.serviceTemplateId;
      resolvedWorkflowMode =
          (selectedTpl?.isFullInspection ?? false) ? 'full' : 'scoped';
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final odometer = int.tryParse(_odometerController.text.trim()) ?? 0;
    final complaint = _complaintController.text.trim();
    final notes = _initialNotesController.text.trim();

    String finalCustomerId = _selectedCustomerId ?? '';
    String finalVehicleId = _selectedVehicleId ?? '';

    try {
      if (!isBooking && _clientMode == 1) {
        final client = Supabase.instance.client;
        final guestName = _guestNameController.text.trim();
        final guestPhone = _guestPhoneController.text.trim();
        final guestPlate = _guestPlateController.text.trim().toUpperCase();

        final custInsert = await client
            .from('customers')
            .insert({
              'full_name': guestName,
              'phone_number': guestPhone,
              'is_guest': true,
              'customer_type': 'individual',
            })
            .select()
            .single();

        finalCustomerId = custInsert['id'] as String;

        final vehicleInsert = await client
            .from('vehicles')
            .insert({
              'customer_id': finalCustomerId,
              'license_plate': guestPlate,
              'make': _guestMakeController.text.trim(),
              'model': _guestModelController.text.trim(),
              'year': int.tryParse(_guestYearController.text.trim()) ??
                  DateTime.now().year,
              'mileage': odometer,
              'notes': 'Intake Walk-in Guest Vehicle',
            })
            .select()
            .single();

        finalVehicleId = vehicleInsert['id'] as String;
      }

      final serviceOrder = await _repo.createIntake(
        customerId: finalCustomerId,
        vehicleId: finalVehicleId,
        odometer: odometer,
        customerComplaint: complaint,
        intakeType: isBooking ? 'booking' : 'walk_in',
        bookingId: widget.booking?.id,
        fuelLevel: _selectedFuelLevel,
        initialNotes: notes.isNotEmpty ? notes : null,
        assignedBay: _selectedBay,
        mechanicId: _selectedMechanicId,
        serviceTemplateId: resolvedTemplateId,
        workflowMode: resolvedWorkflowMode,
        customChecklist: resolvedCustomChecklist,
      );

      if (mounted) {
        widget.onIntakeCompleted?.call(serviceOrder);
        _showSuccessDialog(serviceOrder);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSuccessDialog(ServiceOrderModel serviceOrder) {
    final selectedMechName = _mechanics
        .where((m) => m['id'] == _selectedMechanicId)
        .map((m) => m['full_name'] as String?)
        .firstOrNull;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 28),
            SizedBox(width: 8),
            Expanded(child: Text('Intake Registered')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Service Order successfully created and inspection session spawned.',
              style: AppTypography.bodyMedium(),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceElevatedLight,
                borderRadius: AppSpacing.roundedMedium,
                border: Border.all(color: AppColors.accentRed, width: 1.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SERVICE ORDER NUMBER',
                          style: AppTypography.telemetrySmall(
                            color: AppColors.textSecondaryLight,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          serviceOrder.orderNumber,
                          key: const Key('service-order-number-display'),
                          style: AppTypography.headlineSmall(
                            color: AppColors.racingRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusBadge.inProgress('INSPECTION QUEUED'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Assigned: ${serviceOrder.assignedBay ?? _selectedBay}\n'
              'Odometer: ${serviceOrder.odometer} KM\n'
              'Fuel: $_selectedFuelLevel\n'
              'Inspection Mechanic: ${selectedMechName ?? "Unassigned (Claim on Floor)"}',
              style: AppTypography.telemetrySmall(),
            ),
          ],
        ),
        actions: [
          ElevatedButton(
            key: const Key('dismiss-intake-dialog-btn'),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              Navigator.of(context).pop();
            },
            child: const Text('PROCEED TO DISPATCH'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final isBooking = widget.booking != null;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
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
                  margin: const EdgeInsets.only(bottom: 12),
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
                    child: Row(
                      children: [
                        Icon(
                          isBooking ? Icons.assignment_turned_in : Icons.sensor_door,
                          color: AppColors.accentRed,
                          size: 24,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isBooking
                                ? 'BOOKING INTAKE CHECK-IN'
                                : 'WORKSHOP VEHICLE INTAKE',
                            style: AppTypography.headlineSmall(color: textColor),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.12),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: AppTypography.bodySmall(color: AppColors.danger),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              if (isBooking) ...[
                if (_isUnconfirmedBooking) ...[
                  Container(
                    key: const Key('intake-booking-unverified-banner'),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.14),
                      borderRadius: AppSpacing.roundedSmall,
                      border: Border.all(
                        color: AppColors.warning.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.lock_outline,
                          size: 18,
                          color: AppColors.warning,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Verify booking before check-in. Only confirmed bookings can proceed to intake.',
                            style: AppTypography.bodySmall(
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
                  const SizedBox(height: 12),
                ],
                PitCard(
                  accentBorderLeft:
                      _isUnconfirmedBooking ? AppColors.warning : AppColors.info,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            _isUnconfirmedBooking
                                ? 'UNVERIFIED BOOKING (${widget.booking!.status.label.toUpperCase()})'
                                : 'CONFIRMED APPOINTMENT',
                            style: AppTypography.telemetrySmall(
                              color: _isUnconfirmedBooking
                                  ? AppColors.warning
                                  : AppColors.info,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          StatusBadge.info(widget.booking!.serviceType.toUpperCase()),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Client: ${widget.booking!.customerName ?? "Registered Customer"} (${widget.booking!.customerPhone ?? "-"})',
                        style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Vehicle: ${widget.booking!.vehicleDescription}',
                        style: AppTypography.bodySmall(
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Scheduled: ${widget.booking!.bookingDate.year}-${widget.booking!.bookingDate.month.toString().padLeft(2, '0')}-${widget.booking!.bookingDate.day.toString().padLeft(2, '0')} (${widget.booking!.timeSlot})',
                        style: AppTypography.telemetrySmall(color: AppColors.info),
                      ),
                      if (widget.booking!.serviceTemplateName != null &&
                          widget.booking!.serviceTemplateName!.trim().isNotEmpty) ...[
                        const SizedBox(height: 6),
                        StatusBadge.success(
                          'TEMPLATE: ${widget.booking!.serviceTemplateName!.trim()}',
                          icon: Icons.layers_outlined,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('intake-mode-registered'),
                        label: const Center(child: Text('Existing Client')),
                        selected: _clientMode == 0,
                        onSelected: (val) {
                          if (val) setState(() => _clientMode = 0);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        key: const Key('intake-mode-walk-in'),
                        label: const Center(child: Text('Walk-in Guest')),
                        selected: _clientMode == 1,
                        onSelected: (val) {
                          if (val) setState(() => _clientMode = 1);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                if (_clientMode == 0) ...[
                  if (_isLoadingLookups)
                    const Padding(
                      padding: EdgeInsets.all(16.0),
                      child: Center(child: CircularProgressIndicator(color: AppColors.accentRed)),
                    )
                  else ...[
                    DropdownButtonFormField<String>(
                      key: const Key('intake-customer-dropdown'),
                      isExpanded: true,
                      initialValue: _selectedCustomerId,
                      decoration: const InputDecoration(
                        labelText: 'Select Customer',
                        prefixIcon: Icon(Icons.person_search),
                      ),
                      items: _customers.map((c) {
                        return DropdownMenuItem<String>(
                          value: c.id,
                          child: Text('${c.fullName} (${c.phoneNumber})'),
                        );
                      }).toList(),
                      onChanged: _onCustomerSelected,
                      validator: (val) => val == null ? 'Please select a customer' : null,
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const Key('intake-vehicle-dropdown'),
                      isExpanded: true,
                      initialValue: _selectedVehicleId,
                      decoration: const InputDecoration(
                        labelText: 'Select Vehicle',
                        prefixIcon: Icon(Icons.directions_car),
                      ),
                      items: _customerVehicles.map((v) {
                        return DropdownMenuItem<String>(
                          value: v.id,
                          child: Text(v.displayName),
                        );
                      }).toList(),
                      onChanged: (val) {
                        setState(() {
                          _selectedVehicleId = val;
                          final match =
                              _customerVehicles.where((v) => v.id == val).firstOrNull;
                          if (match != null && match.mileage > 0) {
                            _odometerController.text = match.mileage.toString();
                          }
                        });
                      },
                      validator: (val) => val == null
                          ? (_customerVehicles.isEmpty
                              ? 'Customer has no vehicles; switch to Walk-in Guest'
                              : 'Please select a vehicle')
                          : null,
                    ),
                    const SizedBox(height: 16),
                  ],
                ] else ...[
                  TextFormField(
                    key: const Key('guest-name-input'),
                    controller: _guestNameController,
                    decoration: const InputDecoration(
                      labelText: 'Guest Full Name',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'Please enter guest name' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('guest-phone-input'),
                    controller: _guestPhoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Guest Phone Number',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'Please enter contact number' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const Key('guest-plate-input'),
                    controller: _guestPlateController,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9\s]')),
                      _UpperCaseTextFormatter(),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'License Plate (e.g. B 1234 XYZ)',
                      prefixIcon: Icon(Icons.pin),
                    ),
                    validator: (val) =>
                        (val == null || val.trim().isEmpty) ? 'Please enter license plate' : null,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          key: const Key('guest-make-input'),
                          controller: _guestMakeController,
                          decoration: const InputDecoration(
                            labelText: 'Make',
                            hintText: 'Honda',
                          ),
                          validator: (val) =>
                              (val == null || val.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextFormField(
                          key: const Key('guest-model-input'),
                          controller: _guestModelController,
                          decoration: const InputDecoration(
                            labelText: 'Model',
                            hintText: 'Civic RS',
                          ),
                          validator: (val) =>
                              (val == null || val.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 80,
                        child: TextFormField(
                          key: const Key('guest-year-input'),
                          controller: _guestYearController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: const InputDecoration(
                            labelText: 'Year',
                            hintText: '2024',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ],

              _buildTemplateScopeSection(isDark, textColor),
              const SizedBox(height: 16),

              Text(
                'PHYSICAL INTAKE INSPECTION',
                style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),

              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      key: const Key('intake-odometer-input'),
                      controller: _odometerController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Odometer (KM)',
                        hintText: '15000',
                        prefixIcon: Icon(Icons.speed),
                        suffixText: 'KM',
                      ),
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Enter mileage';
                        final num = int.tryParse(val);
                        if (num == null || num <= 0) return 'Invalid KM';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      key: const Key('intake-fuel-dropdown'),
                      isExpanded: true,
                      initialValue: _selectedFuelLevel,
                      decoration: const InputDecoration(
                        labelText: 'Fuel Level',
                        prefixIcon: Icon(Icons.local_gas_station),
                      ),
                      items: _fuelLevels
                          .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _selectedFuelLevel = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              TextFormField(
                key: const Key('intake-complaint-input'),
                controller: _complaintController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Customer Complaint / Symptoms',
                  hintText: 'e.g. Engine shudder at idle, periodic maintenance, brake grinding...',
                  prefixIcon: Icon(Icons.report_problem_outlined),
                ),
                validator: (val) => (val == null || val.trim().isEmpty)
                    ? 'Please record customer complaint'
                    : null,
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String>(
                key: const Key('intake-bay-dropdown'),
                isExpanded: true,
                initialValue: _bayOptions.contains(_selectedBay) ? _selectedBay : _bayOptions.first,
                decoration: const InputDecoration(
                  labelText: 'Assigned Shop Bay',
                  prefixIcon: Icon(Icons.garage),
                ),
                items: _bayOptions
                    .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                    .toList(),
                onChanged: _isUnconfirmedBooking
                    ? null
                    : (val) {
                        if (val != null) setState(() => _selectedBay = val);
                      },
              ),
              const SizedBox(height: 12),

              DropdownButtonFormField<String?>(
                key: const Key('intake-mechanic-dropdown'),
                isExpanded: true,
                initialValue: _mechanics.any((m) => m['id'] == _selectedMechanicId)
                    ? _selectedMechanicId
                    : null,
                decoration: const InputDecoration(
                  labelText: 'ASSIGN INSPECTION MECHANIC',
                  prefixIcon: Icon(Icons.engineering_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Unassigned (Claim on Floor)'),
                  ),
                  ..._mechanics.map((m) {
                    final id = (m['id'] as String?) ?? '';
                    final name = (m['full_name'] as String?) ?? 'Mechanic';
                    return DropdownMenuItem<String?>(
                      value: id,
                      child: Text(name, overflow: TextOverflow.ellipsis),
                    );
                  }),
                ],
                onChanged: _isUnconfirmedBooking
                    ? null
                    : (val) => setState(() => _selectedMechanicId = val),
              ),
              const SizedBox(height: 12),

              TextFormField(
                key: const Key('intake-initial-notes-input'),
                controller: _initialNotesController,
                decoration: const InputDecoration(
                  labelText: 'Initial Notes / Technician Advisory (Optional)',
                  prefixIcon: Icon(Icons.edit_note),
                ),
              ),
              const SizedBox(height: 24),

              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  key: const Key('submit-intake-button'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.racingRed,
                    foregroundColor: Colors.white,
                  ),
                  onPressed:
                      (_isSubmitting || _isUnconfirmedBooking) ? null : _submitIntake,
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle, size: 20),
                  label: Text(
                    _isSubmitting
                        ? 'CREATING SERVICE ORDER...'
                        : (isBooking
                            ? 'CONFIRM CHECK-IN & SPAWN INSPECTION'
                            : 'CREATE SERVICE ORDER'),
                    style: AppTypography.labelLarge(color: Colors.white, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTemplateScopeSection(bool isDark, Color textColor) {
    final mutedColor = isDark ? AppColors.textSecondaryDark : _lightMutedText;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final focused = _focusedTemplates;
    final packages = _packageTemplates;
    final fullTpl = _fullInspectionTemplate;
    final selectedTpl = _selectedTemplate;

    final List<ServiceTemplateModel> visibleOptions;
    if (_scopeTab == _IntakeScopeTab.focused) {
      visibleOptions = focused;
    } else if (_scopeTab == _IntakeScopeTab.packages) {
      visibleOptions = packages;
    } else if (_scopeTab == _IntakeScopeTab.full) {
      visibleOptions = fullTpl != null ? [fullTpl] : const [];
    } else {
      visibleOptions = const [];
    }

    String? summaryLabel;
    if (_scopeTab == _IntakeScopeTab.custom) {
      final count = _validCustomChecks.length;
      summaryLabel = 'Custom Checklist - $count checks';
    } else if (_isCustomizingSelected && selectedTpl != null) {
      final count = _validCustomChecks.length;
      summaryLabel =
          '${selectedTpl.name} (Customized) - $count checks - ${selectedTpl.estimatedDurationMinutes} min';
    } else if (_scopeTab == _IntakeScopeTab.full) {
      final target = (selectedTpl != null && selectedTpl.isFullInspection)
          ? selectedTpl
          : fullTpl;
      if (target != null) {
        summaryLabel =
            '${target.name} - ${target.checkCount} checks - ${target.estimatedDurationMinutes} min';
      } else {
        summaryLabel = 'Full 17-Point Inspection';
      }
    } else if (selectedTpl != null) {
      summaryLabel =
          '${selectedTpl.name} - ${selectedTpl.checkCount} checks - ${selectedTpl.estimatedDurationMinutes} min';
    }

    return PitCard(
      key: const Key('intake-template-scope-section'),
      padding: const EdgeInsets.all(12),
      accentBorderLeft: AppColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                'INSPECTION SCOPE & SERVICE TEMPLATE',
                style: AppTypography.labelMedium(
                  color: textColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (summaryLabel != null)
                Container(
                  key: const Key('intake-selected-scope-badge'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.info.withValues(alpha: 0.14),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(
                      color: AppColors.info.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    summaryLabel,
                    style: AppTypography.telemetrySmall(
                      color: isDark ? AppColors.infoDark : AppColors.info,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('intake-scope-focused'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: const Text('Focused Templates'),
                selected: _scopeTab == _IntakeScopeTab.focused,
                onSelected: _isUnconfirmedBooking
                    ? null
                    : (val) {
                        if (!val) return;
                        setState(() {
                          _scopeTab = _IntakeScopeTab.focused;
                          _isCustomizingSelected = false;
                          if (_selectedTemplate != null &&
                              (_selectedTemplate!.isPackage ||
                                  _selectedTemplate!.isFullInspection)) {
                            _selectedTemplateId = focused.firstOrNull?.id;
                          }
                        });
                      },
              ),
              ChoiceChip(
                key: const Key('intake-scope-packages'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: const Text('Packages'),
                selected: _scopeTab == _IntakeScopeTab.packages,
                onSelected: _isUnconfirmedBooking
                    ? null
                    : (val) {
                        if (!val) return;
                        setState(() {
                          _scopeTab = _IntakeScopeTab.packages;
                          _isCustomizingSelected = false;
                          if (_selectedTemplate == null ||
                              !_selectedTemplate!.isPackage) {
                            _selectedTemplateId = packages.firstOrNull?.id;
                          }
                        });
                      },
              ),
              ChoiceChip(
                key: const Key('intake-scope-full'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: const Text('Full 17-Point'),
                selected: _scopeTab == _IntakeScopeTab.full,
                onSelected: _isUnconfirmedBooking
                    ? null
                    : (val) {
                        if (!val) return;
                        setState(() {
                          _scopeTab = _IntakeScopeTab.full;
                          _isCustomizingSelected = false;
                          _selectedTemplateId = fullTpl?.id;
                        });
                      },
              ),
              ChoiceChip(
                key: const Key('intake-scope-custom'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: const Text('Custom Checklist'),
                selected: _scopeTab == _IntakeScopeTab.custom,
                onSelected: _isUnconfirmedBooking
                    ? null
                    : (val) {
                        if (!val) return;
                        setState(() {
                          _scopeTab = _IntakeScopeTab.custom;
                          _isCustomizingSelected = false;
                          _selectedTemplateId = null;
                          if (_customCheckRows.isEmpty) {
                            _seedCustomRows(const []);
                          }
                        });
                      },
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isLoadingTemplates)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    key: Key('intake-templates-loading'),
                    strokeWidth: 2,
                    color: AppColors.racingRed,
                  ),
                ),
              ),
            )
          else if (_templatesError != null)
            Container(
              key: const Key('intake-templates-error'),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.12),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.4),
                ),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Catalog unavailable: $_templatesError',
                    style: AppTypography.bodySmall(
                      color: isDark ? AppColors.warningDark : _lightWarningText,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('intake-templates-retry-btn'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: _loadTemplates,
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('RETRY'),
                  ),
                ],
              ),
            )
          else if (_scopeTab != _IntakeScopeTab.custom) ...[
            if (visibleOptions.isEmpty)
              Text(
                'No active catalog items in this category yet. Use Custom Checklist or add items in Service Catalog.',
                style: AppTypography.bodySmall(color: mutedColor),
              )
            else ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: visibleOptions.map((tpl) {
                  final isSelected = _selectedTemplateId == tpl.id;
                  return ChoiceChip(
                    key: Key('intake-template-chip-${tpl.code}'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    label: Text(
                      '${tpl.name} (${tpl.checkCount})',
                    ),
                    selected: isSelected,
                    onSelected: _isUnconfirmedBooking
                        ? null
                        : (selected) {
                            setState(() {
                              _isCustomizingSelected = false;
                              _selectedTemplateId = selected ? tpl.id : null;
                              if (selected &&
                                  widget.booking == null &&
                                  _complaintController.text.trim().isEmpty) {
                                _complaintController.text = tpl.name;
                              }
                            });
                          },
                  );
                }).toList(),
              ),
              if (selectedTpl != null &&
                  (_scopeTab == _IntakeScopeTab.full ||
                      visibleOptions.any((t) => t.id == selectedTpl.id))) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.surfaceElevatedDark
                        : AppColors.surfaceElevatedLight,
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${selectedTpl.checkCount} Inspection Checks - ${selectedTpl.estimatedDurationMinutes} min - Base ${CurrencyFormatter.formatIdr(selectedTpl.baseLaborPriceCents)}',
                            style: AppTypography.telemetrySmall(
                              color: textColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (!_isUnconfirmedBooking)
                            TextButton.icon(
                              key: const Key('intake-customize-checks-btn'),
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                              ),
                              onPressed: () {
                                setState(() {
                                  if (_isCustomizingSelected) {
                                    _isCustomizingSelected = false;
                                  } else {
                                    _isCustomizingSelected = true;
                                    _seedCustomRows(selectedTpl.inspectionItems);
                                  }
                                });
                              },
                              icon: Icon(
                                _isCustomizingSelected
                                    ? Icons.restart_alt
                                    : Icons.tune,
                                size: 16,
                              ),
                              label: Text(
                                _isCustomizingSelected
                                    ? 'Reset to Template Checks'
                                    : 'Customize Checks',
                              ),
                            ),
                        ],
                      ),
                      if (!_isCustomizingSelected) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: selectedTpl.inspectionItems
                              .map(
                                (item) => Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? AppColors.surfaceDark
                                        : AppColors.surfaceLight,
                                    borderRadius: AppSpacing.roundedSmall,
                                    border: Border.all(color: borderColor),
                                  ),
                                  child: Text(
                                    '${item.category}: ${item.itemName}',
                                    style: AppTypography.bodySmall(
                                      color: mutedColor,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
          if (_scopeTab == _IntakeScopeTab.custom || _isCustomizingSelected) ...[
            const SizedBox(height: 10),
            _buildInlineCustomChecklistEditor(isDark, textColor, borderColor),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineCustomChecklistEditor(
    bool isDark,
    Color textColor,
    Color borderColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._customCheckRows.asMap().entries.map((entry) {
          final idx = entry.key;
          final row = entry.value;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    key: Key('intake-custom-check-category-$idx'),
                    controller: row.categoryController,
                    onChanged: (_) => setState(() {}),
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
                    key: Key('intake-custom-check-name-$idx'),
                    controller: row.itemNameController,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Check Item *',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  key: Key('intake-custom-check-remove-$idx'),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: AppColors.danger,
                  ),
                  tooltip: 'Remove Check',
                  onPressed: _customCheckRows.length <= 1
                      ? null
                      : () {
                          setState(() {
                            final removed = _customCheckRows.removeAt(idx);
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
            key: const Key('intake-add-custom-check-btn'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(44, 44),
            ),
            onPressed: () {
              setState(() {
                _customCheckRows.add(
                  _CustomCheckDraft(
                    category: _customCheckRows.isNotEmpty
                        ? _customCheckRows.last.categoryController.text
                        : 'General',
                    itemName: '',
                  ),
                );
              });
            },
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add Check Item'),
          ),
        ),
      ],
    );
  }
}
