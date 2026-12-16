import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';
import 'package:pitmate/features/bookings/data/models/booking_model.dart';
import 'package:pitmate/shared/widgets/pit_card.dart';
import 'package:pitmate/shared/widgets/status_badge.dart';

/// Card displaying one customer booking with status badge, schedule, notes, and actions.
class CustomerBookingCard extends StatelessWidget {
  const CustomerBookingCard({
    super.key,
    required this.booking,
    required this.onCancelPressed,
  });

  final BookingModel booking;
  final VoidCallback onCancelPressed;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? AppColors.textPrimaryDark : AppColors.graphitePrimary;
    final secondaryText = isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    final canCancel = booking.status == BookingStatus.pending ||
        booking.status == BookingStatus.confirmed ||
        booking.status == BookingStatus.rescheduled;
    final isCheckedIn = booking.status == BookingStatus.checked_in;

    String? helperLabel;
    Color helperColor = secondaryText;
    if (booking.status == BookingStatus.pending) {
      helperLabel = 'Awaiting workshop verification';
      helperColor = isDark ? AppColors.warningDark : AppColors.warning;
    } else if (booking.status == BookingStatus.confirmed) {
      helperLabel = 'Verified - Bring vehicle at scheduled time';
      helperColor = isDark ? AppColors.successDark : AppColors.success;
    }

    final formattedDate =
        '${booking.bookingDate.year}-${booking.bookingDate.month.toString().padLeft(2, '0')}-${booking.bookingDate.day.toString().padLeft(2, '0')}';

    return PitCard(
      accentBorderLeft: _statusAccent(booking.status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.build_circle, size: 20, color: AppColors.accentRed),
                  const SizedBox(width: 8),
                  Text(
                    booking.serviceType.toUpperCase(),
                    style: AppTypography.headlineSmall(color: textColor),
                  ),
                ],
              ),
              _statusBadge(booking.status),
            ],
          ),
          if (helperLabel != null) ...[
            const SizedBox(height: 6),
            Text(
              helperLabel,
              key: Key('booking-helper-label-${booking.id}'),
              style: AppTypography.bodySmall(color: helperColor, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.calendar_today, size: 14, color: AppColors.accentRed),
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
                  const Icon(Icons.access_time, size: 14, color: AppColors.info),
                  const SizedBox(width: 6),
                  Text(
                    booking.timeSlot,
                    style: AppTypography.telemetrySmall(color: secondaryText),
                  ),
                ],
              ),
              if (booking.vehiclePlate != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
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
          const SizedBox(height: 8),
          Text(
            booking.vehicleDescription,
            style: AppTypography.labelLarge(color: textColor, fontWeight: FontWeight.w700),
          ),
          if (booking.customerNotes != null && booking.customerNotes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isDark ? AppColors.surfaceElevatedDark : AppColors.surfaceElevatedLight,
                borderRadius: AppSpacing.roundedSmall,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.notes, size: 14, color: AppColors.textSecondaryLight),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      booking.customerNotes!,
                      style: AppTypography.bodySmall(color: secondaryText),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (booking.adminNotes != null && booking.adminNotes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.1),
                borderRadius: AppSpacing.roundedSmall,
                border: Border.all(color: AppColors.warning.withValues(alpha: 0.2)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.admin_panel_settings, size: 14, color: AppColors.warning),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Workshop Note: ${booking.adminNotes!}',
                      style: AppTypography.bodySmall(color: AppColors.warning),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (canCancel || isCheckedIn) ...[
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (isCheckedIn)
                  ElevatedButton.icon(
                    key: Key('view-tracker-btn-${booking.id}'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.info,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: () => context.go(RoutePaths.customerTracking),
                    icon: const Icon(Icons.timeline, size: 16),
                    label: const Text('VIEW REPAIR TRACKER'),
                  ),
                if (canCancel)
                  OutlinedButton.icon(
                    key: Key('cancel-booking-btn-${booking.id}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      minimumSize: const Size(0, 44),
                    ),
                    onPressed: onCancelPressed,
                    icon: const Icon(Icons.cancel_outlined, size: 16),
                    label: const Text('CANCEL APPOINTMENT'),
                  ),
              ],
            ),
          ],
        ],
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
}
