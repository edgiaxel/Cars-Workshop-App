# PitMate Milestone M5 — Quality Control (F-014) Handoff

## Summary
Implements the Quality Control (QC) inspection and correction workflow for PitMate Workshop Admin subsystem as specified in PRD (F-014) and Architecture Section 4.8 & 6.11.

All implementations strictly adhere to `docs/UI_CONTRACT.md` and repository boundaries. Zero mock data is used; all operations interact with live Supabase PostgreSQL tables and transactional RPCs.

---

## 1. Files Touched & Created
- **Models**:
  - `lib/features/quality_control/data/models/qc_inspection_model.dart`
    - `QcStatus` enum (`in_progress`, `passed`, `failed`).
    - `QcChecklistItemModel` with JSON serialization, copyWith, equality, and `toRpcItemJson()` for `record_qc_result` RPC payload.
    - `QcInspectionModel` with full snake_case database schema serialization, relational parsing of joined `qc_checklist_items` and `service_orders` (vehicles, customers), and computed getters (`vehicleDescription`, `totalItemsCount`, `passedItemsCount`, `failedItemsCount`, `allItemsPassed`, `progressFraction`, `itemsByCategory`).
- **Repositories**:
  - `lib/features/quality_control/data/repositories/qc_repository.dart`
    - `IQcRepository` abstract interface.
    - `QcRepository` connecting to:
      - Tables: `public.qc_inspections`, `public.qc_checklist_items`, `public.service_orders`
      - RPCs:
        - `public.submit_order_for_qc(p_service_order_id, p_inspector_id)`
        - `public.record_qc_result(p_qc_inspection_id, p_status, p_notes, p_failure_reason, p_items)`
        - `public.return_to_repair_from_qc(p_qc_inspection_id, p_correction_notes)`
    - `qcRepositoryProvider` global Riverpod provider.
- **Presentation**:
  - `lib/features/quality_control/presentation/admin_qc_screen.dart`
    - Integrated with `ResponsiveRoleScaffold` using `RoleNavigation.adminNavItems` (`currentIndex: 8`).
    - Queue sidebar / selector for service orders in `qc_pending` status.
    - Standardized 5-category inspection checklist (Mechanical, Fluids, Electrical, Safety, Cosmetics).
    - Interactive PASS/FAIL segmented toggles and item-level notes.
    - Overall completion progress indicator (`LinearProgressIndicator`).
    - "PASS QUALITY CONTROL" action: validates completeness and transitions order to `completed`.
    - "FAIL & RETURN TO REPAIR" action: modal dialog prompting for defect/correction notes, invoking `return_to_repair_from_qc` and reverting order to `in_progress`.
- **Tests**:
  - `test/unit/quality_control/qc_model_test.dart`
  - `test/widget/quality_control/admin_qc_screen_test.dart`
- **Documentation**:
  - `lib/features/quality_control/HANDOFF.md`

---

## 2. Primary Entry Points
- UI: `AdminQcScreen` (`lib/features/quality_control/presentation/admin_qc_screen.dart`)
  - Route target: `RoutePaths.adminQualityControl` (`/admin/quality-control`)
  - Role Navigation Index: `8` in `RoleNavigation.adminNavItems`
- Riverpod Repository: `qcRepositoryProvider` (`lib/features/quality_control/data/repositories/qc_repository.dart`)

---

## 3. Database & RPC Integration
- **`public.submit_order_for_qc`**:
  - Generates QC inspection record and initializes default 5-point checklist items.
  - Updates `service_orders.status` to `qc_pending`.
- **`public.record_qc_result`**:
  - Updates inspection record, notes, failure reason, and individual checklist item statuses.
  - On `passed`, transitions `service_orders.status` to `completed`.
  - On `failed`, transitions `service_orders.status` to `in_progress`.
- **`public.return_to_repair_from_qc`**:
  - Marks inspection `failed` with defect `correction_notes`.
  - Reverts `service_orders.status` to `in_progress` for technician rework.

---

## 4. Verification & Test Results
- **Test Suite Command**: `flutter test test/unit/quality_control test/widget/quality_control`
  - Result: `18/18 tests passed` (13 unit tests, 5 widget tests).
- **Static Analysis Command**: `flutter analyze`
  - Result: `No issues found! (0 warnings, 0 errors, 0 lints)`.

---

# PitMate Milestone M9 — Admin Inspection Review, Estimate Builder & QC Finality Guards Handoff

## Branch & Scope
- **Branch**: `feature/m9-admin-review-estimate-qc-guards` (based on `main` commit `663a591`)
- **Worktree 2 Owned Files**:
  - `lib/features/admin/presentation/admin_inspection_review_screen.dart`
  - `lib/features/admin/presentation/admin_estimate_builder_screen.dart`
  - `lib/features/quality_control/presentation/admin_qc_screen.dart`
  - `lib/features/quality_control/HANDOFF.md`
  - `test/widget/admin/admin_inspection_review_test.dart`
  - `test/widget/admin/admin_estimate_builder_test.dart`
  - `test/widget/quality_control/admin_qc_screen_test.dart`

## Implemented Lifecycle Guards & UI Controls
1. **`AdminInspectionReviewScreen` (`admin_inspection_review_screen.dart`)**:
   - Loads primary (non-supplementary) estimates for the selected `serviceOrderId` (or accepts `initialPrimaryEstimates` override in tests).
   - **Duplicate-Estimate Lock Guard**: Hides `Key('create-estimate-button')` and renders `Key('banner_estimate_locked')` (with CTAs to `/admin/estimates?orderId=...` and `RoutePaths.adminWorkshopFloor` `/admin/floor`) whenever an active non-supplementary estimate (`sent`, `approved`, `partially_approved`) exists OR `orderStatus` is in `('estimate_approved', 'in_progress', 'qc_pending', 'completed', 'closed', 'cancelled')`. Preserves `Key('create-estimate-button')` when `orderStatus == 'estimate_pending'` and no active non-supplementary estimate exists (draft, rejected, superseded, or supplementary-only).
   - **Assign Inspection Mechanic**: Displays assigned/unassigned inspector status and `ASSIGN MECHANIC` (`Key('btn_assign_inspection_mechanic')`) with mechanic picker dialog (`_AssignInspectionMechanicDialog`) when `inspection.status != InspectionStatus.completed && inspection.status != InspectionStatus.reviewed`, calling `InspectionRepository.assignInspectionMechanic(...)` (or `onAssignInspectionMechanicOverride`).
   - **Additional Mid-Repair Findings**: Renders semantic `StatusBadge` for `reported`, `reviewed`, `estimated`, `resolved`, `dismissed`; adds `MARK REVIEWED`, `DISMISS`, and `SUPPLEMENTARY ESTIMATE` actions backed by `ServiceOperationsRepository.updateAdditionalFindingStatus(...)` (or `onUpdateAdditionalFindingStatusOverride`); marks linked unresolved findings `'estimated'` cleanly after `_SupplementaryEstimateDialog` publishes a supplementary estimate via `publish_estimate_to_customer`.

2. **`AdminEstimateBuilderScreen` (`admin_estimate_builder_screen.dart`)**:
   - **Eligible Orders Filtering**: `AdminEstimateBuilderScreen.filterEligibleOrders` / `_loadEligibleOrders` restricts the order selector dropdown strictly to `'inspection_completed'`, `'estimate_pending'`, and `'estimate_rejected'` orders without an active non-supplementary primary estimate (`sent`, `approved`, `partially_approved`), excluding `estimate_approved`, `in_progress`, `qc_pending`, `completed`, `closed`, and `cancelled` orders. Supports loading existing `estimateId`/`serviceOrderId` directly in read-only mode.
   - **Draft-Only Editing (`_isEditable`)**: Enforces `bool get _isEditable => _currentEstimate == null || _currentEstimate!.status == EstimateStatus.draft;`. When `!_isEditable`, hides `Save Draft` / `Publish to Customer` buttons (top and bottom), disables all line-item inputs, quantity buttons, delete buttons, add item/finding-line buttons, optional chips, notes, and discount inputs, renders `Key('banner_estimate_readonly')` with status-specific copy and next-step CTA (`OPEN WORKSHOP FLOOR` for approved/partially approved, `VIEW CUSTOMER ORDER` for sent/rejected/superseded), and keeps `_successMessage` (`Estimate published to customer.`) visible immediately after publish.
   - **Mobile Reflow Fix**: Wrapped card title rows in `Flexible` so `375px` viewports render with zero `RenderFlex` overflow.

3. **`AdminQcScreen` (`admin_qc_screen.dart`)**:
   - **QC Finality Guard (`_isQcFinalized`)**: When `_activeInspection!.status` is `QcStatus.passed` or `QcStatus.failed`, renders `Key('banner_qc_finalized')` with next-step CTAs (`OPEN INVOICES` -> `/admin/invoices` and `OPEN HANDOVER` -> `/admin/handover` when passed; defect correction notes + `OPEN WORKSHOP FLOOR` -> `/admin/floor` when failed).
   - **Read-Only Checklist & Hidden Submit Controls**: Absorbs and disables (`AbsorbPointer` + `onTap: null`) all 5 QC category FAIL/PASS toggle switches, sets item-level and general notes fields to `readOnly: true`, hides `PASS ALL 5 CHECKS`, and hides `PASS QUALITY CONTROL` (`qc_pass_button`) and `FAIL & RETURN TO REPAIR` (`qc_fail_return_button`) to prevent duplicate submissions.

## Verification
- **Static Analysis**:
  - Command: `flutter analyze --no-pub --no-fatal-infos lib/features/admin/presentation/admin_inspection_review_screen.dart lib/features/admin/presentation/admin_estimate_builder_screen.dart lib/features/quality_control/ test/widget/admin/admin_inspection_review_test.dart test/widget/admin/admin_estimate_builder_test.dart test/widget/quality_control/admin_qc_screen_test.dart`
  - Result: Exited `0` (0 errors, 0 warnings, 6 pre-existing `package:flutter/material.dart` infos only).
- **Widget Tests**:
  - Command: `flutter test --no-pub -r compact test/widget/admin/admin_inspection_review_test.dart test/widget/admin/admin_estimate_builder_test.dart test/widget/quality_control/admin_qc_screen_test.dart`
  - Result: `25/25 All tests passed!` (covering all existing tests plus new M9 guards, status transitions, and `375x812` mobile layout assertions).
