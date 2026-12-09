import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';

/// Shared WCAG AA color tokens and presentation helpers for notification UI.
class NotificationUiTokens {
  const NotificationUiTokens._();

  static const Color lightTitle = Color(0xFF151920);
  static const Color lightMutedText = Color(0xFF535961);
  static const Color lightWarning = Color(0xFF9A6210);
}

/// Returns the category icon for a notification [type].
IconData iconForNotificationType(String type) {
  switch (type) {
    case 'operational':
    case 'assignment':
      return Icons.handyman_outlined;
    case 'authorization_request':
    case 'estimate_ready':
      return Icons.receipt_long_outlined;
    case 'qc_result':
      return Icons.fact_check_outlined;
    case 'invoice':
    case 'invoice_issued':
    case 'payment_received':
      return Icons.payments_outlined;
    case 'handover_ready':
      return Icons.key_outlined;
    case 'reminder':
      return Icons.alarm_outlined;
    case 'system':
      return Icons.inventory_2_outlined;
    case 'service_update':
    case 'service_status':
    default:
      return Icons.directions_car_outlined;
  }
}

/// Returns a WCAG AA semantic accent color for [type] in light or dark mode.
Color accentColorForNotificationType(String type, {required bool isDark}) {
  switch (type) {
    case 'qc_result':
    case 'payment_received':
    case 'handover_ready':
      return isDark ? AppColors.successDark : AppColors.success;
    case 'reminder':
    case 'authorization_request':
    case 'estimate_ready':
      return isDark ? AppColors.warningDark : NotificationUiTokens.lightWarning;
    case 'operational':
    case 'assignment':
    case 'invoice':
    case 'invoice_issued':
    case 'system':
      return isDark ? AppColors.dangerDark : AppColors.racingRed;
    case 'service_update':
    case 'service_status':
    default:
      return isDark ? AppColors.infoDark : AppColors.info;
  }
}

/// Formats [dt] into a concise relative timestamp relative to [now].
String formatNotificationRelativeTime(DateTime dt, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final diff = reference.difference(dt);
  if (diff.inSeconds < 60) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  return '${dt.day}/${dt.month}/${dt.year}';
}
