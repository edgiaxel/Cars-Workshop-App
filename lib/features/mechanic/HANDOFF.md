# Milestone M8 Handoff - Worktree 3 (`feature/m8-mechanic-flow`)

## 1. Objective & Summary
Completed Milestone M8 Mechanic Flow & Disappearing Checklist Fixes against live Supabase contracts, ensuring clean 375px mobile layouts, >= 44px touch targets, zero em dashes, and `CurrencyFormatter.formatIdr` financial consistency.

## 2. Implemented Changes

### `lib/features/service_operations/`
- `data/models/service_order_task_model.dart`
  - Added optional `createdAt` to `TaskChecklistModel` and deterministic sort (`createdAt`, then `id`) in `ServiceOrderTaskModel.fromJson` so checklist order stays stable across updates.
  - Added `AdditionalFindingModel` mapping `public.service_order_additional_findings`.
- `data/repositories/service_operations_repository.dart`
  - Added `fetchTaskById(String taskId)` hydrating `task_checklists(*)`, `service_orders(order_number, vehicles(license_plate, model))`, and `assigned_mechanic:profiles!assigned_mechanic_id(full_name)`.
  - Updated `startTask`, `pauseTask`, `resumeTask`, and `completeTask` to re-fetch the hydrated task via `fetchTaskById` (falling back to RPC row if needed).
  - Added `fetchAdditionalFindings({required String serviceOrderId, String? taskId})`.

### `lib/features/mechanic/presentation/`
- `operation_workspace_screen.dart`
  - Fixed Disappearing Checklists bug across `_handleStart()`, `_showPauseDialog()`, `_handleResume()`, and `_handleComplete()` by calling `await _loadTask(overrideTaskId: taskId)` after each RPC (reloading full task, checklists, part requests, consumptions, and additional findings).
  - Fixed 100x IDR display bug on `c.totalCostCents` using `CurrencyFormatter.formatIdr(c.totalCostCents)`.
  - Added green QC completion banner (`Key('banner_task_completed')`) when `task.status == TaskStatus.completed`.
  - Added checklist preview + start reminder banner (`Key('banner_checklist_start_reminder')`) when `task.status == TaskStatus.assigned` or `TaskStatus.pending` and checklists exist.
  - Standardized CTA keys, labels, >= 44px tap targets, and 375px responsiveness: `START OPERATION` (`Key('btn_start_operation')`), `PAUSE` (`Key('btn_pause_operation')`), `RESUME` (`Key('btn_resume_operation')`), `COMPLETE WORK` (`Key('btn_complete_work')`), `REQUEST PART` (`Key('btn_request_part')`), and `REPORT ADDITIONAL FINDING` (`Key('btn_report_finding')`).
  - Added `ADDITIONAL FINDINGS` list section and wired finding submission + checklist toggles to reload state cleanly.
- `inspection_workspace_screen.dart`
  - Added multi-inspection support (including follow-up inspections from `create_additional_inspection`) with `Key('card_inspection_selector')` / `Key('dropdown_inspection_selector')` when `> 1` inspection exists, showing order number, license plate, status (`assigned` / `in_progress` / `completed`), and notes summary.
  - Added `MARK ALL 5 CATEGORIES GOOD` (`Key('btn_mark_all_good')`, >= 44px height) button.
  - Updated primary submission CTA to `FINISH & SUBMIT INSPECTION` (`Key('btn_submit_inspection')`), displaying `"Inspection submitted for Admin review"` SnackBar and transitioning to `Key('card_inspection_completed')`.
  - Added Admin follow-up note callout (`Key('banner_inspection_note')`) and fixed `InspectionModel` loading + state reset when switching inspections.
- `mechanic_home_screen.dart`
  - Added 1-tap pending inspection quick banner (`Key('banner_pending_inspections')` / `Key('btn_quick_go_inspection')`, >= 44px height).
  - Surfaced task priority badge, status badge, order number, vehicle plate/model, team helper support indicator (`mechanic_assignments` via `fetchTasksForMechanic`), checklist progress (`X / Y checks done`), and >= 44px `OPEN WORKSPACE` / `VIEW WORKSPACE` buttons.
- `mechanic_earnings_screen.dart`
  - Rendered `MechanicEarningAllocation` entries with `orderNumber ?? 'Service Order'`, `taskTitle ?? 'Operation'`, split role (`LEAD` / `HELPER`) + `sharePercentage`, `earningStatus` badge (`ACCRUED` / `APPROVED` / `PAID`), and `CurrencyFormatter.formatIdr(allocatedCents)`.
  - Handled `!profile.isConfigured` cleanly (`Key('banner_profile_unconfigured')`, `'Not Configured'` base salary display, no fake defaults shown as saved DB values) and added explicit error/retry state.

### `test/widget/mechanic/`
- Updated `inspection_workspace_test.dart`, `mechanic_home_test.dart`, `mechanic_earnings_test.dart`.
- Added `operation_workspace_test.dart`.

## 3. Exported Entry Points & Public Contracts
- `MechanicHomeScreen` (`lib/features/mechanic/presentation/mechanic_home_screen.dart`)
- `InspectionWorkspaceScreen` (`lib/features/mechanic/presentation/inspection_workspace_screen.dart`)
- `OperationWorkspaceScreen` (`lib/features/mechanic/presentation/operation_workspace_screen.dart`)
- `MechanicEarningsScreen` (`lib/features/mechanic/presentation/mechanic_earnings_screen.dart`)
- `ServiceOperationsRepository` & `ServiceOrderTaskModel` / `AdditionalFindingModel` (`lib/features/service_operations/`)
- `InspectionRepository` & `InspectionModel` / `InspectionFinding` / `ServiceOrderTelemetry` (`lib/features/inspections/`)

## 4. Verification
- `flutter analyze`: 0 issues.
- `flutter test test/widget/mechanic test/unit/mechanic`: 16/16 passing.
- `flutter test test/widget/mechanic test/unit/mechanic test/unit/service_operations test/unit/inspections test/widget/admin/admin_inspection_review_test.dart`: 36/36 passing.
- Verified zero em/en dashes and zero 375px layout overflows in mechanic widget suites.

---

# Milestone M9 Handoff - Worktree 3 (`feature/m9-mechanic-customer-guards`)

## 1. Assigned Task
Implement M9 Mechanic lifecycle guards, claim-before-edit inspection workflow, task completion locks, live assistance status, and strict part usage bounds (`operation_workspace_screen.dart`, `inspection_workspace_screen.dart`, `mechanic_home_screen.dart`, and matching widget tests).

## 2. Implemented Guards & UI
- **`lib/features/mechanic/presentation/operation_workspace_screen.dart`**:
  - Completed task guard (`activeTask.isCompleted`): renders `Key('banner_task_completed')` with start/completion timestamps, duration, and `"BACK TO MY QUEUE"` (`Key('btn_back_to_queue')` -> `RoutePaths.mechanic`), locks all checklist checkboxes, and hides all 8 operation action buttons (`Start`, `Pause`, `Resume`, `Complete Work`, `Request Part`, `Record Usage`, `Report Finding`, `Request Assistance`).
  - Live Task Assistance status: fetches `_assistanceRequests` via `ServiceOperationsRepository.fetchAssistanceRequests(taskId: ...)` (with safe test override/fallback), renders `Key('card_task_assistance_status')` showing reason, `PENDING` / `ACCEPTED` / `RESOLVED` badge, and assigned helper mechanic name when present, and refreshes on dispatch.
  - Strict Record Part Usage (`_openRecordConsumptionDialog`): removed `fetchCatalogForRequest()` fallback; computes per-part `remaining = issued - recorded` from fulfilled/partially fulfilled `part_requests` minus `service_task_part_consumptions.quantity_issued` for the active task, shows only parts with `remaining > 0`, displays `"Remaining issued: $remaining"`, validates `(consumed + returned) > 0 && (consumed + returned) <= remaining`, and renders `"No unrecorded issued parts available for this task. Request and wait for Admin issuance first."` (`Key('notice_no_unrecorded_parts')`) with confirm disabled when none remain.
- **`lib/features/mechanic/presentation/inspection_workspace_screen.dart`**:
  - Removed direct `from('inspections').update(...)` auto-claim; wired explicit `"CLAIM & START INSPECTION"` (`Key('btn_claim_inspection')`) to `InspectionRepository.claimInspection(inspection.id)` (with optional `onClaimInspection` test callback).
  - Unassigned inspections (`mechanicId == null`) lock diagnostic findings, summary, and submit until claimed.
  - Inspections assigned to another mechanic (for non-admin users) render read-only lock banner (`Key('banner_inspection_locked_other')`), lock inputs, and hide submit.
  - Completed/reviewed inspections render `Key('banner_inspection_submitted')` with `"BACK TO MY QUEUE"` (`Key('btn_inspection_back_to_queue')` -> `RoutePaths.mechanic`), lock checklist inputs, and hide `"FINISH & SUBMIT INSPECTION"` and baseline buttons.
- **`lib/features/mechanic/presentation/mechanic_home_screen.dart`**:
  - Separated Active Inspections vs collapsible Completed Inspections (`Key('section_completed_inspections')`) and Active Operations (`Key('section_active_operations')`) vs collapsible Completed Operations (`Key('section_completed_operations')`).
  - Added explicit `UNASSIGNED (CLAIM)` vs `ASSIGNED TO YOU` ownership badges on inspection queue cards.

## 3. Verification
- `flutter analyze --no-pub --no-fatal-infos lib/features/mechanic/ lib/features/customers/presentation/customer_estimate_approval_screen.dart lib/features/customer_tracking/presentation/customer_tracking_screen.dart lib/features/bookings/presentation/screens/ test/widget/mechanic/ test/widget/customers/customer_estimate_approval_test.dart`: PASSED (0 errors, 0 warnings, 0 non-material infos).
- `flutter test --no-pub -r compact test/widget/mechanic/operation_workspace_test.dart test/widget/mechanic/inspection_workspace_test.dart test/widget/mechanic/mechanic_home_test.dart test/widget/customers/customer_estimate_approval_test.dart`: PASSED (29/29 tests passing).
- `flutter test --no-pub -r compact test/widget/mechanic/ test/widget/customers/customer_estimate_approval_test.dart test/widget/customer_tracking/customer_tracking_screen_test.dart test/widget/bookings/`: PASSED (42/42 tests passing).
