import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/customer_intake_modal.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Workshop Bookings Screen for booking triage, scheduling, and intake dispatch.
class AdminBookingsScreen extends ConsumerStatefulWidget {
  const AdminBookingsScreen({
    super.key,
    this.bookingRepository,
    this.templateRepository,
    this.initialBookings,
  });

  final BookingRepository? bookingRepository;
  final IServiceTemplateRepository? templateRepository;
  final List<BookingModel>? initialBookings;

  @override
  ConsumerState<AdminBookingsScreen> createState() => _AdminBookingsScreenState();
}

class _AdminBookingsScreenState extends ConsumerState<AdminBookingsScreen> {
  late final BookingRepository _repo;

  bool _isLoading = false;
  String? _errorMessage;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  BookingStatus? _filterStatus;
  List<BookingModel> _bookings = [];

  @override
  void initState() {
    super.initState();
    _repo = widget.bookingRepository ?? BookingRepository();
    if (widget.initialBookings != null) {
      _bookings = List.from(widget.initialBookings!);
    } else {
      _loadBookings();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasSupabase {
    try {
      Supabase.instance.client;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _loadBookings({bool silent = false}) async {
    if (widget.bookingRepository == null && !_hasSupabase) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final loaded = await _repo.fetchAdminBookings();
      if (mounted) {
        setState(() {
          _bookings = loaded;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (silent && _bookings.isNotEmpty) return;
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  void _onNavChanged(int index) {
    RoleNavigation.navigate(
      context,
      RoleNavigation.adminNavItems,
      index,
      currentIndex: 3,
    );
  }

  Future<void> _confirmBooking(BookingModel booking) async {
    try {
      await _repo.updateBookingStatus(booking.id, BookingStatus.confirmed);
      await _loadBookings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Booking for ${booking.customerName ?? "Customer"} confirmed.'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to confirm booking: ${e.toString().replaceAll('Exception: ', '')}'),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _rejectBooking(BookingModel booking) async {
    final reasonController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reject Booking Request'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Specify reason for declining the appointment request from ${booking.customerName ?? "Customer"}:'),
              const SizedBox(height: 12),
              TextField(
                key: const Key('reject-reason-input'),
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Rejection Reason',
                  hintText: 'e.g. Workshop at capacity for selected bay/time window',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            key: const Key('confirm-reject-booking-button'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('REJECT BOOKING'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final reason = reasonController.text.trim();
      try {
        await _repo.updateBookingStatus(
          booking.id,
          BookingStatus.rejected,
          adminNotes: reason.isNotEmpty ? reason : 'Booking declined by workshop dispatch',
        );
        await _loadBookings();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Booking rejected.'),
              backgroundColor: AppColors.warning,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to reject booking: ${e.toString().replaceAll('Exception: ', '')}'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  Future<void> _rescheduleBooking(BookingModel booking) async {
    const slots = [
      '08:00 - 10:00',
      '10:00 - 12:00',
      '13:00 - 15:00',
      '15:00 - 17:00',
    ];
    final today = DateTime.now();
    final minDate = DateTime(today.year, today.month, today.day);
    DateTime pickedDate = booking.bookingDate.isBefore(minDate)
        ? minDate
        : booking.bookingDate;
    String pickedSlot =
        slots.contains(booking.timeSlot) ? booking.timeSlot : slots.first;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Reschedule Booking'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Select new date and time slot for ${booking.customerName ?? "Customer"}:'),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    'DATE: ${pickedDate.year}-${pickedDate.month.toString().padLeft(2, '0')}-${pickedDate.day.toString().padLeft(2, '0')}',
                  ),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: pickedDate,
                      firstDate: minDate,
                      lastDate: minDate.add(const Duration(days: 90)),
                    );
                    if (d != null) {
                      setDialogState(() => pickedDate = d);
                    }
                  },
                ),
                const SizedBox(height: 12),
                const Text('Time Slot:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: pickedSlot,
                  items: slots
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => pickedSlot = val);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                key: const Key('confirm-reschedule-button'),
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: const Text('SAVE RESCHEDULE'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true) {
      try {
        await _repo.rescheduleBooking(booking.id, pickedDate, pickedSlot);
        await _loadBookings();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Booking rescheduled successfully.'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to reschedule booking: ${e.toString().replaceAll('Exception: ', '')}'),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      }
    }
  }

  void _openIntakeModal({BookingModel? booking}) {
    if (booking != null && booking.status != BookingStatus.confirmed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Verify booking before check-in.'),
          backgroundColor: AppColors.warning,
        ),
      );
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => CustomerIntakeModal(
        booking: booking,
        initialTemplateId: booking?.serviceTemplateId,
        templateRepository: widget.templateRepository,
        onIntakeCompleted: (order) {
          _loadBookings();
        },
      ),
    );
  }

  void _openNewBookingSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => _AdminNewBookingSheet(
        bookingRepository: _repo,
        onBookingCreated: (created) {
          _loadBookings();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Booking scheduled for ${created.customerName ?? "Customer"} (${created.serviceType}).',
                ),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  Color _statusAccent(BookingStatus status) {
    switch (status) {
      case BookingStatus.confirmed:
        return AppColors.success;
      case BookingStatus.pending:
      case BookingStatus.rescheduled:
        return AppColors.warning;
      case BookingStatus.checked_in:
        return AppColors.info;
      case BookingStatus.cancelled:
      case BookingStatus.rejected:
        return AppColors.danger;
    }
  }

  StatusBadge _statusBadge(BookingStatus status) {
    switch (status) {
      case BookingStatus.confirmed:
        return StatusBadge.success('CONFIRMED', icon: Icons.check_circle_outline);
      case BookingStatus.pending:
        return StatusBadge.warning('PENDING REVIEW', icon: Icons.hourglass_top);
      case BookingStatus.rescheduled:
        return StatusBadge.warning('RESCHEDULED', icon: Icons.schedule);
      case BookingStatus.checked_in:
        return StatusBadge.info('CHECKED IN', icon: Icons.directions_car);
      case BookingStatus.cancelled:
        return StatusBadge.danger('CANCELLED', icon: Icons.cancel_outlined);
      case BookingStatus.rejected:
        return StatusBadge.danger('REJECTED', icon: Icons.block);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(
      notificationsNotifierProvider.select((s) => s.realtimeEventVersion),
      (prev, next) {
        if (prev != null && next != prev) {
          _loadBookings(silent: true);
        }
      },
    );

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final filtered = _bookings.where((b) {
      if (_filterStatus != null) {
        if (_filterStatus == BookingStatus.cancelled) {
          if (b.status != BookingStatus.cancelled &&
              b.status != BookingStatus.rejected) {
            return false;
          }
        } else if (b.status != _filterStatus) {
          return false;
        }
      }
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      return (b.customerName?.toLowerCase().contains(q) ?? false) ||
          (b.customerPhone?.contains(q) ?? false) ||
          (b.vehiclePlate?.toLowerCase().contains(q) ?? false) ||
          (b.serviceTemplateName?.toLowerCase().contains(q) ?? false) ||
          b.serviceType.toLowerCase().contains(q) ||
          b.id.toLowerCase().contains(q);
    }).toList();

    final pendingCount = _bookings.where((b) => b.status == BookingStatus.pending).length;
    final confirmedCount = _bookings.where((b) => b.status == BookingStatus.confirmed).length;
    final checkedInCount = _bookings.where((b) => b.status == BookingStatus.checked_in).length;

    return ResponsiveRoleScaffold(
      roleTitle: 'Workshop Bookings',
      userName: userName,
      userSubtitle: 'Workshop Director',
      showBackButton: true,
      onBack: () => context.go(RoutePaths.admin),
      currentIndex: 3,
      onNavIndexChanged: _onNavChanged,
      navItems: RoleNavigation.adminNavItems,
      telemetryNotice: 'LIVE DISPATCH SCHEDULER',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: _loadBookings,
          tooltip: 'Refresh Bookings',
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('admin-walk-in-intake-fab'),
        onPressed: () => _openIntakeModal(),
        backgroundColor: AppColors.racingRed,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_task),
        label: const Text('WALK-IN INTAKE'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_errorMessage != null) ...[
                  PitCard(
                    accentBorderLeft: AppColors.danger,
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline, color: AppColors.danger),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: AppTypography.bodySmall(color: AppColors.danger),
                          ),
                        ),
                        TextButton(
                          onPressed: _loadBookings,
                          child: const Text('RETRY'),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 600;
                    final totalCard = PitCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL BOOKINGS',
                            style: AppTypography.labelSmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${_bookings.length}',
                            style: AppTypography.headlineLarge(color: textColor),
                          ),
                        ],
                      ),
                    );
                    final pendingCard = PitCard(
                      padding: const EdgeInsets.all(12),
                      accentBorderLeft: AppColors.warning,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PENDING REVIEW',
                            style: AppTypography.labelSmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$pendingCount',
                            style: AppTypography.headlineLarge(
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    );
                    final confirmedCard = PitCard(
                      padding: const EdgeInsets.all(12),
                      accentBorderLeft: AppColors.success,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CONFIRMED',
                            style: AppTypography.labelSmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$confirmedCount',
                            style: AppTypography.headlineLarge(
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    );
                    final checkedInCard = PitCard(
                      padding: const EdgeInsets.all(12),
                      accentBorderLeft: AppColors.info,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'CHECKED IN',
                            style: AppTypography.labelSmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$checkedInCount',
                            style: AppTypography.headlineLarge(
                              color: AppColors.info,
                            ),
                          ),
                        ],
                      ),
                    );

                    if (isNarrow) {
                      return Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: totalCard),
                              const SizedBox(width: 10),
                              Expanded(child: pendingCard),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: confirmedCard),
                              const SizedBox(width: 10),
                              Expanded(child: checkedInCard),
                            ],
                          ),
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: totalCard),
                        const SizedBox(width: 12),
                        Expanded(child: pendingCard),
                        const SizedBox(width: 12),
                        Expanded(child: confirmedCard),
                        const SizedBox(width: 12),
                        Expanded(child: checkedInCard),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 20),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 640;
                    final searchField = TextFormField(
                      key: const Key('admin-booking-search-input'),
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      decoration: InputDecoration(
                        hintText:
                            'Search by client, plate, phone, or service...',
                        prefixIcon: const Icon(Icons.search, size: 20),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setState(() {
                                  _searchController.clear();
                                  _searchQuery = '';
                                }),
                              )
                            : null,
                      ),
                    );

                    final actionButtons = Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const Key('btn_admin_new_booking'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                            foregroundColor: AppColors.accentRed,
                            side: const BorderSide(color: AppColors.accentRed),
                          ),
                          onPressed: _openNewBookingSheet,
                          icon: const Icon(Icons.calendar_month, size: 18),
                          label: const Text('NEW BOOKING'),
                        ),
                        ElevatedButton.icon(
                          key: const Key('admin-new-walkin-intake-btn'),
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(44, 44),
                          ),
                          onPressed: () => _openIntakeModal(),
                          icon: const Icon(Icons.sensor_door, size: 18),
                          label: const Text('NEW INTAKE'),
                        ),
                      ],
                    );

                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          searchField,
                          const SizedBox(height: 10),
                          actionButtons,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 12),
                        actionButtons,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),

                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilterChip(
                      label: const Text('All Bookings'),
                      selected: _filterStatus == null,
                      onSelected: (_) => setState(() => _filterStatus = null),
                    ),
                    FilterChip(
                      label: const Text('Pending Review'),
                      selected: _filterStatus == BookingStatus.pending,
                      onSelected: (_) => setState(() => _filterStatus = BookingStatus.pending),
                    ),
                    FilterChip(
                      label: const Text('Confirmed'),
                      selected: _filterStatus == BookingStatus.confirmed,
                      onSelected: (_) => setState(() => _filterStatus = BookingStatus.confirmed),
                    ),
                    FilterChip(
                      label: const Text('Checked In'),
                      selected: _filterStatus == BookingStatus.checked_in,
                      onSelected: (_) => setState(() => _filterStatus = BookingStatus.checked_in),
                    ),
                    FilterChip(
                      label: const Text('Cancelled / Rejected'),
                      selected: _filterStatus == BookingStatus.cancelled,
                      onSelected: (_) => setState(() => _filterStatus = BookingStatus.cancelled),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40.0),
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.accentRed),
                    ),
                  )
                else if (filtered.isEmpty)
                  PitCard(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.calendar_today_outlined,
                            size: 40,
                            color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _bookings.isEmpty
                                ? 'No service bookings submitted yet.'
                                : 'No bookings match the current filter or search criteria.',
                            style: AppTypography.bodyMedium(
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final booking = filtered[index];
                      return _buildBookingRowCard(booking, isDark, textColor);
                    },
                  ),
                const SizedBox(height: 80),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBookingRowCard(BookingModel booking, bool isDark, Color textColor) {
    final isPending = booking.status == BookingStatus.pending;
    final isRescheduled = booking.status == BookingStatus.rescheduled;
    final isConfirmed = booking.status == BookingStatus.confirmed;
    final isCheckedIn = booking.status == BookingStatus.checked_in;
    final canApproveOrReject = isPending || isRescheduled;
    final canIntake = isConfirmed;

    return PitCard(
      accentBorderLeft: _statusAccent(booking.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.accentRed.withValues(alpha: 0.15),
                child: const Icon(Icons.person, size: 20, color: AppColors.accentRed),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          booking.customerName ?? 'Client Account',
                          style: AppTypography.headlineSmall(color: textColor),
                        ),
                        if (booking.vehiclePlate != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.plateBackground,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(color: AppColors.borderStrongDark, width: 1.0),
                            ),
                            child: Text(
                              booking.vehiclePlate!,
                              style: AppTypography.telemetrySmall(
                                color: AppColors.plateText,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${booking.customerPhone ?? "-"} • ${booking.vehicleDescription}',
                      style: AppTypography.bodySmall(
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _statusBadge(booking.status),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
              borderRadius: AppSpacing.roundedSmall,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 12,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_month, size: 16, color: AppColors.accentRed),
                      const SizedBox(width: 6),
                      Text(
                        '${booking.bookingDate.year}-${booking.bookingDate.month.toString().padLeft(2, '0')}-${booking.bookingDate.day.toString().padLeft(2, '0')}',
                        style: AppTypography.telemetrySmall(color: textColor, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.schedule, size: 16, color: AppColors.info),
                      const SizedBox(width: 6),
                      Text(
                        booking.timeSlot,
                        style: AppTypography.telemetrySmall(
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                  Text(
                    booking.serviceType.toUpperCase(),
                    style: AppTypography.labelMedium(color: AppColors.accentRed, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),
          if (booking.serviceTemplateName != null &&
              booking.serviceTemplateName!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                StatusBadge.info(
                  booking.serviceTemplateName!.trim(),
                  icon: Icons.layers_outlined,
                ),
              ].map((badge) {
                return KeyedSubtree(
                  key: Key('booking-template-pill-${booking.id}'),
                  child: badge,
                );
              }).toList(),
            ),
          ],
          if (booking.customerNotes != null && booking.customerNotes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Complaint: ${booking.customerNotes}',
              style: AppTypography.bodySmall(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
          if (booking.adminNotes != null && booking.adminNotes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Admin Note: ${booking.adminNotes}',
              style: AppTypography.bodySmall(color: AppColors.warning),
            ),
          ],
          if (canApproveOrReject) ...[
            const SizedBox(height: 10),
            Container(
              key: Key('verify-before-intake-hint-${booking.id}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.10),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 16,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Verify booking before check-in',
                      style: AppTypography.bodySmall(
                        color: isDark ? AppColors.warningDark : AppColors.warning,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.end,
            children: [
              if (canApproveOrReject) ...[
                OutlinedButton.icon(
                  key: Key('reject-booking-btn-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: AppColors.danger,
                    side: const BorderSide(color: AppColors.danger),
                  ),
                  onPressed: () => _rejectBooking(booking),
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('REJECT'),
                ),
                OutlinedButton.icon(
                  key: Key('reschedule-booking-btn-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: () => _rescheduleBooking(booking),
                  icon: const Icon(Icons.edit_calendar, size: 16),
                  label: const Text('RESCHEDULE'),
                ),
                ElevatedButton.icon(
                  key: Key('approve-booking-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.success,
                  ),
                  onPressed: () => _confirmBooking(booking),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('VERIFY / CONFIRM'),
                ),
              ],
              if (isConfirmed) ...[
                OutlinedButton.icon(
                  key: Key('reschedule-confirmed-btn-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: () => _rescheduleBooking(booking),
                  icon: const Icon(Icons.edit_calendar, size: 16),
                  label: const Text('RESCHEDULE'),
                ),
              ],
              if (canIntake) ...[
                ElevatedButton.icon(
                  key: Key('intake-checkin-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.racingRed,
                  ),
                  onPressed: () => _openIntakeModal(booking: booking),
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('INTAKE CHECK-IN'),
                ),
              ],
              if (isCheckedIn) ...[
                ElevatedButton.icon(
                  key: Key('view-floor-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.info,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    if (GoRouter.maybeOf(context) != null) {
                      context.go(RoutePaths.adminWorkshopFloor);
                    }
                  },
                  icon: const Icon(Icons.garage_outlined, size: 16),
                  label: const Text('VIEW FLOOR'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Admin Manual Booking Scheduler Sheet for existing customers and their vehicles.
class _AdminNewBookingSheet extends StatefulWidget {
  const _AdminNewBookingSheet({
    required this.bookingRepository,
    required this.onBookingCreated,
  });

  final BookingRepository bookingRepository;
  final ValueChanged<BookingModel> onBookingCreated;

  @override
  State<_AdminNewBookingSheet> createState() => _AdminNewBookingSheetState();
}

class _AdminNewBookingSheetState extends State<_AdminNewBookingSheet> {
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
                    color:
                        isDark ? AppColors.borderDark : AppColors.borderLight,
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
