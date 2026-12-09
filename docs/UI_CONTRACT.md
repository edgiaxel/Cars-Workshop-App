# PitMate Shared UI & Technical Contract (M8)

## 1. Design Tokens & Visual Hierarchy (Antislop Compliant)
- **Palette**: Use `AppColors` from `lib/app/theme/app_colors.dart`.
  - Brand Primary: `AppColors.graphitePrimary` (`#1A1D20`), Dark: `AppColors.graphiteDark` (`#111315`).
  - Accent / Action: `AppColors.accentRed` (`#E53935`), Hover: `AppColors.accentRedHover` (`#C62828`).
  - Backgrounds: Dark `AppColors.backgroundDark` (`#121417`), Light `AppColors.backgroundLight` (`#F4F6F8`).
  - Cards / Surface: Dark `AppColors.surfaceDark` (`#1E2228`), Light `AppColors.surfaceLight` (`#FFFFFF`).
  - Borders: Dark `AppColors.borderDark` (`#2E3440`), Light `AppColors.borderLight` (`#E2E8F0`).
  - Status Semantics: Success `AppColors.statusSuccess` (`#2E7D32`), Warning `AppColors.statusWarning` (`#ED6C02`), Error `AppColors.statusError` (`#D32F2F`), Info `AppColors.statusInfo` (`#0288D1`).
- **Typography**: Use `AppTypography` (`lib/app/theme/app_typography.dart`). Never instantiate raw `TextStyle(fontFamily: ...)` or arbitrary sizes inside app shell screens (note: `PrintableInvoiceSheet` uses a controlled fixed 820px white paper layout for crisp `Invoice.png` print/export parity).
- **Spacing**: Use `AppSpacing` (`lib/app/theme/app_spacing.dart`). Standard card padding `AppSpacing.cardPadding` (16.0), inner gap `AppSpacing.md` (12.0).
- **Cards & Badges**: Wrap cards in `PitCard`. Use `StatusBadge` for state indicators.
- **Antislop Rules**:
  - No em dashes in user-facing UI copy. Use comma, colon, hyphen, or parentheses.
  - High contrast (WCAG AA 4.5:1 text / 3:1 non-text minimum).
  - Minimum 44x44px touch targets on interactive buttons and controls.
  - Real loading, empty, and error states on every view. Zero mock/hardcoded domain data.

## 2. Navigation & Layout Strict Rules
- **No Custom Scaffolds/Navbars**: Every screen MUST use `ResponsiveRoleScaffold` with canonical `RoleNavigation`.
- **Mobile Bottom Navigation Bar Capped at 4 Items**:
  - **Admin Mobile (4 items)**: Overview (`/admin`), Workshop Floor (`/admin/floor`), Bookings (`/admin/bookings`), Invoices (`/admin/invoices`).
  - **Mechanic Mobile (4 items)**: My Work (`/mechanic`), Active Workspace (`/mechanic/operation`), Inspection (`/mechanic/inspection`), Earnings (`/mechanic/earnings`).
  - **Customer Mobile (4 items)**: My Garage (`/customer/garage`), Book Service (`/customer/book-service`), Live Tracking (`/customer/tracking`), Invoices (`/customer/invoices`).
  - All supplementary screens stay accessible on mobile via the drawer and on desktop (`>=900px`) via the sidebar rail.
- **Universal Notification Center**: All role screens (including QC & Handover) include `NotificationBellButton` in `ResponsiveRoleScaffold.actions`.
- **Profile Navigation**: Tapping the user avatar navigates to `/profile`.

## 3. Financial, Tax (PPN) & Metrics Standard
- **Integer Cents**: All monetary amounts stored and computed as `BIGINT` cents. No floating-point math.
- **Formatting**: Always format via `CurrencyFormatter.formatIdr(cents)`. Example: `15000000` -> `"Rp 150.000"`.
- **Dynamic Tax Rate (PPN %)**:
  - Workshop default tax rate lives in `public.workshop_settings.tax_percent` (editable by Admin via `update_workshop_settings` RPC).
  - Invoice generation defaults `p_tax_percent` from `workshop_settings.tax_percent` and allows per-invoice Admin override before finalizing.
  - Never hardcode `'11%'` or `'11% PPN'` in UI widgets; always display live `${formatTaxPercent(taxPercent)}% PPN`.
- **Timezone Metrics Windowing**: Daily & monthly reporting RPCs (`get_workshop_daily_metrics`, `get_workshop_monthly_metrics`) evaluate dates in `Asia/Jakarta` (WIB) and return `completed_orders` alongside KPI aggregates.
- **Revenue Distinction**: Separate settled payments (`payments.amount_cents`, `payment_status = 'completed'`) from outstanding receivables (`invoices.outstanding_balance_cents`).

## 4. Invoice Print & Image Export Contract (M8)
- **Visual Template**: `PrintableInvoiceSheet` matches `docs/Invoice.png` on a white print surface (`#FFFFFF`, `#111827` primary text, `#E5E7EB` header fills, `#9CA3AF`/`#111827` rules) hydrated by `get_invoice_export_payload(p_invoice_id)`.
- **Export & Print Capabilities**:
  - `EXPORT PNG`: Rasterizes `RepaintBoundary` (`pixelRatio >= 2.0`), downloads `.png` on Web (`package:web`) and opens native share/save sheet (`path_provider` + `share_plus`) on mobile.
  - `EXPORT JPG`: Encodes PNG bytes via `package:image` to JPG (`quality: 92`), downloads/shares `.jpg`.
  - `PRINT`: Wraps rendered invoice PNG onto A4 PDF (`package:pdf`) and launches native print dialog (`Printing.layoutPdf` via `package:printing`) on both Phone and Web.
- **Availability**: Enabled on all non-cancelled invoices in Admin Billing & Customer Billing (unpaid invoices display `PAYMENT METHOD : TEMPO`).

## 5. Auth & Shared Repository Contracts
- **Signup Self-Healing**: `handle_new_user()` trigger and `ensure_customer_record()` RPC ensure every customer account has a `public.customers` row. Client `AuthRepository` never writes nonexistent columns to `public.profiles`.
- **Dispatch Contract**: `ServiceOperationsRepository.dispatchOperations` accepts `helperMechanicIds` (`List<String>`) forwarding `p_helper_mechanic_ids`, and tasks may carry `estimate_item_id`.
- **Compensation Contract**: `MechanicCompensationRepository` provides `fetchProfiles()` (all mechanics), `fetchAllocationsForMechanic()`, `fetchAllEarningAllocations()`, and `markEarningPaid(earningId)`.
- **Additional Inspection Contract**: Admin can assign follow-up inspections via `create_additional_inspection` RPC.

## 6. M8 Multi-Agent Worktree Isolation Boundaries
Subagents MUST NOT modify `app_router.dart`, `role_navigation.dart`, `pitmate_theme.dart`, `pubspec.yaml`, `supabase/migrations/`, or other worktrees' files:
- **Worktree 1 (`feature/m8-invoice-export`)**: `lib/features/invoices/`, `test/unit/invoices/`, `test/widget/invoices/` -> writes `lib/features/invoices/HANDOFF.md`.
- **Worktree 2 (`feature/m8-admin-intake-floor`)**: `lib/features/auth/`, `lib/features/admin/`, `lib/features/bookings/`, `lib/features/inventory/`, `lib/features/workshop/`, `test/widget/admin/`, `test/widget/bookings/`, `test/widget/auth/` -> writes `lib/features/admin/HANDOFF.md`.
- **Worktree 3 (`feature/m8-mechanic-flow`)**: `lib/features/mechanic/`, `lib/features/service_operations/`, `lib/features/inspections/`, `test/widget/mechanic/` -> writes `lib/features/mechanic/HANDOFF.md`.
- **Worktree 4 (`feature/m8-qc-handover-reports-customer`)**: `lib/features/quality_control/`, `lib/features/handover/`, `lib/features/reports/`, `lib/features/reminders/`, `lib/features/customer_tracking/`, `lib/features/customers/`, `test/widget/{quality_control,handover,reports,reminders,customer_tracking,customers}/` -> writes `lib/features/handover/HANDOFF.md`.
- **Zero Mock Policy**: All screens and repositories hit live Supabase PostgreSQL (`kxvoeqwelcmcvdfwxduu`).

## 7. M9 Lifecycle Guards, Floor Coordination & Worktree Boundaries
- **State-Transition Guards**:
  - **Booking Verification**: Admin booking intake is enabled only after a booking is `confirmed`; `pending` and `rescheduled` bookings show an explicit `Verify / Confirm` action first.
  - **Inspection Claim & Assignment**: Initial intake supports optional inspection mechanic assignment (`p_mechanic_id`); unassigned inspections show `Assign Mechanic` on Admin Overview/Review and require Mechanic `Claim Inspection` (`claim_inspection`) before editing checklist items. Mid-repair follow-up inspections preserve `service_orders.status = 'in_progress'`.
  - **Inspection Review**: `Create Estimate from Findings` is hidden/locked if an active (`sent`, `approved`, or `partially_approved`) non-supplementary estimate already exists for the order (with an informational lock banner directing Admin to the active estimate or Dispatch).
  - **Estimate Builder & Approval**: Draft-only editing; `sent` / `approved` / `partially_approved` / `rejected` estimates render read-only with a status banner and hide `Save Draft` / `Publish to Customer`. `CustomerEstimateApprovalScreen` only renders Approve/Decline buttons when `estimate.status == EstimateStatus.sent`.
  - **Floor Dispatch & Monitoring**: `DISPATCH OPS` on occupied bay cards is hidden when `status == 'in_progress'` unless approved undispatched estimate items (e.g., approved supplementary estimate) exist, showing a `REPAIR ACTIVE` / `OPEN FLOOR` state indicator instead. Admin Workshop Floor includes live sections for **Assistance Requests** (Resolve / Assign Helper) and **Additional Findings** (Review / Assign Inspection / Create Supplementary Estimate / Dismiss); Admin Part Requests includes a **Recorded Part Usage & Returns** ledger alongside part request fulfillment.
  - **Mechanic Operations**: Completed tasks (`task.isCompleted`) render a read-only completion summary banner (`banner_task_completed`) and hide Start, Pause, Resume, Request Part, Record Usage, Report Finding, Request Assistance, and Complete Work controls. Record Part Usage strictly caps available parts/quantities to remaining unrecorded issued stock (`issued - recorded > 0`).
  - **Customer Tracking & Bookings**: `CustomerTrackingScreen` checks backend `hasPendingEstimate` / `pendingEstimateId` so supplementary estimates during `in_progress` also expose `Review & Approve Estimate`. `BookServiceScreen` blocks duplicate booking creation for vehicles with an active open service order and redirects to Repair Tracker.
- **M9 Parallel Worktree File Ownership**:
  - Worktree 1 (`feature/m9-admin-floor-guards`): `admin_bookings_screen.dart`, `customer_intake_modal.dart`, `admin_workshop_floor_screen.dart`, `dispatch_operations_modal.dart`, `admin_part_requests_screen.dart`, `admin_overview_screen.dart`, plus matching admin floor/bookings/part widget tests.
  - Worktree 2 (`feature/m9-admin-review-estimate-qc-guards`): `admin_inspection_review_screen.dart`, `admin_estimate_builder_screen.dart`, `admin_qc_screen.dart`, plus matching review/estimate/qc widget tests.
  - Worktree 3 (`feature/m9-mechanic-customer-guards`): `operation_workspace_screen.dart`, `inspection_workspace_screen.dart`, `mechanic_home_screen.dart`, `customer_estimate_approval_screen.dart`, `customer_tracking_screen.dart`, `book_service_screen.dart`, `customer_appointments_screen.dart`, plus matching mechanic/customer widget tests.
