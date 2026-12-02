import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/reminders/data/reminder_repository.dart';
import 'package:pitmate/features/reminders/models/maintenance_reminder.dart';
import 'package:pitmate/features/reminders/presentation/customer_reminders_screen.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

class AdminRemindersScreen extends ConsumerStatefulWidget {
  const AdminRemindersScreen({super.key});

  @override
  ConsumerState<AdminRemindersScreen> createState() => _AdminRemindersScreenState();
}

class _AdminRemindersScreenState extends ConsumerState<AdminRemindersScreen> {
  bool _isLoading = true;
  bool _isProcessing = false;
  String _selectedStatusFilter = 'all';
  List<MaintenanceReminder> _reminders = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final repo = ref.read(reminderRepositoryProvider);
      final list = await repo.fetchAdminReminders(status: _selectedStatusFilter);
      if (mounted) {
        setState(() {
          _reminders = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _processDueReminders() async {
    setState(() => _isProcessing = true);
    try {
      final repo = ref.read(reminderRepositoryProvider);
      final count = await repo.processDueReminders();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processed due reminders: $count customer notifications emitted')),
        );
      }
      _loadReminders();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Processing error: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _openNewReminderDialog() async {
    final repo = ref.read(reminderRepositoryProvider);
    final created = await showDialog<MaintenanceReminder>(
      context: context,
      builder: (ctx) => _NewReminderDialog(repository: repo),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Maintenance reminder "${created.title}" created.'),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadReminders();
    }
  }

  Future<void> _openGenerateFromOrderDialog() async {
    final repo = ref.read(reminderRepositoryProvider);
    final count = await showDialog<int>(
      context: context,
      builder: (ctx) => _GenerateFromOrderDialog(repository: repo),
    );
    if (count != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Generated $count maintenance reminder(s) from service order.'
                : 'Reminders already exist for that service order.',
          ),
          backgroundColor: count > 0 ? AppColors.success : AppColors.info,
        ),
      );
      await _loadReminders();
    }
  }

  String _formatTargetLabel(MaintenanceReminder item) {
    if (item.reminderType == 'mileage_odometer' ||
        (item.dueOdometerKm != null && item.dueDate == null)) {
      return item.dueOdometerKm != null
          ? 'Interval Target: ${item.dueOdometerKm} KM'
          : 'Mileage Interval Reminder';
    }
    if (item.dueDate != null) {
      final d = item.dueDate!;
      return 'Due Date: ${d.day}/${d.month}/${d.year}';
    }
    return 'Scheduled Follow-up';
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 12,
    );
  }

  StatusBadgeType _badgeTypeForStatus(String status) {
    switch (status) {
      case 'notified':
        return StatusBadgeType.warning;
      case 'completed':
        return StatusBadgeType.success;
      case 'dismissed':
        return StatusBadgeType.neutral;
      case 'pending':
      default:
        return StatusBadgeType.inProgress;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final subtextColor = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ResponsiveRoleScaffold(
      roleTitle: 'Service Reminders Queue',
      userName: userName,
      userSubtitle: 'Workshop Director',
      currentIndex: 12,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: '${_reminders.length} QUEUED REMINDERS',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          key: const Key('refresh_admin_reminders_button'),
          icon: const Icon(Icons.refresh, size: 20),
          tooltip: 'Refresh',
          onPressed: _loadReminders,
        ),
      ],
      body: Column(
        children: [
          // Filter and Action Bar
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              border: Border(
                bottom: BorderSide(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ChoiceChip(
                        key: const Key('chip_all'),
                        label: const Text('All'),
                        selected: _selectedStatusFilter == 'all',
                        onSelected: (val) {
                          if (val) {
                            setState(() => _selectedStatusFilter = 'all');
                            _loadReminders();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('chip_pending'),
                        label: const Text('Pending'),
                        selected: _selectedStatusFilter == 'pending',
                        onSelected: (val) {
                          if (val) {
                            setState(() => _selectedStatusFilter = 'pending');
                            _loadReminders();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('chip_notified'),
                        label: const Text('Notified'),
                        selected: _selectedStatusFilter == 'notified',
                        onSelected: (val) {
                          if (val) {
                            setState(() => _selectedStatusFilter = 'notified');
                            _loadReminders();
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('chip_dismissed'),
                        label: const Text('Dismissed'),
                        selected: _selectedStatusFilter == 'dismissed',
                        onSelected: (val) {
                          if (val) {
                            setState(() => _selectedStatusFilter = 'dismissed');
                            _loadReminders();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      key: const Key('btn_admin_new_reminder'),
                      onPressed: _isProcessing ? null : _openNewReminderDialog,
                      icon: const Icon(Icons.add_alarm, size: 16),
                      label: const Text('NEW REMINDER'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.graphitePrimary,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const Key('btn_admin_generate_from_order'),
                      onPressed:
                          _isProcessing ? null : _openGenerateFromOrderDialog,
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('GENERATE FROM ORDER'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                    ElevatedButton.icon(
                      key: const Key('process_due_reminders_button'),
                      onPressed: _isProcessing ? null : _processDueReminders,
                      icon: _isProcessing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.send_outlined, size: 16),
                      label: const Text('Process Due'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentRed,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Reminders List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _errorMessage != null
                    ? Center(
                        child: Text(_errorMessage!, style: AppTypography.bodyMedium(color: AppColors.danger)),
                      )
                    : _reminders.isEmpty
                        ? Center(
                            child: Text(
                              'No reminders found matching filter',
                              style: AppTypography.bodyMedium(color: subtextColor),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: _reminders.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = _reminders[index];
                              return PitCard(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(
                                      item.reminderType == 'mileage_odometer'
                                          ? Icons.speed
                                          : Icons.calendar_today,
                                      color: AppColors.accentRed,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            alignment: WrapAlignment.spaceBetween,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                item.title,
                                                style: AppTypography.labelLarge(
                                                  color: textColor,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                              StatusBadge(
                                                label: item.status.toUpperCase(),
                                                type: _badgeTypeForStatus(item.status),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${item.vehicleMake ?? 'Vehicle'} ${item.vehicleModel ?? ''} (${item.licensePlate ?? 'Plate'}) • Customer: ${item.customerName ?? 'Verified Customer'}',
                                            style: AppTypography.bodySmall(color: subtextColor),
                                          ),
                                          if (item.description != null &&
                                              item.description!.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              item.description!,
                                              style: AppTypography.bodySmall(color: subtextColor),
                                            ),
                                          ],
                                          const SizedBox(height: 4),
                                          Text(
                                            _formatTargetLabel(item),
                                            style: AppTypography.telemetrySmall(color: AppColors.accentRed),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}

class _NewReminderDialog extends StatefulWidget {
  const _NewReminderDialog({required this.repository});

  final ReminderRepository repository;

  @override
  State<_NewReminderDialog> createState() => _NewReminderDialogState();
}

class _NewReminderDialogState extends State<_NewReminderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _mileageController = TextEditingController();
  final _notesController = TextEditingController();

  bool _loadingCustomers = true;
  bool _submitting = false;
  String? _error;

  List<ReminderCustomerOption> _customers = [];
  ReminderCustomerOption? _selectedCustomer;
  ReminderVehicleOption? _selectedVehicle;
  String _reminderType = 'scheduled_date';
  DateTime _dueDate = DateTime.now().add(const Duration(days: 180));

  static const List<MapEntry<String, String>> _reminderTypes = [
    MapEntry('scheduled_date', 'Scheduled Date'),
    MapEntry('mileage_odometer', 'Mileage / Odometer'),
    MapEntry('seasonal', 'Seasonal Check'),
    MapEntry('inspection_followup', 'Inspection Follow-up'),
  ];

  @override
  void initState() {
    super.initState();
    _loadCustomers();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _mileageController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadCustomers() async {
    try {
      final list = await widget.repository.fetchCustomersWithVehicles();
      if (!mounted) return;
      setState(() {
        _customers = list;
        _selectedCustomer = list.isNotEmpty ? list.first : null;
        _selectedVehicle = (_selectedCustomer?.vehicles.isNotEmpty ?? false)
            ? _selectedCustomer!.vehicles.first
            : null;
        if (_selectedVehicle != null) {
          _mileageController.text = '${_selectedVehicle!.mileageKm + 10000}';
        }
        _loadingCustomers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load customers: $e';
        _loadingCustomers = false;
      });
    }
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate.isBefore(now) ? now : _dueDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) {
      setState(() {
        _dueDate = picked;
      });
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedCustomer == null || _selectedVehicle == null) {
      setState(() {
        _error = 'Select a customer and vehicle first.';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final isMileage = _reminderType == 'mileage_odometer';
      final parsedMileage = int.tryParse(_mileageController.text.trim());
      final created = await widget.repository.createMaintenanceReminder(
        customerId: _selectedCustomer!.id,
        vehicleId: _selectedVehicle!.id,
        reminderType: _reminderType,
        title: _titleController.text.trim(),
        dueDate: isMileage ? null : _dueDate,
        dueMileage: isMileage ? parsedMileage : null,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (mounted) {
        Navigator.of(context).pop(created);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMileage = _reminderType == 'mileage_odometer';
    final vehicles = _selectedCustomer?.vehicles ?? [];

    return AlertDialog(
      title: Text(
        'NEW MAINTENANCE REMINDER',
        style: AppTypography.headlineSmall(),
      ),
      content: SizedBox(
        width: 480,
        child: _loadingCustomers
            ? const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Form(
                  key: _formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Container(
                          padding: AppSpacing.p12,
                          decoration: BoxDecoration(
                            color: AppColors.danger.withValues(alpha: 0.1),
                            borderRadius: AppSpacing.roundedSmall,
                            border: Border.all(
                              color: AppColors.danger.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Text(
                            _error!,
                            style: AppTypography.bodySmall(
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      DropdownButtonFormField<ReminderCustomerOption>(
                        key: const Key('dropdown_reminder_customer'),
                        initialValue: _selectedCustomer,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Customer *',
                          border: OutlineInputBorder(),
                        ),
                        items: _customers.map((c) {
                          return DropdownMenuItem<ReminderCustomerOption>(
                            value: c,
                            child: Text(
                              c.displayLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (cust) {
                          setState(() {
                            _selectedCustomer = cust;
                            _selectedVehicle =
                                (cust?.vehicles.isNotEmpty ?? false)
                                    ? cust!.vehicles.first
                                    : null;
                            if (_selectedVehicle != null) {
                              _mileageController.text =
                                  '${_selectedVehicle!.mileageKm + 10000}';
                            }
                          });
                        },
                        validator: (val) =>
                            val == null ? 'Customer is required' : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ReminderVehicleOption>(
                        key: const Key('dropdown_reminder_vehicle'),
                        initialValue: _selectedVehicle,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Vehicle *',
                          border: OutlineInputBorder(),
                        ),
                        items: vehicles.map((v) {
                          return DropdownMenuItem<ReminderVehicleOption>(
                            value: v,
                            child: Text(
                              v.displayLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (veh) {
                          setState(() {
                            _selectedVehicle = veh;
                            if (veh != null) {
                              _mileageController.text =
                                  '${veh.mileageKm + 10000}';
                            }
                          });
                        },
                        validator: (val) => val == null
                            ? 'Vehicle is required for selected customer'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        key: const Key('dropdown_reminder_type'),
                        initialValue: _reminderType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Reminder Type *',
                          border: OutlineInputBorder(),
                        ),
                        items: _reminderTypes.map((entry) {
                          return DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text(entry.value),
                          );
                        }).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _reminderType = val);
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('input_reminder_title'),
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Reminder Title *',
                          hintText: 'e.g. 6-Month Brake & Oil Inspection',
                          border: OutlineInputBorder(),
                        ),
                        validator: (val) =>
                            (val == null || val.trim().isEmpty)
                                ? 'Title is required'
                                : null,
                      ),
                      const SizedBox(height: 12),
                      if (isMileage)
                        TextFormField(
                          key: const Key('input_reminder_due_mileage'),
                          controller: _mileageController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'Due Mileage (KM) *',
                            hintText: 'e.g. 25000',
                            border: OutlineInputBorder(),
                          ),
                          validator: (val) {
                            final parsed = int.tryParse(val?.trim() ?? '');
                            if (parsed == null || parsed <= 0) {
                              return 'Valid positive mileage required';
                            }
                            return null;
                          },
                        )
                      else
                        OutlinedButton.icon(
                          key: const Key('btn_reminder_due_date'),
                          onPressed: _pickDueDate,
                          icon: const Icon(Icons.calendar_today, size: 18),
                          label: Text(
                            'Due Date: ${_dueDate.year}-${_dueDate.month.toString().padLeft(2, '0')}-${_dueDate.day.toString().padLeft(2, '0')}',
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            alignment: Alignment.centerLeft,
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        key: const Key('input_reminder_notes'),
                        controller: _notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes (Optional)',
                          hintText: 'Recommended checks or customer advice...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_submit_new_reminder'),
          onPressed: _loadingCustomers || _submitting ? null : _submit,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
          ),
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('SAVE REMINDER'),
        ),
      ],
    );
  }
}

class _GenerateFromOrderDialog extends StatefulWidget {
  const _GenerateFromOrderDialog({required this.repository});

  final ReminderRepository repository;

  @override
  State<_GenerateFromOrderDialog> createState() =>
      _GenerateFromOrderDialogState();
}

class _GenerateFromOrderDialogState extends State<_GenerateFromOrderDialog> {
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  List<ReminderOrderOption> _orders = [];
  ReminderOrderOption? _selectedOrder;

  @override
  void initState() {
    super.initState();
    _loadOrders();
  }

  Future<void> _loadOrders() async {
    try {
      final list = await widget.repository.fetchCompletedOrdersForReminders();
      if (!mounted) return;
      setState(() {
        _orders = list;
        _selectedOrder = list.isNotEmpty ? list.first : null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load completed orders: $e';
        _loading = false;
      });
    }
  }

  Future<void> _generate() async {
    if (_selectedOrder == null) return;
    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final count = await widget.repository.generateServiceOrderReminders(
        _selectedOrder!.id,
      );
      if (mounted) {
        Navigator.of(context).pop(count);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'GENERATE REMINDERS FROM ORDER',
        style: AppTypography.headlineSmall(),
      ),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const SizedBox(
                height: 100,
                child: Center(child: CircularProgressIndicator()),
              )
            : _orders.isEmpty
                ? Text(
                    'No completed or closed service orders found to generate reminders from.',
                    style: AppTypography.bodyMedium(),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) ...[
                        Text(
                          _error!,
                          style: AppTypography.bodySmall(
                            color: AppColors.danger,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Text(
                        'Creates standard 6-month and +10,000 KM maintenance reminders if not already scheduled for the order.',
                        style: AppTypography.bodySmall(),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<ReminderOrderOption>(
                        key: const Key('dropdown_reminder_order'),
                        initialValue: _selectedOrder,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Completed Service Order',
                          border: OutlineInputBorder(),
                        ),
                        items: _orders.map((order) {
                          return DropdownMenuItem<ReminderOrderOption>(
                            value: order,
                            child: Text(
                              order.displayLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: (val) => setState(() => _selectedOrder = val),
                      ),
                    ],
                  ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('CANCEL'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_generate_from_order'),
          onPressed: _loading || _submitting || _selectedOrder == null
              ? null
              : _generate,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accentRed,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
          ),
          child: _submitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('GENERATE'),
        ),
      ],
    );
  }
}
