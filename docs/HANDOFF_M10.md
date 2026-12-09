# PitMate Milestone M10 Handoff

- **Milestone:** M10 - Realtime Top-Popup Notifications & Dynamic Service Templates
- **Date:** 2026-12-09
- **Status:** Complete
- **Branch:** `main`

---

## 1. Executive Summary

Milestone M10 delivered two cross-role upgrades built cleanly on top of M9 via locked shared contracts on `main` (`c21c10e`), three isolated feature worktrees merged `--no-ff` (`dd8776a`, `740335e`, `01a746d`), a responsive mobile layout polish in `AdminQcScreen`, and end-to-end verification against live Supabase PostgreSQL + Realtime:

1. **Live Top-Popup Notifications & Complete Lifecycle Route Coverage:** Authenticated users across Admin, Mechanic, and Customer portals receive live top-floating notification banners via Supabase Realtime (`REPLICA IDENTITY FULL` on `public.notifications`), with strict `user_id` subscription filtering, FIFO 2-banner cap, tap-to-navigate (`metadata.route` via `appRouter.go`), 6-second auto-dismiss, reduced-motion accessibility, and reactive `realtimeEventVersion` silent list refreshes across active screens.
2. **Dynamic Scoped Service Templates, Packages & Custom Workflows:** Replaced fixed 5-category checklists with data-driven `public.service_templates` (11 seeded templates/packages including `TPL-OIL`, `TPL-BRAKE`, `TPL-TIRE`, `TPL-GEN-PART`, `TPL-MAINT`, `TPL-CLEANUP`, `PKG-TUNEUP`, `PKG-FULL-BRAKE`, `PKG-4-TIRES`, `PKG-ENGINE-SWAP`, and `TPL-FULL-INSPECT`), Admin CRUD catalog management at `/admin/service-catalog`, live selection in intake & customer booking flows, 1-click estimate & dispatch defaults, runtime mechanic `Customize Checklist` (Switch/Merge + `+ Add Custom Check` + item removal), and dynamic scoped QC (`PASS ALL N CHECKS` + `+ Custom QC Check`).

---

## 2. Database & API Contracts

- **Migration Sync:** `19/19` migrations synchronized locally and remotely through `supabase/migrations/20261209100000_m10_realtime_notifications_and_dynamic_templates.sql`.
- **Realtime Replication & Notification Helpers:**
  - `ALTER TABLE public.notifications REPLICA IDENTITY FULL;` and `supabase_realtime` publication membership.
  - `public._format_idr_cents` and `public._notify_mechanics` helpers.
  - Trigger `public.trg_notify_booking_events` (`public.fn_notify_booking_events()`) covering booking insert, verification/confirm, cancellation, and physical check-in.
  - Deep-link `metadata.route` payloads updated across lifecycle RPCs: `create_service_order_intake`, `create_additional_inspection`, `assign_inspection_mechanic`, `claim_inspection`, `submit_inspection`, `publish_estimate_to_customer`, `authorize_estimate_items`, `dispatch_order_operations`, `start_task_operation`, `pause_task_operation`, `resume_task_operation`, `complete_task_operation`, `request_task_assistance`, `resolve_task_assistance`, `report_additional_finding`, `update_additional_finding_status`, `request_part_for_task`, `fulfill_part_request`, `reject_part_request`, `consume_and_return_parts`, `adjust_stock`, `submit_order_for_qc`, `record_qc_result`, `return_to_repair_from_qc`, `generate_service_order_invoice`, `record_invoice_payment`, `record_invoice_refund`, `mark_mechanic_earning_paid`, `record_vehicle_handover`, `process_due_reminders`, `create_maintenance_reminder`, and `get_customer_service_tracking`.
- **Service Templates Catalog & Runtime Checklists:**
  - Table `public.service_templates`: `id`, `code` (unique), `name`, `template_kind` (`'template' | 'package'`), `category`, `description`, `estimated_duration_minutes`, `base_labor_price_cents` (`BIGINT`), `inspection_items` (`jsonb`), `default_estimate_items` (`jsonb`), `default_operations` (`jsonb`), `default_qc_items` (`jsonb`), `is_active`, `is_system`, `sort_order`, `created_by`, `created_at`, `updated_at`.
  - Additive columns: `public.bookings.service_template_id`, `public.service_orders.service_template_id`, `public.service_orders.workflow_mode` (`'scoped' | 'full' | 'custom'`), `public.inspections.template_id`, `public.inspections.template_name`, `public.inspections.checklist_schema`.
  - New RPCs: `public.upsert_service_template`, `public.toggle_service_template_active`, `public.update_inspection_checklist_schema`, `public.add_qc_checklist_item`.
- **Client Contracts:**
  - `ServiceTemplateModel` (`TemplateKind`, `InspectionCheckItem`, `TemplateEstimateLine`, `TemplateOperationBlueprint`, `TemplateQcItem`) and `IServiceTemplateRepository` (`fetchTemplates`, `fetchTemplateById`, `upsertTemplate`, `toggleActive`) via `serviceTemplateRepositoryProvider`.
  - `NotificationRepository.subscribeToInserts`, `NotificationsNotifier` (`pendingPopups`, `realtimeEventVersion`, `lastEventType`, `dismissPopup`, `clearPopups`, `markAsRead`, `markAllAsRead`), and `RealtimeNotificationOverlay` (`appRouter.go` navigation).
  - Route & Nav Contract: `RoutePaths.adminServiceCatalog` (`/admin/service-catalog`) mapped to `AdminServiceCatalogScreen` at index `13` of `RoleNavigation.adminNavItems` under `INSIGHTS & CATALOG`.

---

## 3. Files Added & Modified in M10

### Phase 1 - Locked Shared Core & Database (`main` commit `c21c10e`)
- `supabase/migrations/20261209100000_m10_realtime_notifications_and_dynamic_templates.sql`
- `docs/UI_CONTRACT.md`
- `lib/main.dart`, `lib/app/router/app_router.dart`, `lib/app/router/route_paths.dart`
- `lib/shared/navigation/role_navigation.dart`, `lib/shared/widgets/responsive_role_scaffold.dart`
- `lib/features/service_templates/models/service_template_model.dart`, `lib/features/service_templates/data/service_template_repository.dart`, `lib/features/service_templates/presentation/admin_service_catalog_screen.dart`
- Shared data/model contracts: `lib/features/bookings/data/models/booking_model.dart`, `lib/features/bookings/data/repositories/booking_repository.dart`, `lib/features/service_orders/data/models/service_order_model.dart`, `lib/features/service_orders/data/repositories/service_order_repository.dart`, `lib/features/inspections/data/models/inspection_model.dart`, `lib/features/inspections/data/models/service_order_telemetry.dart`, `lib/features/inspections/data/repositories/inspection_repository.dart`, `lib/features/quality_control/data/repositories/qc_repository.dart`, `lib/features/customer_tracking/models/customer_tracking_model.dart`, `lib/features/customer_tracking/data/customer_tracking_repository.dart`, `lib/features/notifications/models/notification_item.dart`, `lib/features/notifications/presentation/providers/notifications_provider.dart`, `lib/features/notifications/presentation/widgets/realtime_notification_overlay.dart`

### Worktree WT-1 - Realtime Notifications & Overlay (`12f06e6` -> merged `dd8776a`)
- `lib/features/notifications/data/notification_repository.dart`
- `lib/features/notifications/models/notification_item.dart`
- `lib/features/notifications/presentation/providers/notifications_provider.dart`
- `lib/features/notifications/presentation/widgets/notification_bell_button.dart`
- `lib/features/notifications/presentation/widgets/notification_center_modal.dart`
- `lib/features/notifications/presentation/widgets/realtime_notification_overlay.dart`
- `lib/features/notifications/utils/notification_presentation.dart`
- `lib/features/notifications/utils/notification_route_resolver.dart`
- `lib/features/notifications/HANDOFF.md`
- `test/unit/notifications/notification_model_test.dart`, `test/unit/notifications/notification_route_resolver_test.dart`, `test/unit/notifications/notifications_notifier_test.dart`
- `test/widget/notifications/notification_center_modal_test.dart`, `test/widget/notifications/realtime_notification_overlay_test.dart`

### Worktree WT-2 - Admin Service Catalog, Estimate/Dispatch Defaults & Scoped QC (`7f66833` -> merged `740335e`)
- `lib/features/service_templates/presentation/admin_service_catalog_screen.dart`
- `lib/features/service_templates/HANDOFF.md`
- `lib/features/admin/presentation/admin_bookings_screen.dart`, `admin_estimate_builder_screen.dart`, `admin_inspection_review_screen.dart`, `admin_overview_screen.dart`, `admin_workshop_floor_screen.dart`
- `lib/features/admin/presentation/widgets/customer_intake_modal.dart`, `dispatch_operations_modal.dart`
- `lib/features/invoices/presentation/admin_invoices_screen.dart`
- `lib/features/quality_control/presentation/admin_qc_screen.dart` (plus post-merge `Flexible` narrow bay pill overflow fix)
- `test/unit/service_templates/service_template_model_test.dart`
- `test/widget/admin/admin_bookings_screen_test.dart`, `admin_estimate_builder_test.dart`, `admin_inspection_review_test.dart`, `admin_service_catalog_screen_test.dart`, `admin_workshop_floor_test.dart`, `test/widget/quality_control/admin_qc_screen_test.dart`

### Worktree WT-3 - Mechanic Dynamic Checklists & Customer Live Template Flows (`3c96f93` -> merged `01a746d`)
- `lib/features/mechanic/presentation/inspection_workspace_screen.dart`, `mechanic_home_screen.dart`, `operation_workspace_screen.dart`
- `lib/features/mechanic/HANDOFF.md`
- `lib/features/bookings/presentation/screens/book_service_screen.dart`
- `lib/features/customer_tracking/presentation/customer_tracking_screen.dart`
- `lib/features/invoices/presentation/customer_invoices_screen.dart`
- `test/widget/bookings/book_service_screen_test.dart`, `test/widget/customer_tracking/customer_tracking_screen_test.dart`
- `test/widget/mechanic/inspection_workspace_test.dart`, `mechanic_home_test.dart`, `operation_workspace_test.dart`

### E2E Verification & Documentation Sync
- `test_e2e/m10_notifications_and_templates_e2e_test.js`
- `docs/PRD.md`, `docs/DESIGN.md`, `docs/ARCHITECTURE.md`, `docs/DATABASE_SCHEMA.md`, `docs/TESTING.md`, `docs/CHANGELOG.md`, `docs/MILESTONE.md`, `docs/HANDOFF_M10.md`

---

## 4. Verification Evidence

- **Database Migrations (`supabase migration list`):** `19/19` migrations synced locally and remotely through `20261209100000`.
- **Static Analysis (`flutter analyze --no-pub --no-fatal-infos`):** `PASSED` (exit `0`, 0 errors/warnings).
- **Unit & Widget Tests (`flutter test --no-pub -r compact`):** `PASSED` (`349/349` tests passing).
- **Web Production Build (`flutter build web --release --no-pub`):** `PASSED` (exit `0`, built `build/web`).
- **Live Playwright Web E2E (`node test_e2e/m10_notifications_and_templates_e2e_test.js` against `http://127.0.0.1:3000` + live Supabase):** `PASSED` (`3/3` flows cleanly verified, `0` console/page errors):
  - **Flow 1:** Cross-role top-popup notifications (`Admin`, `Mechanic`, `Customer`), tap-to-navigate deep links, 3-item scoped `Oil Change Service` (`TPL-OIL`) end-to-end completion (`SO-202612-0024`), dynamic QC (`PASS ALL 3 CHECKS`), invoice & QRIS settlement, and handover releasing `Bay 02`.
  - **Flow 2:** `/admin/service-catalog` custom template `TPL-M10-938666` creation + toggle active persistence, `4-Tire Replacement Package` (`PKG-4-TIRES`) intake `SO-202612-0025`, runtime `Customize Checklist` adding `Hub Torque Check 938666` persisted across page reload, and clean test-data cleanup.
  - **Flow 3:** Responsive overflow & theme matrix verifying `0` horizontal overflows (`scrollWidth <= innerWidth`) across `320px`, `375px`, `768px`, and `1280px` in both `light` and `dark` themes on `/admin/service-catalog`, `/admin/qc`, `/mechanic`, and `/customer/book`.

---

## 5. Antislop Delivery Gate

- **Anti-Slop Copy & Typography:** **PASS** - Zero em dashes in M10 UI copy, notification text, M10 documentation additions, and handoff reports. No fake decorative pulsing status dots.
- **WCAG AA Contrast:** **PASS** - Enforced `AppColors.racingRed` (`#B2221C`) for white-text buttons/unread badges (`6.69:1`), `#535961` muted text on light surface (`7.07:1`), `#9A6210` warning text on light surface (`5.09:1`), and `#E6B45A` on dark surface (`8.63:1`).
- **Human Accessibility & Touch Targets:** **PASS** - Minimum `44x44px` hit targets on action controls and notification popup close button; `MediaQuery.disableAnimations` respected in `RealtimeNotificationOverlay`.
- **Responsive Mobile Layout:** **PASS** - Zero horizontal overflow verified across `320px`, `375px`, `768px`, and `1280px` in Light and Dark modes (`scrollWidth <= innerWidth`), including the `Flexible` fix on `AdminQcScreen`.
- **Zero Mock Data:** **PASS** - Every M10 workflow reads and persists directly against live Supabase PostgreSQL tables, RPCs, and Realtime channels.

---

## 6. Known Limitations & M11 Readiness

- `flutter analyze` continues to emit upstream Flutter v3.47+ deprecation infos regarding `package:flutter/material.dart` vs `package:material_ui/material_ui.dart` (tracked via `--no-fatal-infos`, 0 project errors/warnings).
- Local `build/web` and Android release signing depend on deployment target credentials supplied at release time.
- All temporary M10 worktrees and feature branches (`wt-1`, `wt-2`, `wt-3`) have been cleanly merged and removed; `main` is ready for production sign-off or Milestone M11 planning.
