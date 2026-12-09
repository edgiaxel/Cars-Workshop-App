# PitMate — Changelog

All notable changes to PitMate are documented here.

This changelog follows a simplified Keep a Changelog structure.

Version numbers follow semantic versioning where practical.

## Status Definitions

- **Added:** New functionality.
- **Changed:** Modification to existing functionality.
- **Fixed:** Bug fixes.
- **Removed:** Removed functionality.
- **Security:** Security-related improvements.
- **Infrastructure:** Build, environment, database or tooling changes.
- **Documentation:** Documentation changes.

Only record meaningful changes.

Do not record planned functionality as completed.

---

# [1.9.0-m10] - 2026-12-09

### Added
- **Live Top-Popup Notifications & Complete Lifecycle Route Coverage (`lib/features/notifications/`):**
  - Added `REPLICA IDENTITY FULL` on `public.notifications`, `trg_notify_booking_events` trigger covering booking creation/approval/cancellation/check-in, and deep-link `metadata.route` payloads across workflow RPCs (`supabase/migrations/20261209100000_m10_realtime_notifications_and_dynamic_templates.sql`).
  - Added strict `user_id` scoping + `subscribeToInserts` in `NotificationRepository`, FIFO 2-banner popup queue + `realtimeEventVersion` reactive refresh counter in `NotificationsNotifier`, `RealtimeNotificationOverlay` top floating toast banner with tap-to-navigate (`appRouter.go`) + reduced motion + 44px+ dismiss target, and `notification_route_resolver.dart` + `notification_presentation.dart`.
  - Wired `realtimeEventVersion` silent auto-refresh listeners across Admin (`AdminOverviewScreen`, `AdminWorkshopFloorScreen`, `AdminBookingsScreen`, `AdminInspectionReviewScreen`, `AdminQcScreen`, `AdminInvoicesScreen`, `AdminServiceCatalogScreen`), Mechanic (`MechanicHomeScreen`, `OperationWorkspaceScreen`), and Customer (`CustomerTrackingScreen`, `CustomerInvoicesScreen`) screens.
- **Dynamic Service Templates, Packages & Custom Workflows (`lib/features/service_templates/`, Admin, Mechanic, Customer):**
  - Added `public.service_templates` catalog with 11 seeded templates/packages (`TPL-OIL`, `TPL-BRAKE`, `TPL-TIRE`, `TPL-GEN-PART`, `TPL-MAINT`, `TPL-CLEANUP`, `PKG-TUNEUP`, `PKG-FULL-BRAKE`, `PKG-4-TIRES`, `PKG-ENGINE-SWAP`, `TPL-FULL-INSPECT`) and RPCs `upsert_service_template`, `toggle_service_template_active`, `update_inspection_checklist_schema`, and `add_qc_checklist_item`.
  - Added `AdminServiceCatalogScreen` (`/admin/service-catalog`) for creating, editing, and toggling active service templates and packages.
  - Added dynamic template/package selection in `CustomerIntakeModal`, `BookServiceScreen`, `AdminBookingsScreen`, 1-click template defaults in `AdminEstimateBuilderScreen` & `DispatchOperationsModal`, scoped `InspectionWorkspaceScreen` (`MARK ALL N ITEMS GOOD` + `Customize Checklist` modal for runtime template switching/merging and `+ Add Custom Check`), and dynamic scoped `AdminQcScreen` (`PASS ALL N CHECKS` + `+ Custom QC Check`).

### Fixed
- Fixed horizontal overflow of bay badge + booking/template pills on narrow mobile cards in `AdminQcScreen` queue items (`Flexible` + spacer).

### Verification
- `flutter analyze --no-pub --no-fatal-infos`: 0 errors/warnings (exit code `0`).
- `flutter test --no-pub -r compact`: `349/349` tests passed (`00:49 +349: All tests passed!`).
- Live Playwright E2E (`test_e2e/m10_notifications_and_templates_e2e_test.js`): `3/3` M10 E2E flows passing against `http://127.0.0.1:3000` + live Supabase PostgreSQL/Realtime (`0` console/page errors, `0` horizontal overflows across `320/375/768/1280` x `light/dark`).

---

# [1.8.0-m9] — 2026-12-09

### Added
- **PostgreSQL Lifecycle State Guards & Floor Coordination (`supabase/migrations/20261209000000_m9_lifecycle_guards_and_floor_coordination.sql`):**
  - Hardened all 18 workshop workflow RPCs (`create_service_order_intake`, `assign_inspection_mechanic`, `claim_inspection`, `submit_inspection`, `publish_estimate_to_customer`, `authorize_estimate_items`, `dispatch_order_operations`, `start_task_operation`, `complete_task_operation`, `request_task_assistance`, `resolve_task_assistance`, `report_additional_finding`, `update_additional_finding_status`, `request_part_for_task`, `fulfill_part_request`, `reject_part_request`, `consume_and_return_parts`, `get_customer_service_tracking`).
  - Added supplementary estimate discovery fields (`has_pending_estimate`, `pending_estimate_id`, `pending_estimate_is_supplementary`) to `get_customer_service_tracking`.
- **Admin Floor Operations & Lifecycle Guard UI (`lib/features/admin/`, `lib/features/quality_control/`):**
  - Enforced booking verification before check-in on `AdminBookingsScreen` and `CustomerIntakeModal`, plus inspection mechanic assignment at intake (`ASSIGN INSPECTION MECHANIC`) and on `AdminInspectionReviewScreen` (`ASSIGN MECHANIC`).
  - Added `Floor Assistance Requests` (`ASSIGN HELPER`, `MARK RESOLVED`), `Active Additional Findings` (`MARK REVIEWED`, `OPEN REVIEW / ESTIMATE`, `DISMISS`), and live `DISPATCH SUPPLEMENTARY` vs `REPAIR ACTIVE` bay cards on `AdminWorkshopFloorScreen`.
  - Locked `DispatchOperationsModal` (`banner_dispatch_already_completed`), `AdminInspectionReviewScreen` (`banner_estimate_locked`), `AdminEstimateBuilderScreen` (`banner_estimate_readonly`), and `AdminQcScreen` (`banner_qc_finalized`) after transitions complete.
  - Added `Recorded Part Usage & Returns` ledger (`section_part_consumptions`) and terminal-state fulfillment guards on `AdminPartRequestsScreen`, plus Floor Coordination & Inspection Triage alert cards on `AdminOverviewScreen`.
- **Mechanic & Customer Lifecycle Guards (`lib/features/mechanic/`, `lib/features/bookings/`, `lib/features/customers/`, `lib/features/customer_tracking/`):**
  - Added explicit `CLAIM & START INSPECTION`, cross-mechanic inspection lock (`banner_inspection_locked_other`), and post-submission read-only lock (`banner_inspection_submitted`) on `InspectionWorkspaceScreen`, plus ownership badges and collapsible Completed sections on `MechanicHomeScreen`.
  - Enforced completed-task operation lock (`banner_task_completed`), live `TASK ASSISTANCE STATUS` visibility, and strict issued-minus-recorded part usage bounds (`notice_no_unrecorded_parts`) on `OperationWorkspaceScreen`.
  - Added duplicate active-order booking prevention on `BookServiceScreen`, status/tracker routing on `CustomerAppointmentsScreen`, `EstimateStatus.sent`-only authorization lock on `CustomerEstimateApprovalScreen`, and supplementary estimate prompts + stage guidance banners on `CustomerTrackingScreen`.
- **Milestone M9 Automated & 3-Role E2E Verification (`test_e2e/m9_final_verification_e2e_test.js`):**
  - Expanded automated unit/widget test suite to `298/298` passing tests and verified all `9/9` concurrent 3-role Playwright E2E flows against live Supabase (`SO-202612-0012`) with `0` browser JS errors and `0` horizontal overflow on `1280px` and `375px`.

---

# [1.7.0-m8] — 2026-12-02

### Added
- **Printable Invoice Template & Multi-Channel Export (`docs/Invoice.png` Parity):**
  - Built `PrintableInvoiceSheet`, `InvoiceExportPreviewDialog`, and `InvoiceExportService` (`lib/features/invoices/`) matching the Bengkel Mobil NS reference layout (`docs/Invoice.png`).
  - Added hi-res `EXPORT PNG`, `EXPORT JPG`, and cross-platform Phone/Web A4 `PRINT` (`Printing.layoutPdf` via `package:pdf` and `package:printing`) with conditional Web download (`package:web`) and IO native share (`path_provider` + `share_plus`).
  - Added backend hydration RPC `get_invoice_export_payload(p_invoice_id)` (hardened in `20261202020000_fix_get_invoice_export_payload.sql`).
- **Editable Workshop Settings & Dynamic PPN Tax:**
  - Added workshop branding columns (`workshop_name`, `workshop_address`, `workshop_phone`, `warranty_notes`, `footer_note`) to `public.workshop_settings` and `update_workshop_settings` RPC.
  - Added per-invoice editable `PPN TAX (%)` override in Invoice Generator and dynamic `${formatTaxPercent(taxPercent)}% PPN` labels across Admin Invoices, Admin Estimate Builder, and Customer Estimates/Invoices.
- **Customer & Booking Dispatch Enhancements:**
  - Added Edit Customer and Add Vehicle actions (`_AdminEditCustomerSheet`) on `AdminCustomersScreen`.
  - Added Admin Manual Booking sheet (`_AdminNewBookingSheet`) on `AdminBookingsScreen` and available bay filtering on `CustomerIntakeModal`.
  - Added bay maintenance toggles and status quick actions on `AdminWorkshopFloorScreen`.
- **Multi-Mechanic Dispatch, Additional Inspections & Compensation:**
  - Upgraded `DispatchOperationsModal` with Lead + Helper mechanic chips and per-task assignment (`dispatch_order_operations` with `p_helper_mechanic_ids`).
  - Added `service_order_additional_findings` triage, `ASSIGN ADDITIONAL INSPECTION` (`create_additional_inspection` RPC), and `CREATE SUPPLEMENTARY ESTIMATE` on `AdminInspectionReviewScreen`.
  - Added `FINISH & SUBMIT INSPECTION` CTA + `MARK ALL 5 CATEGORIES GOOD` + multi-inspection selector on `InspectionWorkspaceScreen`.
  - Enabled all mechanics (configured or unconfigured) and added `ACCRUED & APPROVED OPERATION INCENTIVES` ledger + `MARK PAID` (`mark_mechanic_earning_paid` RPC) on `AdminMechanicEarningsScreen`.
- **QC, Handover Completion, WIB Reports, Reminders & Customer History:**
  - Added `NotificationBellButton` and `PASS ALL 5 CHECKS` on `AdminQcScreen` and `AdminHandoverScreen`.
  - Fixed Handover active invoice/order join, added `COMPLETE HANDOVER & FINISH SERVICE` closure -> History tab + automatic reminder generation (`generate_service_order_reminders`).
  - Added `COMPLETED & HANDED OVER ORDERS` list and WIB (`Asia/Jakarta`) date/month switchers on `AdminReportsScreen`.
  - Added Admin `NEW REMINDER` modal (`create_maintenance_reminder` RPC) on `AdminRemindersScreen` and multi-order selector + `COMPLETED SERVICE HISTORY` on `CustomerTrackingScreen`.
- **Comprehensive 3-Role E2E Suite:**
  - Added `test_e2e/m8_full_e2e_test.js` testing all 19 concurrent Admin, Mechanic (1 & 2), and Customer workflows end-to-end against live Supabase, plus responsive 375px mobile audit.

### Fixed
- **Customer Registration & Profile Schema Queries:** Fixed `AuthRepository` metadata signup/OTP flow with `ensure_customer_record()` RPC and `BookServiceScreen` self-healing fallback; fixed `AdminInspectionReviewScreen` `_fetchActiveMechanics` to query `phone_number` instead of nonexistent `profiles.email` column.
- **Disappearing Task Checklists:** Fixed `OperationWorkspaceScreen` losing task checklists across `START OPERATION`, `PAUSE`, `RESUME`, and `COMPLETE WORK` transitions (`_loadTask(overrideTaskId: ...)`).
- **Raw Cents in Consumption Ledger:** Fixed 100x IDR display error on `OperationWorkspaceScreen` consumptions (`CurrencyFormatter.formatIdr(c.totalCostCents)`).
- **Inventory Cost Edit, Search Race & RPC Schema:** Fixed `InventoryRepository` `purchaseCostCents` update, added `_loadRequestSeq` stale-response guard on `AdminInventoryScreen`, fitted 1280px `DataTable` action buttons cleanly, and fixed `inventory_transactions` insert columns in `consume_and_return_parts` and `reject_part_request` (`20261202010000_fix_inventory_transactions_rpcs.sql`).
- **Mechanic Earnings Visibility:** Added `"Mechanics view own earnings"` RLS policy on `public.mechanic_earnings` and fixed `MechanicEarningsScreen` order/task/status display.
- **Booking Search Persistence:** Retained `AdminBookingsScreen` `_searchController` filter across `_loadBookings()` refreshes.

---

# [1.6.0-m7] — 2026-11-24

### Added
- **VS-24 Full Workflow Integration & Seed Verification (F-020):**
  - Integrated end-to-end workshop lifecycle across all three roles (Admin, Mechanic, Customer).
  - Validated deterministic seed dataset for busy 5-bay workshop simulation.
- **VS-25 Profile Management & Mobile Navigation Optimization (F-021):**
  - Universal profile editing screen (`/profile`, `ProfileScreen`) accessible to all authenticated roles via avatar tap on desktop header and mobile app bar.
  - Personal details updates (Full Name, Phone Number) with live persistence to Supabase `public.profiles` and `public.customers`.
  - Supabase Auth credentials management: Email modification with re-verification dispatch; Password change with confirmation.
  - Role badge and email verification badge displays; User ID copy button.
  - Mobile bottom navigation bar optimization: strictly capped at maximum 4 primary destinations per role to prevent crowded touch targets on small screens. Secondary destinations accessible via drawer.
- **VS-26 Security, Recovery & Responsive Viewport Testing:**
  - Supabase PKCE recovery link workaround: Router extracts `?code=<uuid>` from `Uri.base` and redirects to `/reset-password?code=<uuid>` for immediate credential update.
  - Playwright visual E2E test suite (`test_e2e/m7_playwright_test.js`) verifying zero horizontal overflow across 5 viewport widths (320px, 375px, 425px, 768px, 1280px).
  - 10 automated E2E screenshot artifacts captured and validated.
  - Automated test suite expanded to 216 passing tests with zero analyzer issues.

### Fixed
- **Mobile Bottom Navigation Crowding:** Capped mobile bottom bar to 4 items in `ResponsiveRoleScaffold` with fallback to drawer menu.
- **Web Hash Routing PKCE Recovery Parameter Loss:** Intercepted `Uri.base.queryParameters['code']` before the `#` fragment in `app_router.dart`.
- **Responsive Flex Overflows on 320px Viewports:** Replaced static `Row` structures with responsive `Wrap` on profile header, email change card, and status badges.

---

# [1.5.0-m6] — 2026-11-24

### Added
- **VS-20 Notification Infrastructure (F-017):**
  - Persistent, role-routed notification records in `public.notifications` and event deduplication via `public.notification_events`.
  - Notification Bell action button (`NotificationBellButton`) with live unread badge count wired across all role scaffolds.
  - Interactive Notification Center modal (`NotificationCenterModal`) with real-time Supabase Realtime channel stream, read/unread filters, single-tap mark-as-read, and batch mark-all-as-read via RPC `mark_all_notifications_read`.
- **VS-21 Customer Service Tracking (F-002, F-017):**
  - Transparent customer vehicle tracking portal (`CustomerTrackingScreen`) powered by RPC `get_customer_service_tracking`.
  - Sanitized 8-stage workshop lifecycle stepper (Intake -> Inspection -> Estimate -> Authorization -> Assigned -> In Progress -> QC -> Ready for Handover) ensuring complete privacy from internal mechanics' payroll and raw cost calculations.
  - Transparent itemized inspection findings overview and direct links to Estimate Approval and Invoices.
- **VS-22 Maintenance Reminders (F-018):**
  - Scheduled date-based and odometer mileage-based maintenance reminder entity in `public.maintenance_reminders`.
  - Customer reminder console (`CustomerRemindersScreen`) with countdown intervals, one-tap booking navigation, and customer dismissal via RPC `dismiss_maintenance_reminder`.
  - Admin reminder dispatch queue (`AdminRemindersScreen`) with status filtering chips and automated batch processor triggering notifications via RPC `process_due_reminders`.
- **VS-23 Reporting & Overview (F-019):**
  - Real-time workshop operations and financial dashboard (`AdminReportsScreen`) backed by RPCs `get_workshop_daily_metrics` and `get_workshop_monthly_metrics`.
  - Daily Activity telemetry: active service orders, completed today, bay occupancy gauge (5 bays), settled revenue vs outstanding receivables.
  - Monthly Financials: orders completed, gross revenue, parts COGS, labor revenue, and gross profit margin calculation.
  - Top 5 consumed parts ranking by volume and COGS; mechanic workload and incentive allocations breakdown.
- **Database & Architecture:**
  - Supabase PostgreSQL migration `20261124110000_m6_communication_and_reporting.sql` creating tables `notifications`, `notification_events`, `maintenance_reminders` with RLS policies, Realtime publication, and 9 transactional RPCs.

---

# [1.4.0-m5] — 2026-11-24

### Added
- **VS-16 Quality Control (F-014):**
  - Interactive Admin QC console (`AdminQcScreen`) with queue of eligible orders in `qc_pending`.
  - 5-point quality checklist (Mechanical, Fluids, Electrical, Safety, Cosmetics) with individual pass/fail toggles.
  - "PASS QUALITY CONTROL" action invoking `record_qc_result` and transitioning order to `completed`.
  - "FAIL & RETURN TO REPAIR" action prompting for required correction notes and reverting order to `in_progress`.
- **VS-17 Invoice Generation (F-015):**
  - Itemized invoicing dashboard (`AdminInvoicesScreen`) generating billing records from completed service order tasks and consumed parts via `generate_service_order_invoice`.
  - Real-time 11% PPN Indonesian tax calculation (`(taxableSubtotal * 11) ~/ 100`) using integer cents precision.
  - Historical pricing snapshotting preserving parts/labor costs at time of invoicing.
  - Deposit and insurance deduction reconciliation.
- **VS-18 Simulated Payment (F-015):**
  - Real-time cash payment dialog with automated change calculation (`cash_tendered - amount_due`).
  - Simulated multi-channel electronic payments (QRIS with dynamic QR presentation, Debit/Credit Card, Bank Virtual Account) generating simulated reference codes via `record_invoice_payment`.
  - Immutable audit ledger of completed payments in `public.payments`.
  - Motorsport-themed digital receipt dialog.
  - Customer self-service portal (`CustomerInvoicesScreen`) for viewing unpaid balances and executing 1-click simulated settlement.
- **VS-19 Vehicle Handover (F-015):**
  - Delivery verification console (`AdminHandoverScreen`) tracking vehicles ready for customer handover.
  - 4-point handover checklist (vehicle cleaned, personal items returned, old parts presented, keys handed back).
  - Strict payment verification enforcing settled balance or requiring an explicit administrative override reason.
  - Customer delivery confirmation and final service order closure (`status = 'closed'`) via `record_vehicle_handover`.
- **Database & Architecture:**
  - Supabase PostgreSQL migration `20261124090000_m5_completion_and_finance.sql` creating tables `qc_inspections`, `qc_checklist_items`, `invoices`, `invoice_items`, `payments`, and `vehicle_handovers` with RLS policies and 6 transactional RPCs.
  - Standardized integer cents currency formatter utility `CurrencyFormatter` in `lib/core/utils/currency_formatter.dart`.
  - Centralized UI and Technical Contract `docs/UI_CONTRACT.md`.
- **Automated Verification:**
  - Full suite expanded to 191/191 tests passing (54 new tests across QC, Invoicing, and Handover).
  - 0 static analysis issues (`flutter analyze`).
  - Playwright CLI E2E verification capturing 5 visual proofs (`e2e_m5_*.png`) on localhost web.

---

# [1.3.1-nav-audit] — 2026-11-23

### Fixed
- **Role Navigation Consistency:** Created unified single source of truth `RoleNavigation` in `lib/shared/navigation/role_navigation.dart` defining immutable nav items and route bindings for Admin (8 destinations), Mechanic (4 destinations), and Customer (4 destinations).
- **Sidebar & App Bar Standardization:** Enhanced `ResponsiveRoleScaffold` with consistent 250px desktop sidebar, mobile drawer with full navigation routes, and fixed bottom navigation bar preventing overflow and selection crashes.
- **Screen Route & Index Alignment:** Standardized `currentIndex` across all 16 role screens:
  - Admin (8): Overview (`/admin`), Customers & Fleet (`/admin/customers`), Workshop Floor (`/admin/floor`), Bay Schedule & Bookings (`/admin/bookings`), Inspection Review (`/admin/inspection-review`), Inventory & Stock (`/admin/inventory`), Part Requests (`/admin/part-requests`), Compensation (`/admin/compensation`).
  - Mechanic (4): My Work (`/mechanic`), Active Workspace (`/mechanic/operation`), Vehicle Inspection (`/mechanic/inspection`), My Earnings (`/mechanic/earnings`).
  - Customer (4): My Garage (`/customer/garage`), Book Service (`/customer/book-service`), Appointments (`/customer/appointments`), Estimates & Approval (`/customer/estimates`).
- **Mobile Responsive Layout (antislop-layoutmobile):** Eliminated all RenderFlex layout overflows across mobile viewports (390x844) in Admin Overview, Customer Registry, Workshop Floor Console, Mechanic Workspace, Inspection Workspace, and Mechanic Earnings using adaptive `LayoutBuilder`, `Wrap`, and `Expanded` reflow patterns.
- **Automated Verification:** Verified 100% pass rate on test suite (137/137 tests), clean static analysis (0 issues), and verified all 16 screens and 24 navigation transitions via Playwright CLI.

---

# [1.3.0-m4] — 2026-11-23

### Added
- **VS-11 Part Catalog:** Parts catalog console (`AdminInventoryScreen`), part creation and editing modal, SKU, categories, unit of measurement, separate purchase and retail prices, low stock alerts, and live balance counters.
- **VS-12 Stock Receiving and Adjustment:** Manual receiving modal with atomic weighted-average purchase cost recalculation; manual stock adjustment modal with mandatory audit reason; auditable ledger history (`inventory_transactions`).
- **VS-13 Reservation and Part Requests:** Floor coordination console (`AdminPartRequestsScreen`), mechanic request modal inside `OperationWorkspaceScreen`, atomic reservation, pending/fulfilled/rejected status management, and real-time badge updates.
- **VS-14 Consumption and Returns:** Task-level consumption dialog for mechanics, parts issue, actual usage recording, undamaged surplus returns back to inventory, snapshotting unit cost at consumption time, and database-level non-negative available stock protection (`quantity_available >= 0`).
- **VS-15 Mechanic Compensation:** Admin compensation configuration console (`AdminMechanicEarningsScreen`), base salary and incentive percentage profiles, labor incentive accruals on completed work via `generate_task_mechanic_incentives`, multi-mechanic split rules, auditable payroll adjustments via `adjust_mechanic_compensation`, and mechanic personal earnings ledger (`MechanicEarningsScreen`).
- **UI Error Dialogs:** Centralized `showPitErrorDialog` and `PitValidationBanner` in `lib/shared/widgets/pit_error_dialog.dart` preventing raw Flutter crash dumps and presenting clean user validation guidance.
- **Database Schema & RPCs:** Migration `20261123000002_m4_inventory_and_costing.sql` introducing tables `parts`, `inventory_balances`, `inventory_transactions`, `part_requests`, `service_task_part_consumptions`, `mechanic_compensation_profiles`, `mechanic_earnings`, `mechanic_earning_allocations`, `mechanic_payroll_adjustments`, and RPC functions `receive_stock`, `adjust_stock`, `request_part_for_task`, `fulfill_part_request`, `consume_and_return_parts`, `generate_task_mechanic_incentives`, and `adjust_mechanic_compensation`.
- **E2E Playwright Suite:** Full multi-role web localhost E2E verification with 13 screenshot proofs (`e2e_m4_*.png`) validating admin inventory, stock receiving, adjustment reasons, floor requests, fulfillment, consumption, checklist completion, mechanic incentive calculations, payroll adjustments, and responsive mobile layout (390x844).

### Security
- Enforced PostgreSQL row level security across all M4 tables restricting catalog/stock mutations and payroll adjustments to admin role while permitting authenticated mechanics to request parts and view assigned earnings.
- Database CHECK constraint `quantity_on_hand - quantity_reserved >= 0` on `inventory_balances` preventing inventory overselling or negative stock under concurrent usage.

---

# [1.2.0-m3] — 2026-11-23

### Added
- **VS-08 Workshop Floor & Scheduling:** Live 5-bay console (`AdminWorkshopFloorScreen`), bay conflict prevention, real-time bay telemetry, and vehicle allocation.
- **VS-09 Service Operations:** Operation tasks, sequential dependency enforcement, checklist management, and atomic dispatch via `dispatch_order_operations` RPC.
- **VS-10 Mechanic Workspace:** Live mechanic execution console (`OperationWorkspaceScreen`), start, pause/resume with reasons, assistance requests, and additional finding reporting.
- **Database Schema & RPCs:** Migration `20261123000001_m3_workshop_operations.sql` with tables `workshop_bays`, `service_order_tasks`, `task_checklists`, `mechanic_assignments`, `task_assistance_requests`, `service_order_additional_findings`, and RPCs `assign_vehicle_bay`, `dispatch_order_operations`, `start_task_operation`, `pause_task_operation`, `resume_task_operation`, `complete_task_operation`, `request_task_assistance`, and `report_additional_finding`.
- **E2E Playwright Suite:** Full multi-role web localhost E2E verification with 11 screenshot proofs.

---

# [1.1.0-m2] — 2026-11-23

### Added

- **VS-04 Booking Management:** Complete customer appointment request, admin review, approval, reschedule, and cancellation flows.
- **VS-05 Walk-in Intake:** Physical intake modal with odometer recording, guest/registered customer support, and atomic service order creation.
- **VS-06 Inspection & Diagnosis:** Category-based digital inspection workspace, severity evaluation, urgent finding flags, and submission validation.
- **VS-07 Estimate & Authorization:** Admin estimate builder with parts and labor items, 11% PPN integer tax calculation, revision management, and customer digital authorization.
- **Database Schema & RPCs:** Migration `20261123000000_m2_customer_intake_diagnosis.sql` with tables `bookings`, `service_orders`, `inspections`, `inspection_findings`, `estimates`, `estimate_items`, `estimate_authorizations`, and RPC functions `create_service_order_intake`, `submit_inspection`, and `authorize_estimate`.
- **E2E Playwright Suite:** Full automated multi-role localhost verification using Playwright CLI against live remote Supabase PostgreSQL.

### Security

- Enforced Row Level Security (RLS) on all M2 tables isolating customer data, mechanic assignments, and admin permissions.
- Unique partial PostgreSQL index `idx_service_orders_single_active_vehicle` preventing concurrent active service orders for a single vehicle.

### Documentation

- Created detailed E2E Walkthrough artifact with 13 visual proof screenshots.
- Updated `DATABASE_SCHEMA.md`, `MILESTONE.md`, and `TESTING.md`.

---

# [1.0.0-alpha] — 2026-11-20

**Baseline release recorded by the system discovery report.**

### Added

- Three-role application architecture:
  - Admin.
  - Mechanic.
  - Customer.
- Supabase authentication with password and OTP-based flows.
- Customer and vehicle management.
- Customer vehicle registration.
- Appointment booking and administrative booking management.
- Workshop queue with five physical bay sections.
- Booking check-in.
- Walk-in vehicle admission.
- Mechanic assignment and service task management.
- Task checklists and diagnostic findings.
- Spare-parts inventory management.
- Inventory stock adjustment with transaction logging.
- Mechanic earnings and commission tracking.
- Customer maintenance reminders.
- Persistent customer notifications.
- Admin reporting and aggregated workshop telemetry.
- Responsive role-specific application interfaces.
- Dynamic light and dark themes.
- Centralized UI customization and design tokens.
- Route protection and role-based navigation.
- Database-backed workshop lifecycle operations.

### Changed

- Consolidated application presentation, state and data responsibilities into a three-layer architecture.
- Centralized UI design tokens under `lib/app/customization/`.
- Implemented shared responsive role shells.
- Integrated server-side reporting through PostgreSQL RPC.
- Established atomic booking check-in and walk-in admission operations.

### Fixed

- Improved booking check-in validation.
- Added duplicate check-in prevention.
- Improved vehicle-customer relationship validation.
- Improved workshop queue ordering.
- Added service-order status history tracking.
- Improved role-based route protection.
- Improved theme consistency across shared components.
- Added error handling for backend-dependent operations.

### Security

- Implemented PostgreSQL Row Level Security policies.
- Added role protection for profile updates.
- Protected administrative operations through server-side authorization.
- Kept service-role credentials out of Flutter client code.

### Infrastructure

- Established Supabase PostgreSQL as the persistent data backend.
- Established version-controlled database migrations.
- Established application configuration through `lib/app/config/app_config.dart`.
- Established Flutter, Riverpod and GoRouter integration.

### Documentation

- Added and maintained project specifications.
- Documented database structure and RPC contracts.
- Documented UI customization conventions.
- Documented application architecture.
- Established coding-agent instructions.

---

# Historical Baseline

The uploaded system discovery report dated 2026-11-20 records the following baseline:

| Item | Recorded result |
|---|---|
| Flutter | 3.47.2 stable |
| Dart | 3.13.2 |
| Supabase Flutter | 2.18.0 |
| Riverpod | 3.4.3 |
| GoRouter | 18.0.2 |
| PostgreSQL tables | 19 |
| Database migrations | 10 |
| Static analysis | 0 issues |
| Automated tests | 89/89 passed |
| Asset bundle build | Passed |
| Git branch | main |
| Git tag | v1.0.0-alpha |

These results describe the recorded release baseline. They must not be interpreted as the current state after subsequent modifications.

---

# Changelog Maintenance Rules

1. Record meaningful completed changes.
2. Do not record unfinished features as completed.
3. Do not invent release dates.
4. Keep entries concise and understandable.
5. Group related changes.
6. Update the Unreleased section during development.
7. Move completed changes into a release section when a release is actually created.
8. Preserve previous entries.
9. Do not rewrite historical releases without a documented correction.
10. Link significant changes to GitHub issues or pull requests where available.

## Release Naming

Examples:

- `0.1.0` — Initial development release.
- `1.0.0-alpha` — Existing alpha baseline.
- `1.0.0-beta` — Feature-complete testing release.
- `1.0.0` — First stable release.

Version names are examples of future release conventions, not commitments to specific release dates.
