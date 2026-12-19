import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pitmate/app/router/route_paths.dart';
import 'package:pitmate/shared/widgets/responsive_role_scaffold.dart';

/// Centralized navigation menu definitions for Admin, Mechanic, and Customer roles.
///
/// To add or rename a sidebar/drawer item: edit [adminNavItems], [mechanicNavItems],
/// or [customerNavItems]. Mobile bottom bars are capped at 4 items via
/// [adminMobileNavItems] and [customerMobileNavItems] to avoid overflow on small screens.
class RoleNavigation {
  const RoleNavigation._();

  /// Canonical navigation items for Workshop Admin role (14 items).
  static const List<RoleNavItem> adminNavItems = [
    RoleNavItem(
      label: 'Workshop Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      path: RoutePaths.admin,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Customers & Fleet',
      icon: Icons.people_outline,
      selectedIcon: Icons.people,
      path: RoutePaths.adminCustomers,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Workshop Floor',
      icon: Icons.garage_outlined,
      selectedIcon: Icons.garage,
      path: RoutePaths.adminWorkshopFloor,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Bay Schedule & Bookings',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      path: RoutePaths.adminBookings,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Inspection Review',
      icon: Icons.assignment_outlined,
      selectedIcon: Icons.assignment,
      path: RoutePaths.adminInspectionReview,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Estimates & Approvals',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      path: RoutePaths.adminEstimateBuilder,
      section: 'OPERATIONS',
    ),
    RoleNavItem(
      label: 'Inventory & Stock',
      icon: Icons.inventory_2_outlined,
      selectedIcon: Icons.inventory_2,
      path: RoutePaths.adminInventory,
      section: 'INVENTORY & FLOOR',
    ),
    RoleNavItem(
      label: 'Part Requests',
      icon: Icons.handyman_outlined,
      selectedIcon: Icons.handyman,
      path: RoutePaths.adminPartRequests,
      section: 'INVENTORY & FLOOR',
    ),
    RoleNavItem(
      label: 'Compensation',
      icon: Icons.payments_outlined,
      selectedIcon: Icons.payments,
      path: RoutePaths.adminCompensation,
      section: 'INVENTORY & FLOOR',
    ),
    RoleNavItem(
      label: 'Quality Control',
      icon: Icons.fact_check_outlined,
      selectedIcon: Icons.fact_check,
      path: RoutePaths.adminQualityControl,
      section: 'FINANCE & DELIVERY',
    ),
    RoleNavItem(
      label: 'Invoices & Billing',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      path: RoutePaths.adminInvoices,
      section: 'FINANCE & DELIVERY',
    ),
    RoleNavItem(
      label: 'Vehicle Handover',
      icon: Icons.key_outlined,
      selectedIcon: Icons.key,
      path: RoutePaths.adminHandover,
      section: 'FINANCE & DELIVERY',
    ),
    RoleNavItem(
      label: 'Reports & Analytics',
      icon: Icons.analytics_outlined,
      selectedIcon: Icons.analytics,
      path: RoutePaths.adminReports,
      section: 'INSIGHTS & CATALOG',
    ),
    RoleNavItem(
      label: 'Service Reminders',
      icon: Icons.notifications_active_outlined,
      selectedIcon: Icons.notifications_active,
      path: RoutePaths.adminReminders,
      section: 'INSIGHTS & CATALOG',
    ),
    RoleNavItem(
      label: 'Service Catalog',
      icon: Icons.layers_outlined,
      selectedIcon: Icons.layers,
      path: RoutePaths.adminServiceCatalog,
      section: 'INSIGHTS & CATALOG',
    ),
    RoleNavItem(
      label: 'Inventory Code',
      icon: Icons.layers_outlined,
      selectedIcon: Icons.layers,
      path: RoutePaths.adminInventoryCode,
      section: 'INSIGHTS & CATALOG',
    ),
  ];

  /// Canonical mobile bottom navigation items for Workshop Admin role (maximum 4 items).
  static const List<RoleNavItem> adminMobileNavItems = [
    RoleNavItem(
      label: 'Overview',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      path: RoutePaths.admin,
    ),
    RoleNavItem(
      label: 'Floor',
      icon: Icons.garage_outlined,
      selectedIcon: Icons.garage,
      path: RoutePaths.adminWorkshopFloor,
    ),
    RoleNavItem(
      label: 'Bookings',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      path: RoutePaths.adminBookings,
    ),
    RoleNavItem(
      label: 'Invoices',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      path: RoutePaths.adminInvoices,
    ),
  ];

  /// Canonical navigation items for Mechanic role (4 items).
  static const List<RoleNavItem> mechanicNavItems = [
    RoleNavItem(
      label: 'My Work',
      icon: Icons.assignment_outlined,
      selectedIcon: Icons.assignment,
      path: RoutePaths.mechanic,
    ),
    RoleNavItem(
      label: 'Active Workspace',
      icon: Icons.precision_manufacturing_outlined,
      selectedIcon: Icons.precision_manufacturing,
      path: RoutePaths.mechanicOperation,
    ),
    RoleNavItem(
      label: 'Vehicle Inspection',
      icon: Icons.car_repair_outlined,
      selectedIcon: Icons.car_repair,
      path: RoutePaths.mechanicInspection,
    ),
    RoleNavItem(
      label: 'My Earnings',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      path: RoutePaths.mechanicEarnings,
    ),
  ];

  /// Canonical navigation items for Customer role (4 items).
  static const List<RoleNavItem> customerNavItems = [
    RoleNavItem(
      label: 'My Garage',
      icon: Icons.garage_outlined,
      selectedIcon: Icons.garage,
      path: RoutePaths.customerGarage,
    ),
    RoleNavItem(
      label: 'Book Service',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      path: RoutePaths.bookService,
    ),
    RoleNavItem(
      label: 'Appointments',
      icon: Icons.assignment_outlined,
      selectedIcon: Icons.assignment,
      path: RoutePaths.customerAppointments,
    ),
    RoleNavItem(
      label: 'Estimates & Approval',
      icon: Icons.receipt_long_outlined,
      selectedIcon: Icons.receipt_long,
      path: RoutePaths.customerEstimateApproval,
    ),
    RoleNavItem(
      label: 'Invoices & Payments',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      path: RoutePaths.customerInvoices,
    ),
    RoleNavItem(
      label: 'Live Tracking',
      icon: Icons.timeline_outlined,
      selectedIcon: Icons.timeline,
      path: RoutePaths.customerTracking,
    ),
    RoleNavItem(
      label: 'Maintenance Reminders',
      icon: Icons.notifications_active_outlined,
      selectedIcon: Icons.notifications_active,
      path: RoutePaths.customerReminders,
    ),
  ];

  /// Canonical mobile bottom navigation items for Customer role (maximum 4 items).
  static const List<RoleNavItem> customerMobileNavItems = [
    RoleNavItem(
      label: 'Garage',
      icon: Icons.garage_outlined,
      selectedIcon: Icons.garage,
      path: RoutePaths.customerGarage,
    ),
    RoleNavItem(
      label: 'Book',
      icon: Icons.calendar_month_outlined,
      selectedIcon: Icons.calendar_month,
      path: RoutePaths.bookService,
    ),
    RoleNavItem(
      label: 'Tracking',
      icon: Icons.timeline_outlined,
      selectedIcon: Icons.timeline,
      path: RoutePaths.customerTracking,
    ),
    RoleNavItem(
      label: 'Invoices',
      icon: Icons.account_balance_wallet_outlined,
      selectedIcon: Icons.account_balance_wallet,
      path: RoutePaths.customerInvoices,
    ),
  ];

  /// Centralized router navigation handler.
  ///
  /// Navigates to [items[targetIndex].path] if valid and different from [currentIndex].
  static void navigate(
    BuildContext context,
    List<RoleNavItem> items,
    int targetIndex, {
    int? currentIndex,
  }) {
    if (targetIndex < 0 || targetIndex >= items.length) return;
    if (currentIndex != null && targetIndex == currentIndex) return;

    final item = items[targetIndex];
    if (item.path != null && item.path!.isNotEmpty) {
      context.go(item.path!);
    }
  }
}
