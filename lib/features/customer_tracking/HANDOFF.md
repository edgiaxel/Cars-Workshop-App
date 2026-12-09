# Feature Handoff: Customer Service Tracking (VS-21)

> **Feature Branch:** `feature/m6-customer-tracking`  
> **Owned Directory:** `lib/features/customer_tracking/`  
> **Status:** COMPLETE & VERIFIED  

---

## 1. Files Touched & Created
- `lib/features/customer_tracking/models/customer_tracking_model.dart`: Entities for TrackingTimelineStage, TrackingTaskItem, TrackingFindingItem, CustomerTrackingSummary.
- `lib/features/customer_tracking/data/customer_tracking_repository.dart`: Queries Supabase RPC `get_customer_service_tracking` and customer ID lookup.
- `lib/features/customer_tracking/presentation/customer_tracking_screen.dart`: Complete customer tracking experience with vehicle telemetry header, 8-stage progress tracker, tasks card, findings card, and estimate/payment action buttons.
- `test/unit/customer_tracking/customer_tracking_model_test.dart`: Unit tests for sanitized parsing.
- `test/widget/customer_tracking/customer_tracking_screen_test.dart`: Widget tests verifying empty state, active order timeline, and actions.

## 2. Exported Entry Points
- `CustomerTrackingScreen` (`/customer/tracking`, index 5 in `customerNavItems`)
- `CustomerTrackingSummary`
- `customerTrackingRepositoryProvider`

## 3. Database & Schema Alignment
- RPC: `public.get_customer_service_tracking(p_customer_id, p_order_id)`.
- RLS: Verified live on Supabase. Customers only access their own vehicles' sanitized data with zero internal labor rates or mechanic earnings leaked.

## 4. Verification Evidence
- `flutter analyze`: 0 issues found.
- `flutter test test/unit/customer_tracking/ test/widget/customer_tracking/`: All passing.

---

# Milestone M9 Handoff - Worktree 3 (`feature/m9-mechanic-customer-guards`)

## 1. Assigned Task
Implement M9 Customer authorization gates, supplementary estimate tracking triggers, stage guidance banners, duplicate active-order booking block, and appointment lifecycle actions (`customer_estimate_approval_screen.dart`, `customer_tracking_screen.dart`, `book_service_screen.dart`, `customer_appointments_screen.dart`, and `customer_estimate_approval_test.dart`).

## 2. Implemented Guards & UI
- **`lib/features/customers/presentation/customer_estimate_approval_screen.dart`**:
  - Enforced strict gate `canAuthorize = estimate.status == EstimateStatus.sent`.
  - `draft` renders `Key('banner_estimate_draft')` (`"ESTIMATE BEING PREPARED"`), locks optional checkboxes (`onChanged: null`), and hides Approve/Decline buttons.
  - `approved`, `partiallyApproved`, `rejected`, and `superseded` render `Key('banner_estimate_decided')` with decision status badge and `"BACK TO REPAIR TRACKER"` (`Key('btn_back_to_repair_tracker')` -> `RoutePaths.customerTracking`), lock optional checkboxes, and hide Approve/Decline buttons.
  - Optional switches and Approve/Decline buttons are active only when `status == EstimateStatus.sent`.
- **`lib/features/customer_tracking/presentation/customer_tracking_screen.dart`**:
  - Estimate CTA card (`Key('card_estimate_action')`, button `"Review & Approve Estimate"`) now triggers whenever `summary.hasPendingEstimate == true` or `(summary.currentStageIndex == 3 || summary.status == 'estimate_pending')`.
  - Supplementary estimates (`summary.pendingEstimateIsSupplementary == true`) label the card `"Supplementary Estimate Awaiting Authorization"` and navigate to `/customer/estimates?estimateId=${summary.pendingEstimateId}` when `pendingEstimateId` is present.
  - Added stage guidance banners (`Key('banner_tracking_stage_guidance')`): `"Estimate Approved - Waiting for Workshop Dispatch"` (`status == 'estimate_approved'`) and `"QC Passed - Ready for Invoice & Vehicle Handover"` (`status == 'completed'`).
- **`lib/features/bookings/presentation/screens/book_service_screen.dart`**:
  - Queries open `service_orders` (`status NOT IN ('completed', 'closed', 'cancelled')`) for the logged-in customer's vehicles (with safe test/try-catch fallback and `initialActiveOrdersByVehicle` test override).
  - Blocks duplicate booking creation when the selected vehicle has an active order: renders `Key('banner_active_order_block')` showing `orderNumber` & status, `"TRACK ACTIVE SERVICE"` CTA (`Key('btn_track_active_service')` -> `RoutePaths.customerTracking`), and disables submission.
- **`lib/features/bookings/presentation/screens/customer_appointments_screen.dart`**:
  - Hides Cancel button on `checked_in`, `cancelled`, and `rejected` bookings.
  - Shows `"VIEW REPAIR TRACKER"` CTA (`Key('view-tracker-btn-${booking.id}')` -> `RoutePaths.customerTracking`) on `checked_in` bookings.
  - Added status helper labels on `pending` (`"Awaiting workshop verification"`) and `confirmed` (`"Verified - Bring vehicle at scheduled time"`).

## 3. Verification
- `flutter analyze --no-pub --no-fatal-infos lib/features/mechanic/ lib/features/customers/presentation/customer_estimate_approval_screen.dart lib/features/customer_tracking/presentation/customer_tracking_screen.dart lib/features/bookings/presentation/screens/ test/widget/mechanic/ test/widget/customers/customer_estimate_approval_test.dart`: PASSED (0 errors, 0 warnings, 0 non-material infos).
- `flutter test --no-pub -r compact test/widget/mechanic/operation_workspace_test.dart test/widget/mechanic/inspection_workspace_test.dart test/widget/mechanic/mechanic_home_test.dart test/widget/customers/customer_estimate_approval_test.dart`: PASSED (29/29 tests passing).
- `flutter test --no-pub -r compact test/widget/mechanic/ test/widget/customers/customer_estimate_approval_test.dart test/widget/customer_tracking/customer_tracking_screen_test.dart test/widget/bookings/`: PASSED (42/42 tests passing).
