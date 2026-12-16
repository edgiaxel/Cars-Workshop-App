import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Four-metric KPI strip shown at the top of the Admin Bookings screen.
class AdminBookingSummaryStrip extends StatelessWidget {
  const AdminBookingSummaryStrip({
    super.key,
    required this.totalCount,
    required this.pendingCount,
    required this.confirmedCount,
    required this.checkedInCount,
  });

  final int totalCount;
  final int pendingCount;
  final int confirmedCount;
  final int checkedInCount;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    Widget buildKpi(
      String label,
      int value, {
      Color? accentColor,
      Color? valueColor,
    }) {
      return PitCard(
        padding: const EdgeInsets.all(12),
        accentBorderLeft: accentColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.labelSmall(color: mutedColor)),
            const SizedBox(height: 4),
            Text(
              '$value',
              style: AppTypography.headlineLarge(
                color: valueColor ?? textColor,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 600;
        final totalCard = buildKpi('TOTAL BOOKINGS', totalCount);
        final pendingCard = buildKpi(
          'PENDING REVIEW',
          pendingCount,
          accentColor: AppColors.warning,
          valueColor: AppColors.warning,
        );
        final confirmedCard = buildKpi(
          'CONFIRMED',
          confirmedCount,
          accentColor: AppColors.success,
          valueColor: AppColors.success,
        );
        final checkedInCard = buildKpi(
          'CHECKED IN',
          checkedInCount,
          accentColor: AppColors.info,
          valueColor: AppColors.info,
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
    );
  }
}

/// Actionable card displaying a single customer booking and workflow actions.
///
/// Pending and rescheduled bookings must be verified before intake check-in is
/// unlocked. Checked-in bookings shortcut directly to the Workshop Floor.
class AdminBookingRowCard extends StatelessWidget {
  const AdminBookingRowCard({
    super.key,
    required this.booking,
    required this.onConfirm,
    required this.onReject,
    required this.onReschedule,
    required this.onIntakeCheckIn,
    required this.onViewFloor,
  });

  final BookingModel booking;
  final VoidCallback onConfirm;
  final VoidCallback onReject;
  final VoidCallback onReschedule;
  final VoidCallback onIntakeCheckIn;
  final VoidCallback onViewFloor;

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
        return StatusBadge.success(
          'CONFIRMED',
          icon: Icons.check_circle_outline,
        );
      case BookingStatus.pending:
        return StatusBadge.warning(
          'PENDING REVIEW',
          icon: Icons.hourglass_top,
        );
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor =
        isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final mutedColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final isPending = booking.status == BookingStatus.pending;
    final isRescheduled = booking.status == BookingStatus.rescheduled;
    final isConfirmed = booking.status == BookingStatus.confirmed;
    final isCheckedIn = booking.status == BookingStatus.checked_in;
    final canApproveOrReject = isPending || isRescheduled;
    final canIntake = isConfirmed;

    final formattedDate =
        '${booking.bookingDate.year}-${booking.bookingDate.month.toString().padLeft(2, '0')}-${booking.bookingDate.day.toString().padLeft(2, '0')}';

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
                child: const Icon(
                  Icons.person,
                  size: 20,
                  color: AppColors.accentRed,
                ),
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.plateBackground,
                              borderRadius: AppSpacing.roundedSmall,
                              border: Border.all(
                                color: AppColors.borderStrongDark,
                                width: 1.0,
                              ),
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
                      style: AppTypography.bodySmall(color: mutedColor),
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
              color: isDark
                  ? AppColors.surfaceElevatedDark
                  : AppColors.surfaceElevatedLight,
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
                      const Icon(
                        Icons.calendar_month,
                        size: 16,
                        color: AppColors.accentRed,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        formattedDate,
                        style: AppTypography.telemetrySmall(
                          color: textColor,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 16,
                        color: AppColors.info,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        booking.timeSlot,
                        style: AppTypography.telemetrySmall(color: mutedColor),
                      ),
                    ],
                  ),
                  Text(
                    booking.serviceType.toUpperCase(),
                    style: AppTypography.labelMedium(
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w700,
                    ),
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
                KeyedSubtree(
                  key: Key('booking-template-pill-${booking.id}'),
                  child: StatusBadge.info(
                    booking.serviceTemplateName!.trim(),
                    icon: Icons.layers_outlined,
                  ),
                ),
              ],
            ),
          ],
          if (booking.customerNotes != null &&
              booking.customerNotes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Complaint: ${booking.customerNotes}',
              style: AppTypography.bodySmall(color: mutedColor),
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
                  onPressed: onReject,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('REJECT'),
                ),
                OutlinedButton.icon(
                  key: Key('reschedule-booking-btn-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: onReschedule,
                  icon: const Icon(Icons.edit_calendar, size: 16),
                  label: const Text('RESCHEDULE'),
                ),
                ElevatedButton.icon(
                  key: Key('approve-booking-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.success,
                  ),
                  onPressed: onConfirm,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('VERIFY / CONFIRM'),
                ),
              ],
              if (isConfirmed)
                OutlinedButton.icon(
                  key: Key('reschedule-confirmed-btn-${booking.id}'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                  ),
                  onPressed: onReschedule,
                  icon: const Icon(Icons.edit_calendar, size: 16),
                  label: const Text('RESCHEDULE'),
                ),
              if (canIntake)
                ElevatedButton.icon(
                  key: Key('intake-checkin-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.racingRed,
                  ),
                  onPressed: onIntakeCheckIn,
                  icon: const Icon(Icons.login, size: 16),
                  label: const Text('INTAKE CHECK-IN'),
                ),
              if (isCheckedIn)
                ElevatedButton.icon(
                  key: Key('view-floor-btn-${booking.id}'),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    backgroundColor: AppColors.info,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onViewFloor,
                  icon: const Icon(Icons.garage_outlined, size: 16),
                  label: const Text('VIEW FLOOR'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
