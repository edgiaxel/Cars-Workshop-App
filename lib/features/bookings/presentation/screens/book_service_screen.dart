import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/features/bookings/presentation/widgets/booking_service_cards.dart';
import 'package:pitmate/features/customers/data/customer_portal_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Vehicle dropdown option used on [BookServiceScreen].
class VehicleOption {
  const VehicleOption({
    required this.id,
    required this.licensePlate,
    required this.make,
    required this.model,
    required this.year,
  });

  final String id;
  final String licensePlate;
  final String make;
  final String model;
  final int year;

  String get displayName => '$make $model ($year)';
}

/// Active service order info used to block duplicate bookings on the same vehicle.
class ActiveVehicleOrderInfo {
  const ActiveVehicleOrderInfo({
    required this.orderId,
    required this.vehicleId,
    required this.orderNumber,
    required this.status,
  });

  final String orderId;
  final String vehicleId;
  final String orderNumber;
  final String status;
}

/// Customer Book Service screen (Route: [RoutePaths.bookService]).
///
/// Form sections in order:
/// 1. Vehicle dropdown (shows [ActiveOrderBlockBanner] if vehicle has an open service order)
/// 2. Date picker + arrival time slot chips
/// 3. [ServiceTypeSelectionCard] (Quick Templates, Service Packages, or Custom Problem)
/// 4. Complaints & specific requests text input
class BookServiceScreen extends ConsumerStatefulWidget {
  const BookServiceScreen({
    super.key,
    this.initialVehicleId,
    this.bookingRepository,
    this.templateRepository,
    this.initialVehicles,
    this.initialCustomerId,
    this.initialActiveOrdersByVehicle,
  });

  final String? initialVehicleId;
  final BookingRepository? bookingRepository;
  final IServiceTemplateRepository? templateRepository;
  final List<VehicleOption>? initialVehicles;
  final String? initialCustomerId;
  final Map<String, ActiveVehicleOrderInfo>? initialActiveOrdersByVehicle;

  @override
  ConsumerState<BookServiceScreen> createState() => _BookServiceScreenState();
}

class _BookServiceScreenState extends ConsumerState<BookServiceScreen> {
  final _formKey = GlobalKey<FormState>();
  final _portalRepo = const CustomerPortalRepository();
  late final BookingRepository _repo;
  late final IServiceTemplateRepository _templateRepo;

  bool _isLoadingVehicles = false;
  bool _isLoadingTemplates = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _templatesError;

  String? _customerId;
  List<VehicleOption> _vehicles = [];
  Map<String, ActiveVehicleOrderInfo> _activeOrdersByVehicle = {};
  String? _selectedVehicleId;

  List<ServiceTemplateModel> _allTemplates = [];
  int _selectedServiceTab = 0; // 0: Quick Templates, 1: Service Packages, 2: Custom Problem
  ServiceTemplateModel? _selectedTemplate;

  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedTimeSlot = '08:00 - 10:00';
  final _customTitleController = TextEditingController();
  final _complaintsController = TextEditingController();

  static const List<String> _timeSlots = [
    '08:00 - 10:00',
    '10:00 - 12:00',
    '13:00 - 15:00',
    '15:00 - 17:00',
  ];

  List<ServiceTemplateModel> get _quickTemplates =>
      _allTemplates.where((t) => !t.isPackage).toList();

  List<ServiceTemplateModel> get _servicePackages =>
      _allTemplates.where((t) => t.isPackage).toList();

  @override
  void initState() {
    super.initState();
    _repo = widget.bookingRepository ?? BookingRepository();
    _templateRepo = widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);

    if (widget.initialVehicles != null) {
      _vehicles = List.from(widget.initialVehicles!);
      _customerId = widget.initialCustomerId;
      _activeOrdersByVehicle = Map.from(widget.initialActiveOrdersByVehicle ?? const {});
      if (_vehicles.isNotEmpty) {
        final hasInitial = widget.initialVehicleId != null &&
            _vehicles.any((v) => v.id == widget.initialVehicleId);
        _selectedVehicleId = hasInitial ? widget.initialVehicleId : _vehicles.first.id;
      }
    } else {
      _loadVehicles();
    }
    _loadTemplates();
  }

  @override
  void dispose() {
    _customTitleController.dispose();
    _complaintsController.dispose();
    super.dispose();
  }

  Future<void> _loadTemplates() async {
    setState(() {
      _isLoadingTemplates = true;
      _templatesError = null;
    });

    final result = await _templateRepo.fetchTemplates(activeOnly: true);
    if (!mounted) return;
    result.when(
      success: (templates) {
        final quick = templates.where((t) => !t.isPackage).toList();
        final packages = templates.where((t) => t.isPackage).toList();
        setState(() {
          _allTemplates = templates;
          _isLoadingTemplates = false;
          if (quick.isNotEmpty) {
            _selectedServiceTab = 0;
            _selectedTemplate = quick.first;
          } else if (packages.isNotEmpty) {
            _selectedServiceTab = 1;
            _selectedTemplate = packages.first;
          } else {
            _selectedServiceTab = 2;
            _selectedTemplate = null;
          }
        });
      },
      failure: (err) {
        setState(() {
          _allTemplates = [];
          _templatesError = err.message;
          _isLoadingTemplates = false;
          _selectedServiceTab = 2;
          _selectedTemplate = null;
        });
      },
    );
  }

  Future<void> _loadVehicles() async {
    final client = CustomerPortalRepository.tryGetClient();
    if (client == null) {
      if (mounted) setState(() => _isLoadingVehicles = false);
      return;
    }

    setState(() {
      _isLoadingVehicles = true;
      _errorMessage = null;
    });

    try {
      final ctx = await _portalRepo.fetchBookingContext(client);
      if (!mounted) return;

      if (ctx == null) {
        setState(() {
          _vehicles = [];
          _selectedVehicleId = null;
          _isLoadingVehicles = false;
        });
        return;
      }

      final hasInitial = widget.initialVehicleId != null &&
          ctx.vehicles.any((v) => v.id == widget.initialVehicleId);

      setState(() {
        _customerId = ctx.customerId;
        _vehicles = ctx.vehicles;
        _activeOrdersByVehicle = ctx.activeOrdersByVehicle;
        _selectedVehicleId = ctx.vehicles.isEmpty
            ? null
            : (hasInitial ? widget.initialVehicleId : ctx.vehicles.first.id);
        _isLoadingVehicles = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Failed to load garage vehicles: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoadingVehicles = false;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(now) ? now : _selectedDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
      helpText: 'SELECT SERVICE DATE',
      confirmText: 'CONFIRM',
      cancelText: 'CANCEL',
    );
    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  void _onServiceTabSelected(int index) {
    setState(() {
      _selectedServiceTab = index;
      if (index == 0) {
        _selectedTemplate = _quickTemplates.isNotEmpty
            ? (_selectedTemplate != null && !_selectedTemplate!.isPackage
                ? _selectedTemplate
                : _quickTemplates.first)
            : null;
      } else if (index == 1) {
        _selectedTemplate = _servicePackages.isNotEmpty
            ? (_selectedTemplate != null && _selectedTemplate!.isPackage
                ? _selectedTemplate
                : _servicePackages.first)
            : null;
      } else {
        _selectedTemplate = null;
      }
    });
  }

  Future<void> _submitBooking() async {
    if (_selectedVehicleId != null && _activeOrdersByVehicle.containsKey(_selectedVehicleId)) {
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVehicleId == null || _customerId == null) {
      setState(() => _errorMessage = 'Please select a registered vehicle before booking.');
      return;
    }

    final selectedTemplate = _selectedServiceTab == 2 ? null : _selectedTemplate;
    if (_selectedServiceTab != 2 && selectedTemplate == null) {
      setState(() {
        _errorMessage = 'Please choose a service template/package or switch to Custom Problem.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final formattedDate =
        '${_selectedDate.year.toString().padLeft(4, '0')}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
    final customTitle = _customTitleController.text.trim();
    final resolvedServiceType =
        selectedTemplate?.name ?? (customTitle.isNotEmpty ? customTitle : 'Custom Problem');

    try {
      await _repo.createBooking({
        'customer_id': _customerId!,
        'vehicle_id': _selectedVehicleId,
        'booking_date': formattedDate,
        'time_slot': _selectedTimeSlot,
        'service_template_id': selectedTemplate?.id,
        'service_type': resolvedServiceType,
        'customer_notes': _complaintsController.text.trim(),
        'status': BookingStatus.pending.toDbString(),
      });
      if (mounted) {
        _showSuccessDialog(formattedDate, resolvedServiceType);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceAll('Exception: ', '');
        setState(() => _errorMessage = 'Booking failed: $msg');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Booking failed: $msg'), backgroundColor: AppColors.racingRed),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  void _showSuccessDialog(String formattedDate, String serviceTitle) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.check_circle, color: AppColors.success, size: 28),
            SizedBox(width: 8),
            Expanded(child: Text('Booking Confirmed')),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Your appointment request for $serviceTitle has been received.',
                style: AppTypography.bodyMedium(),
              ),
              const SizedBox(height: 12),
              Text(
                'Date: $formattedDate\nSlot: $_selectedTimeSlot',
                style: AppTypography.telemetrySmall(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                'Our workshop team will review and confirm your slot.',
                style: AppTypography.bodySmall(),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            key: const Key('booking-success-ok-button'),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              if (context.canPop()) {
                context.pop(true);
              } else {
                context.go(RoutePaths.customerAppointments);
              }
            },
            child: const Text('VIEW APPOINTMENTS'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final activeOrder =
        _selectedVehicleId != null ? _activeOrdersByVehicle[_selectedVehicleId] : null;
    final isVehicleBlocked = activeOrder != null;

    return ResponsiveRoleScaffold(
      roleTitle: 'Book Workshop Service',
      userName: userName,
      userSubtitle: 'Verified Member',
      currentIndex: 1,
      showBackButton: true,
      onBack: () => context.canPop() ? context.pop() : context.go(RoutePaths.customerGarage),
      onNavIndexChanged: (i) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        i,
        currentIndex: 1,
      ),
      navItems: RoleNavigation.customerNavItems,
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: const [NotificationBellButton()],
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('SCHEDULE SERVICE VISIT', style: AppTypography.headlineSmall(color: textColor)),
                  const SizedBox(height: 4),
                  Text(
                    'Select your vehicle, preferred calendar date, inspection window, and description of service needs.',
                    style: AppTypography.bodySmall(
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 20),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(alpha: 0.12),
                        borderRadius: AppSpacing.roundedSmall,
                        border: Border.all(color: AppColors.danger.withValues(alpha: 0.3)),
                      ),
                      child: Text(_errorMessage!, style: AppTypography.bodySmall(color: AppColors.danger)),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Step 1: Vehicle selection card
                  _buildVehicleSelectionCard(isDark, textColor),
                  if (activeOrder != null) ...[
                    const SizedBox(height: 16),
                    ActiveOrderBlockBanner(activeOrder: activeOrder),
                  ],
                  const SizedBox(height: 16),

                  // Step 2: Date & arrival window card
                  _buildDateAndSlotCard(isDark, textColor),
                  const SizedBox(height: 16),

                  // Step 3: Service template / package / custom problem card
                  ServiceTypeSelectionCard(
                    selectedTab: _selectedServiceTab,
                    quickTemplates: _quickTemplates,
                    servicePackages: _servicePackages,
                    selectedTemplate: _selectedTemplate,
                    isLoadingTemplates: _isLoadingTemplates,
                    templatesError: _templatesError,
                    customTitleController: _customTitleController,
                    onTabSelected: _onServiceTabSelected,
                    onTemplateSelected: (tpl) => setState(() => _selectedTemplate = tpl),
                    onRetryTemplates: _loadTemplates,
                    onSwitchToCustom: () => _onServiceTabSelected(2),
                  ),
                  const SizedBox(height: 16),

                  // Step 4: Complaints & specific requests card
                  PitCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '4. COMPLAINTS & SPECIFIC REQUESTS',
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: const Key('book-service-complaints-input'),
                          controller: _complaintsController,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            hintText:
                                'Detail symptoms, warning lights, strange noises, brake vibration, or maintenance goals...',
                            alignLabelWithHint: true,
                          ),
                          validator: (val) => (val == null || val.trim().isEmpty)
                              ? 'Please describe the symptoms or reason for service'
                              : null,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const Key('submit-booking-button'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.racingRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(double.infinity, 48),
                        shape: RoundedRectangleBorder(borderRadius: AppSpacing.roundedSmall),
                      ),
                      onPressed: (_isSubmitting || _vehicles.isEmpty || isVehicleBlocked)
                          ? null
                          : _submitBooking,
                      icon: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline, size: 20),
                      label: Text(
                        _isSubmitting
                            ? 'SUBMITTING BOOKING...'
                            : 'CONFIRM SERVICE APPOINTMENT',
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
      ),
    );
  }

  Widget _buildVehicleSelectionCard(bool isDark, Color textColor) {
    return PitCard(
      accentBorderLeft: AppColors.accentRed,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '1. SELECT VEHICLE',
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          if (_isLoadingVehicles)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(color: AppColors.accentRed),
              ),
            )
          else if (_vehicles.isEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No vehicles registered in your garage yet. Register a vehicle first to book a workshop visit.',
                  style: AppTypography.bodyMedium(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('go-to-garage-button'),
                  onPressed: () => context.go(RoutePaths.customerGarage),
                  icon: const Icon(Icons.directions_car_outlined, size: 18),
                  label: const Text('REGISTER A VEHICLE'),
                ),
              ],
            )
          else
            DropdownButtonFormField<String>(
              key: const Key('book-service-vehicle-dropdown'),
              isExpanded: true,
              initialValue: _selectedVehicleId,
              decoration: const InputDecoration(
                labelText: 'Garage Vehicle',
                prefixIcon: Icon(Icons.directions_car),
              ),
              items: _vehicles
                  .map((v) => DropdownMenuItem<String>(
                        value: v.id,
                        child: Text('${v.displayName} [${v.licensePlate}]'),
                      ))
                  .toList(),
              onChanged: (val) => setState(() => _selectedVehicleId = val),
              validator: (val) => val == null ? 'Please select a vehicle' : null,
            ),
        ],
      ),
    );
  }

  Widget _buildDateAndSlotCard(bool isDark, Color textColor) {
    final selectedAccent = isDark ? AppColors.accentRed : AppColors.racingRed;

    return PitCard(
      accentBorderLeft: AppColors.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '2. DATE & ARRIVAL WINDOW',
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          InkWell(
            key: const Key('book-service-date-picker'),
            onTap: _pickDate,
            borderRadius: AppSpacing.roundedMedium,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
                borderRadius: AppSpacing.roundedMedium,
                border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today, size: 20, color: AppColors.accentRed),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'BOOKING DATE',
                          style: AppTypography.telemetrySmall(
                            color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}',
                          style: AppTypography.labelLarge(
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.edit_calendar, size: 20),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'AVAILABLE TIME SLOTS',
            style: AppTypography.telemetrySmall(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: _timeSlots.map((slot) {
              final isSelected = _selectedTimeSlot == slot;
              return ChoiceChip(
                key: Key('slot-chip-$slot'),
                materialTapTargetSize: MaterialTapTargetSize.padded,
                label: Text(slot),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) setState(() => _selectedTimeSlot = slot);
                },
                selectedColor: selectedAccent.withValues(alpha: 0.14),
                labelStyle: AppTypography.labelMedium(
                  color: isSelected ? selectedAccent : textColor,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
