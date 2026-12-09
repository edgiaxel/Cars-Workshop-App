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
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// Customer Book Service screen allowing customers to schedule workshop visits.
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
    _templateRepo =
        widget.templateRepository ?? ref.read(serviceTemplateRepositoryProvider);
    if (widget.initialVehicles != null) {
      _vehicles = List.from(widget.initialVehicles!);
      _customerId = widget.initialCustomerId;
      _activeOrdersByVehicle = Map.from(
        widget.initialActiveOrdersByVehicle ?? const {},
      );
      if (_vehicles.isNotEmpty) {
        final hasInitial = widget.initialVehicleId != null &&
            _vehicles.any((v) => v.id == widget.initialVehicleId);
        _selectedVehicleId =
            hasInitial ? widget.initialVehicleId : _vehicles.first.id;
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

  SupabaseClient? _tryGetClient() {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadVehicles() async {
    final client = _tryGetClient();
    if (client == null) {
      if (mounted) setState(() => _isLoadingVehicles = false);
      return;
    }

    setState(() {
      _isLoadingVehicles = true;
      _errorMessage = null;
    });

    try {
      final user = client.auth.currentUser;
      if (user == null) {
        if (mounted) {
          setState(() {
            _vehicles = [];
            _selectedVehicleId = null;
            _isLoadingVehicles = false;
          });
        }
        return;
      }

      var custData = await client
          .from('customers')
          .select('id')
          .eq('profile_id', user.id)
          .maybeSingle();

      if (custData == null) {
        try {
          await client.rpc('ensure_customer_record');
          custData = await client
              .from('customers')
              .select('id')
              .eq('profile_id', user.id)
              .maybeSingle();
        } catch (_) {}
      }

      if (custData == null) {
        if (mounted) {
          setState(() {
            _vehicles = [];
            _selectedVehicleId = null;
            _isLoadingVehicles = false;
          });
        }
        return;
      }

      _customerId = custData['id'] as String;
      final vehicleRows = await client
          .from('vehicles')
          .select('id, license_plate, make, model, year')
          .eq('customer_id', _customerId!)
          .order('created_at', ascending: false);

      final loaded = (vehicleRows as List).map((row) {
        return VehicleOption(
          id: row['id'] as String,
          licensePlate: (row['license_plate'] as String?) ?? '',
          make: (row['make'] as String?) ?? 'Vehicle',
          model: (row['model'] as String?) ?? '',
          year: (row['year'] as int?) ?? DateTime.now().year,
        );
      }).toList();

      final activeOrdersMap = <String, ActiveVehicleOrderInfo>{};
      try {
        final openOrders = await client
            .from('service_orders')
            .select('id, vehicle_id, order_number, status')
            .eq('customer_id', _customerId!)
            .not('status', 'in', '("completed","closed","cancelled")')
            .order('created_at', ascending: false);
        for (final row in (openOrders as List)) {
          final map = row as Map<String, dynamic>;
          final vid = map['vehicle_id'] as String?;
          if (vid != null && vid.isNotEmpty && !activeOrdersMap.containsKey(vid)) {
            activeOrdersMap[vid] = ActiveVehicleOrderInfo(
              orderId: map['id'] as String? ?? '',
              vehicleId: vid,
              orderNumber: map['order_number'] as String? ?? 'Active Order',
              status: map['status'] as String? ?? 'in_progress',
            );
          }
        }
      } catch (_) {}

      if (mounted) {
        final hasInitial = widget.initialVehicleId != null &&
            loaded.any((v) => v.id == widget.initialVehicleId);
        setState(() {
          _vehicles = loaded;
          _activeOrdersByVehicle = activeOrdersMap;
          _selectedVehicleId = loaded.isEmpty
              ? null
              : (hasInitial ? widget.initialVehicleId : loaded.first.id);
          _isLoadingVehicles = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Failed to load garage vehicles: ${e.toString().replaceAll('Exception: ', '')}';
          _isLoadingVehicles = false;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final firstDate = now;
    final lastDate = now.add(const Duration(days: 60));

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(firstDate) ? firstDate : _selectedDate,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'SELECT SERVICE DATE',
      confirmText: 'CONFIRM',
      cancelText: 'CANCEL',
    );

    if (picked != null && picked != _selectedDate) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submitBooking() async {
    if (_selectedVehicleId != null &&
        _activeOrdersByVehicle.containsKey(_selectedVehicleId)) {
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    if (_selectedVehicleId == null || _customerId == null) {
      setState(() {
        _errorMessage = 'Please select a registered vehicle before booking.';
      });
      return;
    }

    final ServiceTemplateModel? selectedTemplate =
        _selectedServiceTab == 2 ? null : _selectedTemplate;
    if (_selectedServiceTab != 2 && selectedTemplate == null) {
      setState(() {
        _errorMessage =
            'Please choose a service template/package or switch to Custom Problem.';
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
    final resolvedServiceType = selectedTemplate?.name ??
        (customTitle.isNotEmpty ? customTitle : 'Custom Problem');

    final payload = <String, dynamic>{
      'customer_id': _customerId!,
      'vehicle_id': _selectedVehicleId,
      'booking_date': formattedDate,
      'time_slot': _selectedTimeSlot,
      'service_template_id': selectedTemplate?.id,
      'service_type': resolvedServiceType,
      'customer_notes': _complaintsController.text.trim(),
      'status': BookingStatus.pending.toDbString(),
    };

    try {
      await _repo.createBooking(payload);
      if (mounted) {
        _showSuccessDialog(formattedDate, resolvedServiceType);
      }
    } catch (e) {
      if (mounted) {
        final msg = e.toString().replaceAll('Exception: ', '');
        setState(() => _errorMessage = 'Booking failed: $msg');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Booking failed: $msg'),
            backgroundColor: AppColors.racingRed,
          ),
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
    final ActiveVehicleOrderInfo? activeOrder = _selectedVehicleId != null
        ? _activeOrdersByVehicle[_selectedVehicleId]
        : null;
    final bool isVehicleBlocked = activeOrder != null;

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
                  Text(
                    'SCHEDULE SERVICE VISIT',
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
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
                      child: Text(
                        _errorMessage!,
                        style: AppTypography.bodySmall(color: AppColors.danger),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  PitCard(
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
                            items: _vehicles.map((v) {
                              return DropdownMenuItem<String>(
                                value: v.id,
                                child: Text('${v.displayName} [${v.licensePlate}]'),
                              );
                            }).toList(),
                            onChanged: (val) {
                              setState(() => _selectedVehicleId = val);
                            },
                            validator: (val) => val == null ? 'Please select a vehicle' : null,
                          ),
                      ],
                    ),
                  ),
                  if (activeOrder != null) ...[
                    const SizedBox(height: 16),
                    _buildActiveOrderBlockBanner(context, isDark, textColor, activeOrder),
                  ],
                  const SizedBox(height: 16),

                  PitCard(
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
                              border: Border.all(
                                color: isDark ? AppColors.borderDark : AppColors.borderLight,
                              ),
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
                            final selectedAccent =
                                isDark ? AppColors.accentRed : AppColors.racingRed;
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
                  ),
                  const SizedBox(height: 16),

                  _buildServiceSelectionCard(isDark, textColor),
                  const SizedBox(height: 16),

                  PitCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '4. COMPLAINTS & SPECIFIC REQUESTS',
                          style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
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
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Please describe the symptoms or reason for service';
                            }
                            return null;
                          },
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
                        shape: RoundedRectangleBorder(
                          borderRadius: AppSpacing.roundedSmall,
                        ),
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
                        _isSubmitting ? 'SUBMITTING BOOKING...' : 'CONFIRM SERVICE APPOINTMENT',
                        style: AppTypography.labelLarge(color: Colors.white, fontWeight: FontWeight.w700),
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

  Widget _buildServiceSelectionCard(bool isDark, Color textColor) {
    final mutedText =
        isDark ? AppColors.textSecondaryDark : const Color(0xFF535961);
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final warningText =
        isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final selectedAccent = isDark ? AppColors.accentRed : AppColors.racingRed;

    final tabs = [
      (0, 'Quick Templates', const Key('tab_booking_quick_templates')),
      (1, 'Service Packages', const Key('tab_booking_service_packages')),
      (2, 'Custom Problem', const Key('tab_booking_custom_problem')),
    ];

    final List<ServiceTemplateModel> activeList = _selectedServiceTab == 0
        ? _quickTemplates
        : (_selectedServiceTab == 1 ? _servicePackages : const []);

    return PitCard(
      accentBorderLeft: AppColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '3. SERVICE TYPE',
            style: AppTypography.labelLarge(
              color: textColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Choose a focused service template, bundled package, or describe a custom problem.',
            style: AppTypography.bodySmall(color: mutedText),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: tabs.map((tab) {
              final index = tab.$1;
              final label = tab.$2;
              final key = tab.$3;
              final isActive = _selectedServiceTab == index;
              return InkWell(
                key: key,
                borderRadius: AppSpacing.roundedSmall,
                onTap: () {
                  setState(() {
                    _selectedServiceTab = index;
                    if (index == 0) {
                      if (_quickTemplates.isNotEmpty &&
                          (_selectedTemplate == null ||
                              _selectedTemplate!.isPackage)) {
                        _selectedTemplate = _quickTemplates.first;
                      } else if (_quickTemplates.isEmpty) {
                        _selectedTemplate = null;
                      }
                    } else if (index == 1) {
                      if (_servicePackages.isNotEmpty &&
                          (_selectedTemplate == null ||
                              !_selectedTemplate!.isPackage)) {
                        _selectedTemplate = _servicePackages.first;
                      } else if (_servicePackages.isEmpty) {
                        _selectedTemplate = null;
                      }
                    } else {
                      _selectedTemplate = null;
                    }
                  });
                },
                child: Container(
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? AppColors.racingRed
                        : (isDark
                              ? AppColors.surfaceElevatedDark
                              : AppColors.surfaceElevatedLight),
                    borderRadius: AppSpacing.roundedSmall,
                    border: Border.all(
                      color: isActive ? AppColors.racingRed : borderColor,
                    ),
                  ),
                  child: Text(
                    label,
                    style: AppTypography.labelMedium(
                      color: isActive ? Colors.white : textColor,
                      fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          if (_isLoadingTemplates)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.racingRed),
              ),
            )
          else if (_selectedServiceTab == 2) ...[
            if (_templatesError != null)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: AppSpacing.roundedSmall,
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.35),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Text(
                      'Catalog offline. You can submit a custom problem request below.',
                      style: AppTypography.bodySmall(
                        color: warningText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TextButton.icon(
                      key: const Key('btn_retry_load_templates'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                      onPressed: _loadTemplates,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            TextFormField(
              key: const Key('input_custom_service_title'),
              controller: _customTitleController,
              decoration: const InputDecoration(
                labelText: 'Custom Service Title',
                hintText: 'e.g. Suspension rattle over bumps or electrical check',
                prefixIcon: Icon(Icons.build_circle_outlined),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Our advisor will review your vehicle notes and scope the inspection upon arrival.',
              style: AppTypography.bodySmall(color: mutedText),
            ),
          ] else if (_templatesError != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.1),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(
                  color: AppColors.danger.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Unable to load workshop templates right now.',
                    style: AppTypography.bodySmall(
                      color: isDark ? AppColors.dangerDark : AppColors.racingRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const Key('btn_retry_load_templates'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: _loadTemplates,
                        icon: const Icon(Icons.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: () => setState(() {
                          _selectedServiceTab = 2;
                          _selectedTemplate = null;
                        }),
                        child: const Text('Use Custom Problem'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else if (activeList.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.surfaceElevatedDark
                    : AppColors.surfaceElevatedLight,
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: borderColor),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Text(
                    _selectedServiceTab == 0
                        ? 'No quick templates are active right now.'
                        : 'No bundled packages are active right now.',
                    style: AppTypography.bodySmall(color: mutedText),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 44),
                    ),
                    onPressed: () => setState(() {
                      _selectedServiceTab = 2;
                      _selectedTemplate = null;
                    }),
                    child: const Text('Describe Custom Problem'),
                  ),
                ],
              ),
            ),
          ] else ...[
            ...activeList.map((tpl) {
              final isSelected = _selectedTemplate?.id == tpl.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  key: Key('service-template-card-${tpl.id}'),
                  borderRadius: AppSpacing.roundedMedium,
                  onTap: () => setState(() => _selectedTemplate = tpl),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? selectedAccent.withValues(alpha: 0.08)
                          : (isDark
                                ? AppColors.surfaceElevatedDark
                                : AppColors.surfaceLight),
                      borderRadius: AppSpacing.roundedMedium,
                      border: Border.all(
                        color: isSelected ? selectedAccent : borderColor,
                        width: isSelected ? 2.0 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    tpl.name,
                                    style: AppTypography.labelLarge(
                                      color: textColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  StatusBadge(
                                    label: tpl.templateKind.label,
                                    type: tpl.isPackage
                                        ? StatusBadgeType.warning
                                        : StatusBadgeType.info,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              isSelected
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              color: isSelected ? selectedAccent : mutedText,
                              size: 22,
                            ),
                          ],
                        ),
                        if (tpl.description != null &&
                            tpl.description!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            tpl.description!.trim(),
                            style: AppTypography.bodySmall(color: mutedText),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 10,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _buildMetaChip(
                              icon: Icons.schedule,
                              label: '${tpl.estimatedDurationMinutes} min',
                              textColor: mutedText,
                              borderColor: borderColor,
                            ),
                            _buildMetaChip(
                              icon: Icons.fact_check_outlined,
                              label:
                                  '${tpl.checkCount} ${tpl.checkCount == 1 ? "check" : "checks"}',
                              textColor: mutedText,
                              borderColor: borderColor,
                            ),
                            Text(
                              tpl.formattedBundleEstimate,
                              style: AppTypography.telemetryMedium(
                                color: selectedAccent,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _buildMetaChip({
    required IconData icon,
    required String label,
    required Color textColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: AppSpacing.roundedSmall,
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: textColor),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTypography.telemetrySmall(
              color: textColor,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveOrderBlockBanner(
    BuildContext context,
    bool isDark,
    Color textColor,
    ActiveVehicleOrderInfo activeOrder,
  ) {
    final warningColor =
        isDark ? AppColors.warningDark : const Color(0xFF9A6210);
    final formattedStatus = activeOrder.status.replaceAll('_', ' ').toUpperCase();
    return PitCard(
      key: const Key('banner_active_order_block'),
      accentBorderLeft: warningColor,
      color: warningColor.withValues(alpha: 0.12),
      borderColor: warningColor.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.car_repair_outlined, color: warningColor, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ACTIVE SERVICE ORDER IN PROGRESS',
                      style: AppTypography.labelLarge(
                        color: warningColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'This vehicle already has an active service order (${activeOrder.orderNumber} - $formattedStatus). Please track the current service instead of creating a duplicate booking.',
                      style: AppTypography.bodySmall(color: textColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            key: const Key('btn_track_active_service'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.racingRed,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 44),
            ),
            onPressed: () => context.go(RoutePaths.customerTracking),
            icon: const Icon(Icons.timeline, size: 18),
            label: const Text('TRACK ACTIVE SERVICE'),
          ),
        ],
      ),
    );
  }
}
