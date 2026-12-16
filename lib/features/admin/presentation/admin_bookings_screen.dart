import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_booking_cards.dart';
import 'package:pitmate/features/admin/presentation/widgets/admin_new_booking_sheet.dart';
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
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Workshop Bookings Screen for booking triage, scheduling, and intake dispatch.
///
/// Data flow: loads bookings via `BookingRepository.fetchAdminBookings`, filters
/// locally by status/search query, and renders `AdminBookingSummaryStrip`,
/// `AdminBookingRowCard`, `AdminNewBookingSheet`, and `CustomerIntakeModal`.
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
  ConsumerState<AdminBookingsScreen> createState() =>
      _AdminBookingsScreenState();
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
            content: Text(
              'Booking for ${booking.customerName ?? "Customer"} confirmed.',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to confirm booking: ${e.toString().replaceAll('Exception: ', '')}',
            ),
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
              Text(
                'Specify reason for declining the appointment request from ${booking.customerName ?? "Customer"}:',
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('reject-reason-input'),
                controller: reasonController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Rejection Reason',
                  hintText:
                      'e.g. Workshop at capacity for selected bay/time window',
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
          adminNotes: reason.isNotEmpty
              ? reason
              : 'Booking declined by workshop dispatch',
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
              content: Text(
                'Failed to reject booking: ${e.toString().replaceAll('Exception: ', '')}',
              ),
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
    DateTime pickedDate =
        booking.bookingDate.isBefore(minDate) ? minDate : booking.bookingDate;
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
                Text(
                  'Select new date and time slot for ${booking.customerName ?? "Customer"}:',
                ),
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
                const Text(
                  'Time Slot:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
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
              content: Text(
                'Failed to reschedule booking: ${e.toString().replaceAll('Exception: ', '')}',
              ),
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
        onIntakeCompleted: (_) => _loadBookings(),
      ),
    );
  }

  void _openNewBookingSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (modalCtx) => AdminNewBookingSheet(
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

  List<BookingModel> get _filteredBookings {
    return _bookings.where((b) {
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
    final auth = ref.watch(authNotifierProvider);
    final userName =
        auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final filtered = _filteredBookings;
    final pendingCount =
        _bookings.where((b) => b.status == BookingStatus.pending).length;
    final confirmedCount =
        _bookings.where((b) => b.status == BookingStatus.confirmed).length;
    final checkedInCount =
        _bookings.where((b) => b.status == BookingStatus.checked_in).length;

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
                        const Icon(
                          Icons.error_outline,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _errorMessage!,
                            style: AppTypography.bodySmall(
                              color: AppColors.danger,
                            ),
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
                AdminBookingSummaryStrip(
                  totalCount: _bookings.length,
                  pendingCount: pendingCount,
                  confirmedCount: confirmedCount,
                  checkedInCount: checkedInCount,
                ),
                const SizedBox(height: 20),
                _buildToolbar(),
                const SizedBox(height: 12),
                _buildFilterChips(),
                const SizedBox(height: 16),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40.0),
                    child: Center(
                      child: CircularProgressIndicator(
                        color: AppColors.accentRed,
                      ),
                    ),
                  )
                else if (filtered.isEmpty)
                  _buildEmptyCard(isDark)
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final booking = filtered[index];
                      return AdminBookingRowCard(
                        booking: booking,
                        onConfirm: () => _confirmBooking(booking),
                        onReject: () => _rejectBooking(booking),
                        onReschedule: () => _rescheduleBooking(booking),
                        onIntakeCheckIn: () =>
                            _openIntakeModal(booking: booking),
                        onViewFloor: () {
                          if (GoRouter.maybeOf(context) != null) {
                            context.go(RoutePaths.adminWorkshopFloor);
                          }
                        },
                      );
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

  Widget _buildToolbar() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 640;
        final searchField = TextFormField(
          key: const Key('admin-booking-search-input'),
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Search by client, plate, phone, or service...',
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
    );
  }

  Widget _buildFilterChips() {
    return Wrap(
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
          onSelected: (_) =>
              setState(() => _filterStatus = BookingStatus.pending),
        ),
        FilterChip(
          label: const Text('Confirmed'),
          selected: _filterStatus == BookingStatus.confirmed,
          onSelected: (_) =>
              setState(() => _filterStatus = BookingStatus.confirmed),
        ),
        FilterChip(
          label: const Text('Checked In'),
          selected: _filterStatus == BookingStatus.checked_in,
          onSelected: (_) =>
              setState(() => _filterStatus = BookingStatus.checked_in),
        ),
        FilterChip(
          label: const Text('Cancelled / Rejected'),
          selected: _filterStatus == BookingStatus.cancelled,
          onSelected: (_) =>
              setState(() => _filterStatus = BookingStatus.cancelled),
        ),
      ],
    );
  }

  Widget _buildEmptyCard(bool isDark) {
    return PitCard(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today_outlined,
              size: 40,
              color:
                  isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
            ),
            const SizedBox(height: 12),
            Text(
              _bookings.isEmpty
                  ? 'No service bookings submitted yet.'
                  : 'No bookings match the current filter or search criteria.',
              style: AppTypography.bodyMedium(
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
