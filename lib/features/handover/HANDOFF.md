# PitMate Milestone M8 Handoff: QC, Handover, Reports, Reminders & Customer Portal

> **Worktree:** 4 (`feature/m8-qc-handover-reports-customer`)  
> **Scope:** Quality Control, Vehicle Handover, Workshop Reports, Maintenance Reminders, Customer Live Tracking & Customer Garage / Estimates  
> **Status:** Complete & Verified (static analysis + unit/widget suite)  
> **Date:** 2026-12-02

---

## 1. Strict Boundary Compliance

All changes were strictly scoped to the assigned feature folders and matching test folders:
- `lib/features/quality_control/` (`test/widget/quality_control/`)
- `lib/features/handover/` (`test/unit/handover/`, `test/widget/handover/`)
- `lib/features/reports/` (`test/unit/reports/`, `test/widget/reports/`)
- `lib/features/reminders/` (`test/widget/reminders/`)
- `lib/features/customer_tracking/` (`test/unit/customer_tracking/`, `test/widget/customer_tracking/`)
- `lib/features/customers/` (`test/widget/customers/`)

Zero edits were made to `app_router.dart`, `role_navigation.dart`, `pitmate_theme.dart`, `pubspec.yaml`, `supabase/migrations/`, `docs/MILESTONE.md`, or any other feature folder.

---

## 2. Summary of M8 Changes

### A. Quality Control (`lib/features/quality_control/`)
- Added `NotificationBellButton()` to `AdminQcScreen` `ResponsiveRoleScaffold` actions.
- Added `PASS ALL 5 CHECKS` button (`Key('btn_qc_pass_all')`) to mark all 5 QC checklist items as passed in one action before clicking `PASS QUALITY CONTROL`.
- Kept `FAIL & RETURN TO REPAIR` (rework dialog with mandatory correction notes via `returnToRepairFromQc`) and `PASS QUALITY CONTROL` inside a responsive `Wrap` bar with >= 44px touch targets.
- Added a confirmation SnackBar with quick GoRouter action `GO TO INVOICES` (`RoutePaths.adminInvoices`) when QC passes.

### B. Vehicle Handover (`lib/features/handover/`)
- **Repository (`HandoverRepository`)**:
  - Removed fragile PostgREST nested alias join (`responsible_admin:responsible_admin_id(full_name)`) from `recordVehicleHandover` and `fetchHandoverByOrderId` so handover completion never fails during post-RPC read-back.
  - Added defensive `_resolveAdminName` profile lookup and fallback model construction if post-RPC table select returns null.
- **Models (`HandoverOrderCandidate`)**:
  - Updated `HandoverOrderCandidate.fromJson` to select the first invoice where `status != 'cancelled'` instead of blindly picking `rawInvoices.first`.
  - Separated `hasInvoice` (`activeInvoice != null`) from `isPaid` (`hasInvoice && outstandingBalanceCents <= 0`).
- **UI (`AdminHandoverScreen`)**:
  - Added `NotificationBellButton()` to `ResponsiveRoleScaffold` actions.
  - Rendered an explicit `"NO INVOICE ISSUED YET"` warning banner with `"GO TO INVOICES"` button (`context.go(RoutePaths.adminInvoices)`) when `!candidate.hasInvoice`.
  - Rendered an unpaid balance banner with `"GO TO INVOICES"` button and `"Release with unpaid balance (Tempo)"` override checkbox (`Key('chk_handover_unpaid_override')`) + reason input (`Key('input_handover_override_reason')`) when `candidate.hasInvoice && !candidate.isPaid`.
  - Upgraded the completion CTA to `COMPLETE HANDOVER & FINISH SERVICE` (`Key('btn_complete_handover')`, >= 50px height, high contrast), enabled once all 4 physical handover checklist items are verified and payment/override condition is satisfied.
  - On handover completion, reloads both Ready Queue and Handover History, auto-switches to the `Handover History` tab (`index 1`), and shows a SnackBar confirming handover completion, bay release, and maintenance reminders generation.

### C. Workshop Reports (`lib/features/reports/`)
- **Models (`workshop_metrics_model.dart`)**: Added `CompletedOrderSummary` and parsed `completed_orders` lists on both `WorkshopDailyMetrics` and `WorkshopMonthlyMetrics`.
- **Repository (`ReportsRepository`)**: Added `_jakartaToday()` (UTC+7 / WIB) default date calculation for `fetchDailyMetrics` and `fetchMonthlyMetrics`.
- **UI (`AdminReportsScreen`)**:
  - Added `< / Today / >` (`btn_daily_prev_day`, `btn_daily_today`, `btn_daily_next_day`) date switcher in Daily Operations and `< / Current Month / >` (`btn_monthly_prev_month`, `btn_monthly_current_month`, `btn_monthly_next_month`) month switcher in Monthly Financials.
  - Added `"COMPLETED & HANDED OVER ORDERS"` (`daily_completed_orders_section`, `monthly_completed_orders_section`) in both tabs using `CurrencyFormatter.formatIdr` on integer cents, with empty states and mobile-safe `Wrap` / `LayoutBuilder` layouts.

### D. Maintenance Reminders (`lib/features/reminders/`)
- **Models & Repository (`maintenance_reminder.dart`, `ReminderRepository`)**:
  - Added `ReminderVehicleOption`, `ReminderCustomerOption`, and `ReminderOrderOption`.
  - Added `createMaintenanceReminder(...)` calling RPC `create_maintenance_reminder`.
  - Added `fetchCustomersWithVehicles()`, `fetchCompletedOrdersForReminders()`, and `generateServiceOrderReminders(...)`.
  - Added automatic `ensure_customer_record()` RPC self-healing inside `getCurrentCustomerId()`.
- **Admin & Customer Screens (`AdminRemindersScreen`, `CustomerRemindersScreen`)**:
  - Added `NEW REMINDER` button (`Key('btn_admin_new_reminder')`) opening a dialog to select Customer -> Vehicle -> Type (`scheduled_date`, `mileage_odometer`, `seasonal`, `inspection_followup`) -> Title -> Due Date / Due Mileage -> Notes.
  - Wired `GENERATE FROM ORDER` button (`Key('btn_admin_generate_from_order')`) dialog backed by `fetchCompletedOrdersForReminders()` and `generateServiceOrderReminders(...)`, alongside `PROCESS DUE`.
  - Updated `CustomerRemindersScreen` so non-dismissed reminders display `BOOK SERVICE` (`/customer/book-service`) and `DISMISS` inside responsive `Wrap` rows (>= 44px button height).

### E. Live Tracking, Garage & Estimates (`lib/features/customer_tracking/`, `lib/features/customers/`)
- **Customer Tracking (`CustomerTrackingRepository`, `CustomerTrackingSummary`, `CustomerServiceOrderHistoryItem`, `CustomerTrackingScreen`)**:
  - Added `fetchCustomerServiceHistory(String customerId)` querying customer service orders (`completed` / `closed` history) with vehicle info and latest non-cancelled invoice.
  - Added `ensure_customer_record()` RPC fallback in `getCurrentCustomerId()`.
  - Added multi-order selector chips (`Key('tracking_multi_order_selector')`) when more than 1 order exists so customers can inspect any active or past order.
  - Always renders `"COMPLETED SERVICE HISTORY"` (`Key('completed_service_history_section')`) at the bottom of Live Tracking even with no active repair, including `INSPECT PROGRESS` and `VIEW INVOICE` (`/customer/invoices`).
- **Customer Garage (`CustomerGarageScreen`)**:
  - Automatically calls `ensure_customer_record()` RPC when customer profile lookup returns null before showing empty/error state or saving a new vehicle.
  - Surfaces structured `PostgrestException` feedback (such as duplicate plate SQLSTATE `23505`) and fixes 375px overflow on `StatusBadge` and action rows (>= 44px touch targets).
- **Customer Estimate Approval (`CustomerEstimateApprovalScreen`)**:
  - Added `ensure_customer_record()` fallback, dynamic workshop/inferred PPN `%` label (`PPN (11% TAX)` at 11%), responsive `LayoutBuilder` layout for cost/action sections at 375px, and controller lifecycle cleanup in `_RejectEstimateDialog`.

---

## 3. Exported Entry Points

### Quality Control
- `lib/features/quality_control/presentation/admin_qc_screen.dart`: `AdminQcScreen` (`RoutePaths.adminQualityControl` / `/admin/quality-control`)
- `lib/features/quality_control/data/repositories/qc_repository.dart`: `IQcRepository`, `QcRepository`, `qcRepositoryProvider`
- `lib/features/quality_control/data/models/qc_inspection_model.dart`: `QcStatus`, `QcChecklistItemModel`, `QcInspectionModel`

### Vehicle Handover
- `lib/features/handover/presentation/admin_handover_screen.dart`: `AdminHandoverScreen` (`RoutePaths.adminHandover` / `/admin/handover`)
- `lib/features/handover/data/repositories/handover_repository.dart`: `IHandoverRepository`, `HandoverRepository`, `handoverRepositoryProvider`
- `lib/features/handover/data/models/vehicle_handover_model.dart`: `HandoverChecklist`, `VehicleHandoverModel`, `HandoverOrderCandidate`

### Reports
- `lib/features/reports/presentation/admin_reports_screen.dart`: `AdminReportsScreen` (`RoutePaths.adminReports` / `/admin/reports`)
- `lib/features/reports/data/reports_repository.dart`: `ReportsRepository`, `reportsRepositoryProvider`
- `lib/features/reports/models/workshop_metrics_model.dart`: `CompletedOrderSummary`, `WorkshopDailyMetrics`, `TopPartMetric`, `MechanicWorkloadMetric`, `WorkshopMonthlyMetrics`

### Reminders
- `lib/features/reminders/presentation/admin_reminders_screen.dart`: `AdminRemindersScreen` (`RoutePaths.adminReminders` / `/admin/reminders`)
- `lib/features/reminders/presentation/customer_reminders_screen.dart`: `CustomerRemindersScreen` (`RoutePaths.customerReminders` / `/customer/reminders`), `reminderRepositoryProvider`
- `lib/features/reminders/data/reminder_repository.dart`: `ReminderRepository`
- `lib/features/reminders/models/maintenance_reminder.dart`: `MaintenanceReminder`, `ReminderVehicleOption`, `ReminderCustomerOption`, `ReminderOrderOption`

### Customer Tracking & Customers
- `lib/features/customer_tracking/presentation/customer_tracking_screen.dart`: `CustomerTrackingScreen` (`RoutePaths.customerTracking` / `/customer/tracking`), `customerTrackingRepositoryProvider`
- `lib/features/customer_tracking/data/customer_tracking_repository.dart`: `CustomerTrackingRepository`
- `lib/features/customer_tracking/models/customer_tracking_model.dart`: `TrackingTimelineStage`, `TrackingTaskItem`, `TrackingFindingItem`, `CustomerTrackingSummary`, `CustomerServiceOrderHistoryItem`
- `lib/features/customers/presentation/customer_garage_screen.dart`: `CustomerGarageScreen` (`RoutePaths.customerGarage` / `/customer/garage`)
- `lib/features/customers/presentation/customer_estimate_approval_screen.dart`: `CustomerEstimateApprovalScreen` (`RoutePaths.customerEstimateApproval` / `/customer/estimates`)
- `lib/features/customers/models/customer_vehicle.dart`: `CustomerVehicle`, `VehicleStatus`

---

## 4. Files Modified

### Source Files
- `lib/features/quality_control/presentation/admin_qc_screen.dart`
- `lib/features/handover/data/models/vehicle_handover_model.dart`
- `lib/features/handover/data/repositories/handover_repository.dart`
- `lib/features/handover/presentation/admin_handover_screen.dart`
- `lib/features/handover/HANDOFF.md`
- `lib/features/reports/models/workshop_metrics_model.dart`
- `lib/features/reports/data/reports_repository.dart`
- `lib/features/reports/presentation/admin_reports_screen.dart`
- `lib/features/reminders/models/maintenance_reminder.dart`
- `lib/features/reminders/data/reminder_repository.dart`
- `lib/features/reminders/presentation/admin_reminders_screen.dart`
- `lib/features/reminders/presentation/customer_reminders_screen.dart`
- `lib/features/customer_tracking/models/customer_tracking_model.dart`
- `lib/features/customer_tracking/data/customer_tracking_repository.dart`
- `lib/features/customer_tracking/presentation/customer_tracking_screen.dart`
- `lib/features/customers/presentation/customer_garage_screen.dart`
- `lib/features/customers/presentation/customer_estimate_approval_screen.dart`

### Test Files
- `test/unit/handover/handover_model_test.dart`
- `test/unit/reports/workshop_metrics_model_test.dart`
- `test/unit/customer_tracking/customer_tracking_model_test.dart`
- `test/widget/quality_control/admin_qc_screen_test.dart`
- `test/widget/handover/admin_handover_screen_test.dart`
- `test/widget/reports/admin_reports_screen_test.dart`
- `test/widget/reminders/admin_reminders_screen_test.dart`
- `test/widget/reminders/customer_reminders_screen_test.dart`
- `test/widget/customer_tracking/customer_tracking_screen_test.dart`
- `test/widget/customers/customer_garage_test.dart`
- `test/widget/customers/customer_estimate_approval_test.dart`

---

## 5. Verification

```bash
flutter analyze
# No issues found!

flutter test \
  test/widget/quality_control test/widget/handover test/widget/reports \
  test/widget/reminders test/widget/customer_tracking test/widget/customers \
  test/unit/handover test/unit/reports test/unit/customer_tracking \
  test/unit/quality_control test/unit/reminders
# All tests passed! (62/62)
```

Live Supabase RPC interactions (`record_vehicle_handover`, `create_maintenance_reminder`, `ensure_customer_record`, `get_workshop_daily_metrics`, `get_workshop_monthly_metrics`, etc.) were verified against SQL schemas and migrations (`20261202000000_m8_refinements_invoice_export_and_lifecycle.sql`); unit and widget suites executed with fake repository implementations.
