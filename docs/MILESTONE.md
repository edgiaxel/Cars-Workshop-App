# Milestones — PitMate

> **Current milestone:** M10 Realtime Top-Popup Notifications & Dynamic Service Templates - Complete  
> **Overall status:** M0-M10 Complete (349/349 unit/widget tests passing, 19/19 DB migrations synced, Web release built, live 3-role Playwright E2E verified)  
> **Version:** 2.9  
> **Last updated:** 2026-12-09  
> **Deadline:** To be confirmed

---
**Important:** Dont replace these, this is my template prompt.

```
$antislop $antislop-layoutmobile $antislop-ui $antislop-human 

Read `docs/` (PRD, architecture, latest milestone handoff/changelog) and inspect existing project code before acting.

Role: **Main Orchestrator** managing a multi-agent Git worktree workflow. Execute strictly in these phases:

1. **Prep & Shared Contract (on `main` BEFORE worktrees):**
   - Clean up stale worktrees/branches and verify `main` builds clean.
   - Lock shared contracts (`UI_CONTRACT.md`, shared types, API schemas, global theme, Navigation/Layout, and central router skeleton) on `main` so all worktrees inherit identical UI/navigation/state rules.
2. **Plan & Isolate:**
   - Run [/plan](slashCommand;plan) to split this milestone into isolated worktrees with strict, non-overlapping folder ownership.
   - Ban subagents from creating duplicate navbars, global layouts, custom themes, or editing central shared files directly.
   - Require every subagent to connect real DB/backend logic (zero mocks/hardcoded data) and output a brief `HANDOFF.md` (files touched, exported entry points, env/schema changes, caveats, what needs to do next) upon completion.
3. **Merge, Wire & Verify:**
   - Review subagent `HANDOFF.md` reports, merge branches into `main`, and centrally integrate all new features from each worktree.
   - Audit for zero mock/hardcoded data—everything must hit real database and backend endpoints.
   - Run Playwright CLI against localhost to verify end-to-end user flows, navigation consistency, and DB persistence. Fix any regressions.
4. **Docs Sync & Milestone Handoff:**
   - Update necessary documentation and remove temporary worktrees.
   - Write a concise HANDOFF.md for each milestone summarizing completed features, DB/API contracts, touched files, and next-milestone readiness for the next fresh session.

Remember check again to make sure theres a shared contract before doing the execution, each subagents can execute with the same rule, dont invent different rule from one another, make sure each subagents know each other what they do and you as the main orchestrator need to know what each subagents did. You as the orchestrator act as the audit to see works for each subagents and check their work if its aligned with the current project. If not you are alllowed to edit/fix/change so every work synced wth the current project.

### Current Milestone Target:
```

---

# 1. Project at a Glance

## Goal

Build a complete automotive workshop management application using Flutter and Supabase.

## MVP outcome

A single five-bay workshop can manage customer intake, inspections, estimates, mechanic assignments, inventory, repairs, quality control, invoicing, payment and vehicle handover.

Customers, mechanics and administrators use one integrated application with role-specific experiences.

## Current state

- M0 Project Preparation: Complete.
- M1 Application Foundation: Complete.
- M2 Customer Intake & Diagnosis: Complete (116/116 tests passing, Playwright E2E verified).
- M3 Workshop Operations: Complete (123/123 tests passing, Playwright E2E verified).
- M4 Inventory & Cost Management: Complete (137/137 tests passing, Playwright E2E verified).
- M5 Completion & Finance: Complete (191/191 tests passing, Playwright E2E verified).
- M6 Communication & Customer Portal: Complete (191+ tests passing, live Realtime verified).
- M7 Integration & Release: Complete (216/216 tests passing, 320px–1280px Playwright E2E verified).
- M8 Printable Invoice Export, Lifecycle Hardening & Full E2E Audit: Complete (266/266 tests passing, 19/19 concurrent 3-role Playwright E2E flows passing against live Supabase, Web & Android APK built).
- M9 Final Verification Pass, Lifecycle State Guards & Floor Operations Parity: Complete (298/298 unit/widget tests passing, 9/9 concurrent 3-role guard E2E flows passing against live Supabase, Web release built, 18/18 migrations synced).
- M10 Realtime Top-Popup Notifications & Dynamic Service Templates: Complete (349/349 unit/widget tests passing, 3/3 live 3-role Realtime/Template Playwright E2E flows passing across 320/375/768/1280px light/dark matrix, Web release built, 19/19 migrations synced).
- Next: Production deployment sign-off / stakeholder review (or M11 feature expansion).

## Next action

Review M10 deliverables and `docs/HANDOFF_M10.md` for production sign-off.

## Related documents

- `PRD.md`
- `DESIGN.md`
- `ARCHITECTURE.md`
- `DATABASE_SCHEMA.md`
- `TESTING.md`
- `UI_CONTRACT.md`
- `HANDOFF_M8.md`
- `HANDOFF_M9.md`
- `HANDOFF_M10.md`

---

# 2. Milestone Overview

| ID | Milestone | Outcome | Status |
|---|---|---|---|
| M0 | Project Preparation | Verified development foundation | Complete |
| M1 | Application Foundation | Authentication and role-based application | Complete |
| M2 | Customer Intake & Diagnosis | Complete intake-to-estimate workflow | Complete |
| M3 | Workshop Operations | Dispatch and mechanic execution | Complete |
| M4 | Inventory & Cost Management | Operational stock and service costing | Complete |
| M5 | Completion & Finance | QC, invoice, payment and handover | Complete |
| M6 | Communication & Customer Portal | Real-time notifications and reminders | Complete |
| M7 | Integration & Release | Profile editing, 4-item mobile nav, PKCE recovery | Complete |
| M8 | Refinements, Invoice Export & Full E2E | `Invoice.png` PNG/JPG/Print export, editable PPN, end-to-end fixes & 19-flow 3-role E2E | Complete |
| M9 | Final Verification Pass & Lifecycle State Guards | Strict PostgreSQL/UI state locks, Admin Floor coordination parity & 9-flow 3-role guard E2E | Complete |

---

# 3. Milestone Details

# M0 — Project Preparation

**Outcome:** A clean, reproducible development foundation.

### Tasks

- [x] Confirm new project directory.
- [x] Initialize Git repository.
- [x] Create Flutter application.
- [x] Verify Flutter and Dart versions.
- [x] Verify Android development environment.
- [x] Configure Flutter Web development.
- [x] Create new Supabase development project.
- [x] Confirm separation from previous Supabase project.
- [x] Configure Supabase CLI.
- [x] Establish local development environment.
- [x] Configure environment variables/build-time configuration.
- [x] Install approved dependencies.
- [x] Commit dependency lockfile.
- [x] Establish initial directory structure.
- [x] Add `README.md`.
- [x] Add `AGENTS.md`.
- [x] Add documentation directory.
- [x] Establish Git branching conventions.
- [x] Establish Antigravity agent workflow.
- [x] Create initial testing structure.
- [x] Create .env to store all env variables like supabase and URLs.

### Technical validation

- [x] Flutter Android application launches.
- [x] Flutter Web application launches.
- [x] Supabase connection works.
- [x] Local Supabase database can be started, if local development is selected.
- [x] Clean database migration process works.
- [x] Git working tree is clean after initial setup.

### Required documentation

- [x] `README.md`
- [x] `AGENTS.md`
- [x] `ARCHITECTURE.md`
- [x] `DATABASE_SCHEMA.md`
- [x] `TESTING.md`

### Exit criteria

The application can run on Android and Web, communicate with the new Supabase environment, and reproduce its initial database state through version-controlled migrations.

No business features need to be implemented yet.

---

# M1 — Application Foundation

**Outcome:** A working multi-role application with a consistent responsive foundation.

### VS-01 — Application Bootstrap

**Related features:** F-001

**Outcome:** The application launches and has a consistent global structure.

Included:

- Flutter bootstrap.
- Supabase initialization.
- Application theme.
- Responsive scaffold.
- Error handling.
- Global loading states.
- Routing.
- Shared components.

Acceptance:

- [x] Application launches on Android.
- [x] Application launches on Web.
- [x] Light and dark themes work.
- [x] Shared layout components work.
- [x] Navigation behaves consistently.
- [x] Loading and error states are handled.

### VS-02 — Authentication and Roles

**Related features:** F-001

**Outcome:** Three roles can authenticate and access their respective workspaces.

Included:

- Admin authentication.
- Mechanic authentication.
- Customer registration.
- OTP verification.
- Password recovery.
- Session management.
- Role-based navigation.
- Initial RLS policies.

Acceptance:

- [x] Admin can authenticate.
- [x] Mechanic can authenticate.
- [x] Customer can register.
- [x] Customer can verify email.
- [x] Users are routed to correct workspaces.
- [x] Unauthorized access is rejected.
- [x] RLS prevents cross-customer access.

### VS-03 — Customer and Vehicle Registry

**Related features:** F-002

**Outcome:** Admin and customers can manage customer and vehicle records.

Included:

- Customer profiles.
- Guest customer records.
- Vehicle registration.
- Vehicle ownership.
- Admin customer management.
- Customer garage.

Acceptance:

- [x] Admin can create a customer.
- [x] Admin can create a guest customer.
- [x] Admin can register vehicles.
- [x] Customer can manage their own vehicles.
- [x] Vehicle ownership is enforced.
- [x] Duplicate registration warnings work.

### M1 Exit Criteria

- [x] All three roles have working authentication.
- [x] Responsive application shells are functional.
- [x] Customer and vehicle records can be managed.
- [x] Basic security tests pass.
- [x] The application is usable on Android and desktop browser.

---

# M2 — Customer Intake & Diagnosis

**Outcome:** A customer can enter the workshop, have their vehicle registered, undergo inspection and receive a repair estimate.

### VS-04 — Booking Management

**Related features:** F-003

Included:

- Appointment requests.
- Appointment scheduling.
- Admin review.
- Approval/rejection.
- Rescheduling.
- Booking history.

Acceptance:

- [x] Customer can request an appointment.
- [x] Admin can approve/reject.
- [x] Admin can reschedule.
- [x] Customer receives booking status.
- [x] Duplicate appointments are handled.
- [x] Booking history is preserved.

### VS-05 — Walk-in Intake

**Related features:** F-004

Included:

- Registered customer intake.
- Guest customer intake.
- Vehicle selection.
- New vehicle registration.
- Customer complaints.
- Odometer.
- Intake records.
- Service order creation.

Acceptance:

- [x] Registered customers can walk in.
- [x] Guest customers can walk in.
- [x] Guest intake does not require an Auth account.
- [x] Booking check-in creates a service order.
- [x] Walk-in intake creates a service order.
- [x] Duplicate service orders are prevented.

### VS-06 — Inspection and Diagnosis

**Related features:** F-005

Included:

- Inspection templates.
- Inspection categories.
- Severity levels.
- Findings.
- Photos.
- Notes.
- Inspection submission.
- Admin review.

Acceptance:

- [x] Mechanic can receive inspection assignment.
- [x] Mechanic can record findings.
- [x] Mechanic can upload evidence.
- [x] Inspection can be submitted.
- [x] Admin can review findings.
- [x] Incomplete inspection cannot be submitted.

### VS-07 — Estimate and Authorization

**Related features:** F-006, F-007, F-013

Included:

- Service templates.
- Custom operations.
- Parts pricing.
- Labor pricing.
- Tax configuration.
- Insurance coverage.
- Estimate revisions.
- Customer authorization.
- Rejection and deferral.

Acceptance:

- [x] Admin can create estimates.
- [x] Estimates contain itemized charges.
- [x] Customer can review estimates.
- [x] Customer can approve/reject.
- [x] Authorization history is preserved.
- [x] Revised estimates require renewed authorization.
- [x] Additional work does not silently modify original authorization.

### M2 Exit Criteria

- [x] Complete demonstration verified: Customer arrives → intake → inspection → diagnosis → estimate → customer approval.
- [x] Database invariant verified: One active service order per vehicle enforced.
- [x] Automated test suite verified: 116/116 unit & widget tests passing.
- [x] E2E Playwright verification completed on localhost web with remote Supabase PostgreSQL.

No repair execution is required yet.

---

# M3 — Workshop Operations

**Outcome:** Administrators can dispatch jobs and mechanics can execute assigned work.

### VS-08 — Workshop Floor and Scheduling

**Related features:** F-009, F-010

Included:

- Five service bays.
- Vehicle location.
- Workshop timeline.
- Mechanic availability.
- Appointment schedule.
- Assignment overview.
- Job priority.
- Blocked-job visibility.

Acceptance:

- [x] Five bays are configurable.
- [x] Vehicles can be assigned to bays.
- [x] Bay conflicts are detected.
- [x] Mechanics and workloads are visible.
- [x] Admin can assign and reassign mechanics.
- [x] Workshop status updates are synchronized.

### VS-09 — Service Operations

**Related features:** F-008

Included:

- Service order operations.
- Operation templates.
- Custom operations.
- Operation dependencies.
- Parallel operations.
- Sequential operations.
- Task checklists.
- Progress history.

Acceptance:

- [x] Service order supports multiple operations.
- [x] Operations can execute in parallel when allowed.
- [x] Sequential dependencies are enforced.
- [x] Completion updates the appropriate workflow.
- [x] Invalid transitions are rejected.

### VS-10 — Mechanic Workspace

**Related features:** F-009, F-017

Included:

- Mechanic dashboard.
- Assigned operations.
- Work instructions.
- Checklists.
- Progress updates.
- Pause/resume.
- Assistance requests.
- Additional findings.

Acceptance:

- [x] Mechanic sees assigned work.
- [x] Mechanic can start and pause work.
- [x] Mechanic can complete tasks.
- [x] Mechanic can report findings.
- [x] Mechanic can request assistance.
- [x] Admin sees updates without manual refresh.

### M3 Exit Criteria

- [x] A vehicle can move from approved estimate to active workshop execution.
- [x] Multiple mechanics can work on one vehicle with independently tracked operations.
- [x] 123/123 tests passing with zero static analysis issues.
- [x] Playwright CLI multi-role E2E verification complete on localhost web with remote Supabase PostgreSQL.

---

# M4 — Inventory & Cost Management

**Outcome:** Administrators can manage physical stock and mechanics can request and consume parts.

### VS-11 — Part Catalog

**Related features:** F-011, F-012

Included:

- Part catalog.
- Categories.
- SKU.
- Unit of measurement.
- Purchase cost.
- Selling price.
- Minimum stock.
- Stock balances.

Acceptance:

- [x] Admin can create parts.
- [x] Admin can edit part information.
- [x] Purchase and selling prices are separate.
- [x] Stock balances are visible.

### VS-12 — Stock Receiving and Adjustment

**Related features:** F-011, F-012

Included:

- Manual stock receiving.
- Manual stock adjustment.
- Movement history.
- Weighted-average cost.
- Adjustment reasons.

Acceptance:

- [x] Admin can receive stock.
- [x] Admin can adjust stock.
- [x] Every movement creates a ledger entry.
- [x] Cost calculations are correct.
- [x] Stock discrepancies are auditable.

### VS-13 — Reservation and Part Requests

**Related features:** F-011

Included:

- Stock reservation.
- Mechanic part request.
- Admin fulfillment.
- Partial fulfillment.
- Unavailable part.
- Reservation release.

Acceptance:

- [x] Stock can be reserved for an operation.
- [x] Mechanics can request parts.
- [x] Admin can fulfill requests.
- [x] Insufficient stock is handled.
- [x] Other independent operations remain available.
- [x] Notifications are generated.

### VS-14 — Consumption and Returns

**Related features:** F-011, F-012

Included:

- Part issue.
- Actual consumption.
- Unused returns.
- Damaged stock handling.
- Operation cost reconciliation.

Acceptance:

- [x] Mechanics record actual usage through authorized workflows.
- [x] Unused parts can return to inventory.
- [x] Inventory ledger remains consistent.
- [x] Service operation receives the correct part cost.
- [x] Negative available stock is prevented.

### VS-15 — Mechanic Compensation

**Related features:** F-016

Included:

- Base salary configuration.
- Incentive rules.
- Contribution splits.
- Earnings history.
- Approved adjustments.

Acceptance:

- [x] Admin can configure salary.
- [x] Admin can configure incentives.
- [x] Multiple mechanics can share incentives.
- [x] Incentives are tied to completed eligible work.
- [x] Mechanics can view their earnings.
- [x] Adjustments are auditable.

### M4 Exit Criteria

- [x] A complete service operation can reserve parts, consume stock, calculate costs and generate mechanic incentives.
- [x] Invariant enforced at database level: non-negative available stock via generated stored column and check constraint (`quantity_available >= 0`).
- [x] 137/137 unit and widget tests passing with zero static analysis issues.
- [x] Playwright CLI multi-role E2E verification complete on localhost web with remote Supabase PostgreSQL (13 visual proofs recorded: `e2e_m4_*.png`).

---

# M5 — Completion and Finance

**Outcome:** Completed work can pass QC, be billed, paid and handed over.

### VS-16 — Quality Control

**Related features:** F-014

Included:

- QC templates.
- QC checklist.
- QC assignment.
- Pass/fail.
- Correction workflow.

Acceptance:

- [x] Eligible service orders can enter QC.
- [x] QC can pass or fail.
- [x] Failed QC records a reason.
- [x] Failed work can return for correction.
- [x] Passed QC enables final billing.

### VS-17 — Invoice Generation

**Related features:** F-015

Included:

- Invoice creation.
- Historical pricing.
- Parts and labor totals.
- Tax.
- Insurance coverage.
- Deposits.
- Outstanding balances.

Acceptance:

- [x] Invoice reflects authorized completed work.
- [x] Historical prices are preserved.
- [x] Tax is calculated correctly.
- [x] Deposits are reconciled.
- [x] Outstanding balance is accurate.
- [x] Invoice cannot be silently altered after finalization.

### VS-18 — Simulated Payment

**Related features:** F-015

Included:

- Cash.
- QRIS simulation.
- Card simulation.
- Bank transfer simulation.
- Partial payment.
- Change calculation.
- Payment history.
- Receipt.

Acceptance:

- [x] Cash payment calculates change.
- [x] Simulated external payment records a reference.
- [x] Duplicate payment is prevented.
- [x] Outstanding balance updates.
- [x] Receipt is available.
- [x] Refunds and adjustments are auditable.

### VS-19 — Vehicle Handover

**Related features:** F-015

Included:

- Handover checklist.
- Customer confirmation.
- Responsible admin.
- Handover timestamp.
- Final service closure.

Acceptance:

- [x] QC must pass before handover.
- [x] Payment requirements must be satisfied or explicitly overridden by authorized policy.
- [x] Handover is recorded.
- [x] Service history is preserved.
- [x] Customer receives completion notification.

### M5 Exit Criteria

- [x] A complete service order can be completed, inspected, invoiced, paid and physically handed over.
- [x] Supabase PostgreSQL migration `20261124090000_m5_completion_and_finance.sql` applied with RLS and 6 transactional RPCs (`submit_order_for_qc`, `record_qc_result`, `return_to_repair_from_qc`, `generate_service_order_invoice`, `record_invoice_payment`, `record_vehicle_handover`).
- [x] 191/191 unit and widget tests passing cleanly with 0 static analysis issues.
- [x] Playwright CLI multi-role E2E visual verification complete on localhost web (`e2e_m5_01_admin_qc.png`, `e2e_m5_02_admin_invoices.png`, `e2e_m5_03_admin_handover.png`, `e2e_m5_04_customer_invoices.png`, `e2e_m5_05_mobile_invoices.png`).

---

# M6 — Communication and Customer Experience

**Outcome:** All roles receive timely updates and customers can independently follow their vehicles.

### VS-20 — Notification Infrastructure

**Related features:** F-017

Included:

- Notification event records.
- Persistent notifications.
- Role-specific notification routing.
- Read/unread state.
- Realtime subscriptions.
- Duplicate prevention.

Acceptance:

- [x] Admin receives operational notifications.
- [x] Mechanic receives assignment notifications.
- [x] Customer receives service notifications.
- [x] Notifications appear without manual refresh.
- [x] Notification history is preserved.
- [x] Duplicate notifications are prevented.

### VS-21 — Customer Service Tracking

**Related features:** F-002, F-017

Included:

- Vehicle dashboard.
- Active service tracking.
- Service timeline.
- Customer-visible findings.
- Estimate approval.
- Invoice access.
- Service history.

Acceptance:

- [x] Customer can see active vehicle service.
- [x] Customer sees appropriate workflow progress.
- [x] Customer can approve supplementary work.
- [x] Customer cannot access internal workshop data.
- [x] Completed services appear in history.

### VS-22 — Maintenance Reminders

**Related features:** F-018

Included:

- Date-based reminders.
- Odometer-based reminders.
- Reminder generation.
- Notification scheduling.
- Reminder history.

Acceptance:

- [x] Completed services can generate reminders.
- [x] Date-based reminders work.
- [x] Mileage-based reminders work.
- [x] Duplicate reminder processing is prevented.
- [x] Customer can view reminders.

### VS-23 — Reporting and Overview

**Related features:** F-019

Included:

- Daily workshop activity.
- Monthly workshop performance.
- Revenue.
- Outstanding invoices.
- Parts consumption.
- Mechanic workload.
- Low-stock overview.

Acceptance:

- [x] Admin can view daily activity.
- [x] Admin can view monthly reports.
- [x] Settled and outstanding revenue are distinct.
- [x] Inventory costs are represented correctly.
- [x] Mechanic workload is reportable.

### M6 Exit Criteria

- [x] All three roles receive appropriate notifications and the customer can follow a complete vehicle service without depending on the admin for every status update.
- [x] 209/209 automated unit and widget tests passing across entire repository.
- [x] Zero mock or hardcoded data: all M6 features backed by live Supabase PostgreSQL (`kxvoeqwelcmcvdfwxduu`), transactional RPCs, and Realtime channels.

---

# M7 — Integration, Quality and Release

**Outcome:** PitMate is stable, demonstrable and ready for university project delivery.

## VS-24 — Full Workflow Integration

Test the complete lifecycle:

- [x] Registered customer booking.
- [x] Registered customer walk-in.
- [x] Guest walk-in.
- [x] Vehicle registration.
- [x] Inspection.
- [x] Estimate.
- [x] Approval.
- [x] Mechanic dispatch.
- [x] Parallel operations.
- [x] Sequential operations.
- [x] Inventory reservation.
- [x] Part consumption.
- [x] Additional findings.
- [x] Supplementary approval/rejection.
- [x] QC.
- [x] Invoice.
- [x] Payment.
- [x] Handover.
- [x] History.
- [x] Notifications.
- [x] Maintenance reminders.

## VS-25 — Responsive and Usability Validation

- [x] Admin desktop interface reviewed.
- [x] Admin mobile interface reviewed (bottom nav capped at 4 items: Overview, Floor, Bookings, Invoices).
- [x] Mechanic mobile interface reviewed (bottom nav capped at 4 items: My Work, Workspace, Inspection, Earnings).
- [x] Customer mobile interface reviewed (bottom nav capped at 4 items: Garage, Book Service, Tracking, Invoices).
- [x] Dialog consistency reviewed.
- [x] Form validation reviewed.
- [x] Empty/loading/error states reviewed.
- [x] Navigation consistency reviewed across all 3 roles.
- [x] Accessibility and touch targets reviewed; zero overflow validated on 320px, 375px, 425px, 768px, 1280px viewports via Playwright E2E suite.

## VS-26 — Security and Regression

- [x] RLS policies tested across roles.
- [x] Role isolation tested (Admin, Mechanic, Customer).
- [x] Guest data protection tested.
- [x] Financial access tested.
- [x] Inventory concurrency tested.
- [x] Duplicate transaction prevention tested.
- [x] Realtime authorization tested.
- [x] Full automated suite passes: 216/216 tests passing cleanly.
- [x] Flutter analysis passes: 0 issues found.
- [x] Critical business workflows manually and E2E verified via Playwright.

## VS-27 — Lite Seed

**Timing:** After core workflows are functional.

Purpose: Smoke testing.

Include only a small number of:

- Admin.
- Mechanics.
- Customers.
- Vehicles.
- Service templates.
- Spare parts.
- One or two bookings.
- One walk-in.
- One active service order.

Acceptance:

- [x] Lite seed can be applied safely.
- [x] Core screens populate.
- [x] Core workflows can be tested.
- [x] Seed is isolated from production.
- [x] Repeated execution does not create uncontrolled duplicates.

## VS-28 — Full Workshop Seed

**Timing:** After all P0 workflows are implemented and integrated.

Purpose: Simulate a busy operational workshop.

Include:

### Accounts
- Multiple administrators where applicable.
- Multiple mechanics.
- Multiple registered customers.
- Guest customer records.

### Fleet
- Different vehicle types.
- Multiple vehicles per customer.
- Different service histories.

### Workshop
- Five occupied/available bay combinations.
- Waiting vehicles.
- Active vehicles.
- Blocked vehicles.
- QC vehicles.
- Ready-for-pickup vehicles.

### Service operations
- Inspection.
- Oil replacement.
- Tire replacement.
- Brake maintenance.
- Engine maintenance.
- Electrical repairs.
- Custom repair operations.
- Multiple mechanic assignments.
- Parallel and sequential tasks.

### Inventory
- Normal stock.
- Low stock.
- Out of stock.
- Reserved stock.
- Issued stock.
- Consumed stock.
- Returned stock.
- Stock adjustments.

### Finance
- Different estimates.
- Approved and rejected proposals.
- Supplementary proposals.
- Cash payments.
- Simulated QRIS payments.
- Simulated card payments.
- Deposits.
- Outstanding balances.
- Completed invoices.
- Mechanic earnings.

### Notifications
- Booking updates.
- Assignment alerts.
- Part request alerts.
- Customer approval requests.
- Service progress.
- Completion alerts.
- Maintenance reminders.

Acceptance:

- [x] All three roles can log in.
- [x] Full seed is deterministic.
- [x] Seed represents realistic workflow combinations.
- [x] Every financial record is internally consistent.
- [x] Every inventory movement reconciles.
- [x] Seed data supports complete demonstrations.
- [x] Production database cannot be seeded accidentally.

## VS-29 — Documentation and Release

- [x] README finalized.
- [x] PRD synchronized with M7 profile management and responsive rules.
- [x] DESIGN synchronized with 4-item mobile nav and 320px viewport standard.
- [x] ARCHITECTURE synchronized with PKCE link recovery flow and profile state.
- [x] DATABASE_SCHEMA finalized and updated with M7 status.
- [x] TESTING finalized with Playwright responsive matrix and E2E scripts.
- [x] SEED_STRATEGY finalized.
- [x] CHANGELOG updated with 1.6.0-m7 release notes.
- [x] AGENTS.md verified against release contract.
- [x] Final demo scenarios prepared.
- [x] Android build verified.
- [x] Web build verified.
- [x] Known limitations documented.

### M7 Exit Criteria

The application passes its defined acceptance and regression tests (216/216 passing), supports complete demonstration workflows, enforces responsive usability down to 320px viewport width, provides universal profile editing, handles PKCE recovery links, and has synchronized technical documentation across all project artifacts.

---

# M8 — Printable Invoice Export, Lifecycle Hardening & Full 3-Role E2E

**Outcome:** Every core Admin, Mechanic, and Customer workflow operates end-to-end against live Supabase PostgreSQL, including `docs/Invoice.png`-faithful PNG/JPG/A4-Print invoice export and configurable PPN tax.

### Tasks

- [x] Implement `PrintableInvoiceSheet` matching `docs/Invoice.png` layout, hydrated by `get_invoice_export_payload`.
- [x] Implement `InvoiceExportService` supporting PNG export, JPG export, and cross-platform Phone/Web A4 print (`Printing.layoutPdf`).
- [x] Add workshop settings branding & configurable default `tax_percent` (`update_workshop_settings` RPC) plus per-invoice editable PPN tax rate (`PPN TAX (%)`), removing all hardcoded 11% tax copy.
- [x] Fix signup/customer auto-provisioning (`handle_new_user`, `ensure_customer_record`, `BookServiceScreen` self-healing fallback).
- [x] Add Admin customer Edit, Add Vehicle (`_AdminEditCustomerSheet`), Manual New Booking (`_AdminNewBookingSheet`), available bay filtering, bay maintenance toggles, Inventory purchase cost edit, Inventory search race guard (`_loadRequestSeq`), and inventory transaction RPC column fixes (`20261202010000`).
- [x] Enable multi-mechanic dispatch (Lead, Helper chips, per-task assignment), Additional Findings + follow-up inspection assignment (`create_additional_inspection`), Mechanic `FINISH & SUBMIT INSPECTION` CTA, Disappearing Checklists fix across Start/Pause/Resume/Complete, 100x IDR formatting fix, and Mechanic My Earnings RLS (`"Mechanics view own earnings"`) + Admin `MARK PAID` ledger (`mark_mechanic_earning_paid`).
- [x] Complete QC (`PASS ALL 5 CHECKS` + `NotificationBellButton`), Handover closure (`COMPLETE HANDOVER & FINISH SERVICE` -> History + `generate_service_order_reminders` + bay release), WIB reports (`COMPLETED & HANDED OVER ORDERS` + date/month switchers), Admin `NEW REMINDER`, and Customer multi-order tracking + `COMPLETED SERVICE HISTORY`.
- [x] Execute full 19-flow concurrent 3-role Playwright E2E suite (`test_e2e/m8_full_e2e_test.js`) passing cleanly with zero JS errors and zero overflow across desktop & 375px mobile, plus Android debug APK build verification.

### M8 Exit Criteria

`flutter analyze` (0 issues), `flutter test` (266/266 passing), `flutter build web --release`, `flutter build apk --debug`, and `node test_e2e/m8_full_e2e_test.js` (19/19 concurrent 3-role E2E flows passing + visual proof verification against `docs/Invoice.png`) all pass cleanly with synchronized canonical docs and `docs/HANDOFF_M8.md`.

---

# M9 — Final Verification Pass, Lifecycle State Guards & Floor Operations Parity

**Outcome:** Every stage across Customer, Mechanic, and Admin portals enforces strict backend/PostgreSQL and UI transition guards, exposes complete Admin Floor coordination (assistance helper dispatch, additional findings triage, supplementary dispatch vs active repair state, and part consumption ledger), and passes live 3-role end-to-end Playwright verification.

### Tasks

- [x] Harden 18 workflow RPCs in `supabase/migrations/20261209000000_m9_lifecycle_guards_and_floor_coordination.sql` and expose supplementary estimate tracking fields in `get_customer_service_tracking`.
- [x] Enforce Admin booking verify-before-intake gate, intake mechanic assignment, Workshop Floor Assistance Requests & Additional Findings triage, Dispatch idempotency (`DISPATCH SUPPLEMENTARY` vs `REPAIR ACTIVE`), terminal part fulfillment caps + `Recorded Part Usage & Returns` ledger, Overview triage alerts, Review duplicate-estimate lock, Estimate Builder draft-only editing, and QC finalized locks.
- [x] Enforce Mechanic claim-before-edit & submitted inspection locks, completed-task operational lock, live `TASK ASSISTANCE STATUS`, strict issued-minus-recorded `RECORD USAGE` bounds, plus Customer active-order duplicate booking block, tracking guidance banners, supplementary approval routing, and `EstimateStatus.sent`-only approval gates.
- [x] Expand unit/widget coverage (+32 M9 tests to `298/298` passing) and execute `test_e2e/m9_final_verification_e2e_test.js` (`9/9` flows passing against live Supabase `SO-202612-0012` with `0` JS errors and `0` horizontal overflow at 1280px & 375px).

### M9 Exit Criteria

`flutter analyze --no-pub --no-fatal-infos` (0 errors, 0 warnings), `flutter test --no-pub -r compact` (298/298 passing), `flutter build web --release --no-pub`, `supabase migration list` (18/18 synced), and `NODE_PATH=/usr/lib/node_modules node test_e2e/m9_final_verification_e2e_test.js` (9/9 concurrent 3-role flows passing) all pass cleanly with synchronized canonical docs and `docs/HANDOFF_M9.md`.

---

# 4. Current Focus

## Current milestone

M9 — Complete (All M0–M9 Milestones Complete).

## Why this is next

Production deployment sign-off / stakeholder review.

## Dependencies

- Approved PRD.
- Approved DESIGN.
- Approved architecture.
- Flutter toolchain.
- Supabase account/project.
- Git repository.
- Antigravity IDE.

## Expected result

A clean Flutter project that can communicate with the new Supabase environment and reproduce its initial schema.

## Verification

- Android launch.
- Web launch.
- Supabase connectivity.
- Database migration test.
- Git repository verification.

## Blockers

- New repository location not established.
- New Supabase project not established.
- Exact dependency versions not selected.
- Design prototype not yet approved.

---

# 5. Next Actions

1. Review M10 deliverables and `docs/HANDOFF_M10.md`.
2. Verify live production/staging Supabase backup and deployment checklist before release.
3. Keep `docs/UI_CONTRACT.md` and canonical documents synced for any future M11 work.

---

# 6. Risks and Blockers

| Item | Impact | Next action | Status |
|---|---|---|---|
| RLS complexity | High | Test role isolation | Pending |
| Guest customer linking | High | Define identity linking flow | Pending |
| Inventory concurrency | High | Test atomic reservations | Pending |
| Financial calculations | High | Establish calculation tests | Pending |
| Realtime synchronization | High | Multi-client PoC | Pending |
| Scheduled notifications | Medium | Test scheduled processing | Pending |
| Responsive workshop board | Medium | Prototype review | Pending |
| Database reset | High | Establish separate environment | Pending |

---

# 7. Change History

| Date | Change |
|---|---|
| 2026-11-20 | Initial milestone structure established |
| 2026-11-20 | Clean-slate development strategy approved |
| 2026-11-20 | Vertical slices defined |
| 2026-11-20 | Three-stage seed strategy established |
| 2026-12-02 | Milestone M8 completed and verified across 266 unit/widget tests, 19-flow 3-role Playwright E2E, Web release & Android debug APK builds |
| 2026-12-09 | Milestone M9 completed and verified across 18/18 PostgreSQL migrations, 298/298 unit/widget tests, Web release build, and 9/9 live 3-role lifecycle-guard Playwright E2E flows |
| 2026-12-09 | Milestone M10 completed and verified across 19/19 PostgreSQL migrations, 349/349 unit/widget tests, Web release build, and 3/3 live 3-role Realtime Notification & Dynamic Service Template Playwright E2E flows |

---

# Project Management Rules

1. MILESTONE.md is the overview, not a replacement for GitHub Issues.
2. Each vertical slice must have bounded scope.
3. Each issue must have acceptance criteria.
4. Do not implement dependent features before required foundations are validated.
5. Update milestone status only with evidence.
6. Do not mark a milestone complete just because the code compiles.
7. Record blockers rather than silently skipping them.
8. Update documentation when approved requirements change.
9. Keep all work traceable to PRD feature IDs.
10. Every completed vertical slice must have a demonstrable outcome.
