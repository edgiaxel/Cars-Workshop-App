# WT-2 Handoff: M10 Admin Service Catalog & Workflow Scope

## Metadata
- **Branch:** `feature/m10-admin-templates-workflow`
- **Role / Slice:** WT-2 Admin Templates & Workflow Engineer (PitMate Milestone M10)
- **Status:** Complete

## Exported Entry Points & Public Interfaces
- `AdminServiceCatalogScreen` (`lib/features/service_templates/presentation/admin_service_catalog_screen.dart`)
  - Wrapped in `ResponsiveRoleScaffold` (`roleTitle: 'Service Catalog'`, `currentIndex: 13`, `RoleNavigation.adminNavItems`, `RoleNavigation.adminMobileNavItems`).
  - Accepts optional `IServiceTemplateRepository? repositoryOverride` (defaults to `ref.read(serviceTemplateRepositoryProvider)`).
  - Loads live templates & packages via `fetchTemplates(activeOnly: false)`, supports filters (`All`, `Templates`, `Packages`, `Active`), text search, KPI summary cards, active toggle (`toggleActive`), and Create/Edit sheet (`upsertTemplate`) with dynamic inspection checks, default estimate lines (integer-cent IDR), default operations, and default QC checks.
  - Listens to `notificationsNotifierProvider.select((s) => s.realtimeEventVersion)` for silent refresh.
- `CustomerIntakeModal` (`lib/features/admin/presentation/widgets/customer_intake_modal.dart`)
  - Accepts optional `String? initialTemplateId` and `IServiceTemplateRepository? templateRepository`.
  - Loads active templates & packages live via `IServiceTemplateRepository.fetchTemplates(activeOnly: true)` with loading and error/retry states (zero hardcoded domain lists).
  - Supports `Focused Templates`, `Packages`, `Full 17-Point`, and `Custom Checklist` scope selection with inline check customization (`Customize Checks`), displays selected check count + duration badge, and passes `serviceTemplateId`, `workflowMode`, and `customChecklist` to `ServiceOrderRepository.createIntake`.
- `AdminBookingsScreen` (`lib/features/admin/presentation/admin_bookings_screen.dart`)
  - Accepts optional `IServiceTemplateRepository? templateRepository` forwarded into `CustomerIntakeModal`.
  - Displays `booking.serviceTemplateName` pill (`Key('booking-template-pill-${booking.id}')`) when present and pre-selects `initialTemplateId: booking.serviceTemplateId`.
  - Silent live refresh via `notificationsNotifierProvider.select((s) => s.realtimeEventVersion)`.
- `AdminInspectionReviewScreen` (`lib/features/admin/presentation/admin_inspection_review_screen.dart`)
  - Accepts optional `IServiceTemplateRepository? templateRepository`.
  - Displays template/workflow scope badge (`Key('badge_inspection_template_scope')`) and supports editing inspection checklist scope (`IInspectionRepository.updateChecklistSchema`) when inspection status is `assigned` or `in_progress`.
  - Silent live refresh via `realtimeEventVersion`.
- `AdminEstimateBuilderScreen` (`lib/features/admin/presentation/admin_estimate_builder_screen.dart`) & `DispatchOperationsModal` (`lib/features/admin/presentation/widgets/dispatch_operations_modal.dart`)
  - Accept optional `IServiceTemplateRepository? templateRepository`.
  - Fetch linked `serviceTemplateId` and provide `Apply Template Lines` (`Key('btn_apply_template_lines')`) / `Apply Template Operations` (`Key('btn_apply_template_operations')`) appending missing template items without overwriting manual edits.
- `AdminQcScreen` (`lib/features/quality_control/presentation/admin_qc_screen.dart`)
  - Accepts optional `IServiceTemplateRepository? templateRepository`.
  - Displays linked template/scope chip (`Key('qc_template_scope_chip')`), preserves `'PASS ALL 5 CHECKS'` when `items.length == 5` and renders `'PASS ALL ${items.length} CHECKS'` dynamically otherwise, adds `Key('btn_add_custom_qc_check')` (`+ Custom QC Check` via `IQcRepository.addChecklistItem`) on active QC sessions, and refreshes silently on `realtimeEventVersion`.
- Silent `realtimeEventVersion` Listeners:
  - Added `ref.listen<int>(notificationsNotifierProvider.select((s) => s.realtimeEventVersion), ...)` to `AdminOverviewScreen`, `AdminWorkshopFloorScreen`, and `AdminInvoicesScreen` (`lib/features/invoices/presentation/admin_invoices_screen.dart`).

## Files Changed / Added
- Production:
  - `lib/features/service_templates/presentation/admin_service_catalog_screen.dart` (implemented)
  - `lib/features/admin/presentation/widgets/customer_intake_modal.dart`
  - `lib/features/admin/presentation/admin_bookings_screen.dart`
  - `lib/features/admin/presentation/admin_inspection_review_screen.dart`
  - `lib/features/admin/presentation/admin_estimate_builder_screen.dart`
  - `lib/features/admin/presentation/widgets/dispatch_operations_modal.dart`
  - `lib/features/admin/presentation/admin_overview_screen.dart`
  - `lib/features/admin/presentation/admin_workshop_floor_screen.dart`
  - `lib/features/quality_control/presentation/admin_qc_screen.dart`
  - `lib/features/invoices/presentation/admin_invoices_screen.dart`
- Tests:
  - `test/unit/service_templates/service_template_model_test.dart`
  - `test/widget/admin/admin_service_catalog_screen_test.dart`
  - `test/widget/admin/admin_bookings_screen_test.dart`
  - `test/widget/admin/admin_inspection_review_test.dart`
  - `test/widget/admin/admin_estimate_builder_test.dart`
  - `test/widget/admin/admin_workshop_floor_test.dart`
  - `test/widget/quality_control/admin_qc_screen_test.dart`

## Verification Evidence
- Em-dash check (`grep -rn '\u2014' ...` across owned paths): 0 matches across all owned production, test, and handoff files.
- Static analysis (`flutter analyze --no-pub --no-fatal-infos`): exited `0` (`87` pre-existing `package:flutter/material.dart` `deprecated_member_use` infos only; `0` errors, `0` warnings, `0` other infos).
- Owned unit & widget test suites (`flutter test --no-pub -r compact test/unit/service_templates test/widget/admin test/widget/quality_control`): exited `0` (`78/78` passed).
- Extended regression suite including invoices (`flutter test --no-pub -r compact test/unit/service_templates test/widget/admin test/widget/quality_control test/widget/invoices`): exited `0` (`96/96` passed).

## Caveats & Integration Notes
- `docs/MILESTONE.md` had a pre-existing unstaged edit in the base worktree and was intentionally left untouched/uncommitted per `docs/**` ownership rules.
- `lib/features/invoices/presentation/admin_invoices_screen.dart` was updated exclusively for the required `notificationsNotifierProvider` (`realtimeEventVersion`) silent refresh listener (`AdminInvoicesScreen`), verified with `test/widget/invoices`.
- All modals pumped without `ProviderScope` in existing tests (`CustomerIntakeModal`, `DispatchOperationsModal`) remain `StatefulWidget`s that resolve `serviceTemplateRepositoryProvider` safely when inside a `ProviderScope` or via injected `templateRepository` / `ServiceTemplateRepository()` fallback without breaking standalone tests.
