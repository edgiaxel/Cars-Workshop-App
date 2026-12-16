import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_notifier.dart';
import 'package:pitmate/features/auth/presentation/providers/auth_state.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/features/bookings/data/repositories/booking_repository.dart';
import 'package:pitmate/features/bookings/presentation/widgets/customer_booking_card.dart';
import 'package:pitmate/features/customers/data/customer_portal_repository.dart';
import 'package:pitmate/features/notifications/presentation/widgets/notification_bell_button.dart';
import 'package:pitmate/shared/navigation/role_navigation.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Customer Appointments screen (Route: [RoutePaths.customerAppointments]).
///
/// Loads bookings via [BookingRepository], filters by [BookingStatus],
/// displays each appointment with [CustomerBookingCard], and supports cancellation.
class CustomerAppointmentsScreen extends ConsumerStatefulWidget {
  const CustomerAppointmentsScreen({
    super.key,
    this.bookingRepository,
    this.initialBookings,
    this.initialCustomerId,
  });

  final BookingRepository? bookingRepository;
  final List<BookingModel>? initialBookings;
  final String? initialCustomerId;

  @override
  ConsumerState<CustomerAppointmentsScreen> createState() => _CustomerAppointmentsScreenState();
}

class _CustomerAppointmentsScreenState extends ConsumerState<CustomerAppointmentsScreen> {
  final _portalRepo = const CustomerPortalRepository();
  late final BookingRepository _repo;

  bool _isLoading = false;
  String? _errorMessage;
  String? _customerId;
  BookingStatus? _filterStatus;
  List<BookingModel> _bookings = [];

  @override
  void initState() {
    super.initState();
    _repo = widget.bookingRepository ?? BookingRepository();
    if (widget.initialBookings != null) {
      _bookings = List.from(widget.initialBookings!);
      _customerId = widget.initialCustomerId;
    } else {
      _loadBookings();
    }
  }

  Future<void> _loadBookings() async {
    final client = CustomerPortalRepository.tryGetClient();
    if (client == null && widget.bookingRepository == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      String? custId = widget.initialCustomerId;
      if (custId == null && client != null) {
        final identity = await _portalRepo.resolveCurrentCustomer(client, ensureRecord: false);
        custId = identity?.id;
      }

      _customerId = custId;
      if (_customerId == null) {
        if (mounted) {
          setState(() {
            _bookings = [];
            _isLoading = false;
          });
        }
        return;
      }

      final loaded = await _repo.fetchCustomerBookings(_customerId!);
      if (mounted) {
        setState(() {
          _bookings = loaded;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _cancelBooking(BookingModel booking) async {
    final dateStr =
        '${booking.bookingDate.year}-${booking.bookingDate.month.toString().padLeft(2, '0')}-${booking.bookingDate.day.toString().padLeft(2, '0')}';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cancel Appointment?'),
        content: Text(
          'Are you sure you want to cancel your ${booking.serviceType} booking scheduled for '
          '$dateStr (${booking.timeSlot})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('KEEP APPOINTMENT'),
          ),
          ElevatedButton(
            key: const Key('confirm-cancel-booking-button'),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('CANCEL BOOKING'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _repo.updateBookingStatus(booking.id, BookingStatus.cancelled);
      await _loadBookings();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Appointment has been cancelled.'),
            backgroundColor: AppColors.warning,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to cancel appointment: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final auth = ref.watch(authNotifierProvider);
    final userName = auth is AuthAuthenticated ? auth.userProfile.fullName : 'User';

    final filtered = _bookings.where((b) {
      return _filterStatus == null || b.status == _filterStatus;
    }).toList();

    return ResponsiveRoleScaffold(
      roleTitle: 'Service Appointments',
      userName: userName,
      userSubtitle: 'Verified Member',
      currentIndex: 2,
      onNavIndexChanged: (index) => RoleNavigation.navigate(
        context,
        RoleNavigation.customerNavItems,
        index,
        currentIndex: 2,
      ),
      navItems: RoleNavigation.customerNavItems,
      telemetryNotice: 'CONNECTED TO PITMATE CLOUD',
      onLogout: () async {
        await ref.read(authNotifierProvider.notifier).signOut();
        if (context.mounted) context.go(RoutePaths.login);
      },
      actions: [
        const NotificationBellButton(),
        IconButton(
          icon: const Icon(Icons.refresh, size: 20),
          onPressed: _loadBookings,
          tooltip: 'Refresh Appointments',
        ),
      ],
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('book-new-appointment-fab'),
        onPressed: () async {
          await context.push(RoutePaths.bookService);
          _loadBookings();
        },
        backgroundColor: AppColors.racingRed,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('BOOK SERVICE'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'YOUR WORKSHOP APPOINTMENTS',
                            style: AppTypography.headlineSmall(color: textColor),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Track booking status, arrival windows, and upcoming pit appointments.',
                            style: AppTypography.bodySmall(
                              color: isDark
                                  ? AppColors.textSecondaryDark
                                  : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      key: const Key('book-new-appointment-btn'),
                      onPressed: () async {
                        await context.push(RoutePaths.bookService);
                        _loadBookings();
                      },
                      icon: const Icon(Icons.calendar_month, size: 18),
                      label: const Text('BOOK NEW SERVICE'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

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
                        TextButton(onPressed: _loadBookings, child: const Text('RETRY')),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                _buildFilterChips(),
                const SizedBox(height: 16),

                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.all(40.0),
                    child: Center(child: CircularProgressIndicator(color: AppColors.accentRed)),
                  )
                else if (filtered.isEmpty)
                  _buildEmptyState(isDark)
                else
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) {
                      final booking = filtered[index];
                      return CustomerBookingCard(
                        booking: booking,
                        onCancelPressed: () => _cancelBooking(booking),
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

  Widget _buildFilterChips() {
    const filters = [
      (null, 'All Appointments'),
      (BookingStatus.pending, 'Pending'),
      (BookingStatus.confirmed, 'Confirmed'),
      (BookingStatus.checked_in, 'Checked In'),
      (BookingStatus.cancelled, 'Cancelled'),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: filters.map((entry) {
        return FilterChip(
          label: Text(entry.$2),
          selected: _filterStatus == entry.$1,
          onSelected: (_) => setState(() => _filterStatus = entry.$1),
        );
      }).toList(),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return PitCard(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_busy,
              size: 40,
              color: isDark ? AppColors.textMutedDark : AppColors.textMutedLight,
            ),
            const SizedBox(height: 12),
            Text(
              _bookings.isEmpty
                  ? 'No service appointments booked yet.'
                  : 'No appointments match the selected filter.',
              style: AppTypography.bodyMedium(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => context.push(RoutePaths.bookService),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('BOOK SERVICE NOW'),
            ),
          ],
        ),
      ),
    );
  }
}
