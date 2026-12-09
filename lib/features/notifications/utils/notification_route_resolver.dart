import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/features/notifications/models/notification_item.dart';

/// Resolves the destination route for a tapped notification.
///
/// Prefers a valid explicit [NotificationItem.routePath] starting with `/`
/// (excluding protocol-relative `//` or bare `/`), falling back to a
/// deterministic `(role, entityType, type)` mapping.
String resolveNotificationRoute(
  NotificationItem item, {
  String? fallbackRole,
}) {
  final explicitRoute = item.routePath;
  if (explicitRoute != null &&
      explicitRoute.startsWith('/') &&
      !explicitRoute.startsWith('//') &&
      explicitRoute.length > 1) {
    return explicitRoute;
  }

  final role = _resolveEffectiveRole(item.role, fallbackRole);
  final entityType = (item.entityType ?? '').trim().toLowerCase();
  final type = item.type.trim().toLowerCase();

  switch (role) {
    case 'admin':
      return _resolveAdminRoute(entityType: entityType, type: type);
    case 'mechanic':
      return _resolveMechanicRoute(entityType: entityType, type: type);
    case 'customer':
    default:
      return _resolveCustomerRoute(entityType: entityType, type: type);
  }
}

String _resolveEffectiveRole(String rawRole, String? fallbackRole) {
  final normalized = rawRole.trim().toLowerCase();
  if (_isSupportedRole(normalized)) return normalized;

  final normalizedFallback = (fallbackRole ?? '').trim().toLowerCase();
  if (_isSupportedRole(normalizedFallback)) return normalizedFallback;

  return 'customer';
}

bool _isSupportedRole(String role) =>
    role == 'admin' || role == 'mechanic' || role == 'customer';

String _resolveAdminRoute({
  required String entityType,
  required String type,
}) {
  if (entityType == 'booking' || type == 'booking') {
    return RoutePaths.adminBookings;
  }
  if (entityType == 'inventory' ||
      entityType == 'part' ||
      type == 'low_stock' ||
      type == 'system') {
    return RoutePaths.adminInventory;
  }
  if (entityType == 'part_request' || type == 'part_request') {
    return RoutePaths.adminPartRequests;
  }
  if (entityType == 'inspection' || type == 'inspection') {
    return RoutePaths.adminInspectionReview;
  }
  if (entityType == 'qc_inspection' || type == 'qc_result') {
    return RoutePaths.adminQualityControl;
  }
  if (entityType == 'invoice' ||
      type == 'invoice_issued' ||
      type == 'invoice' ||
      type == 'payment_received') {
    return RoutePaths.adminInvoices;
  }
  if (entityType == 'estimate' ||
      type == 'estimate_ready' ||
      type == 'authorization_request') {
    return RoutePaths.adminEstimateBuilder;
  }
  if (entityType == 'handover' || type == 'handover_ready') {
    return RoutePaths.adminHandover;
  }
  if (entityType == 'reminder' || type == 'reminder') {
    return RoutePaths.adminReminders;
  }
  if (entityType == 'service_order' ||
      type == 'assignment' ||
      type == 'operational') {
    return RoutePaths.adminWorkshopFloor;
  }
  return RoutePaths.admin;
}

String _resolveMechanicRoute({
  required String entityType,
  required String type,
}) {
  if (entityType == 'inspection' || type == 'inspection') {
    return RoutePaths.mechanicInspection;
  }
  if (entityType == 'part_request' ||
      entityType == 'task' ||
      entityType == 'operation' ||
      type == 'assignment' ||
      type == 'operational') {
    return RoutePaths.mechanicOperation;
  }
  if (entityType == 'earning' ||
      entityType == 'earnings' ||
      entityType == 'compensation' ||
      entityType == 'invoice' ||
      type == 'payment_received' ||
      type == 'earning' ||
      type == 'earnings') {
    return RoutePaths.mechanicEarnings;
  }
  return RoutePaths.mechanic;
}

String _resolveCustomerRoute({
  required String entityType,
  required String type,
}) {
  if (entityType == 'booking' || type == 'booking') {
    return RoutePaths.customerAppointments;
  }
  if (entityType == 'estimate' ||
      type == 'estimate_ready' ||
      type == 'authorization_request') {
    return RoutePaths.customerEstimateApproval;
  }
  if (entityType == 'invoice' ||
      type == 'invoice_issued' ||
      type == 'invoice' ||
      type == 'payment_received') {
    return RoutePaths.customerInvoices;
  }
  if (entityType == 'reminder' || type == 'reminder') {
    return RoutePaths.customerReminders;
  }
  return RoutePaths.customerTracking;
}
