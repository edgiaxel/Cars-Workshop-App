# Milestone M8 Handoff — Invoice Export, Lifecycle Hardening & Full E2E Audit

> **Milestone:** M8 (Printable Invoice Export, Refinements & End-to-End Verification)  
> **Status:** Completed & Verified  
> **Date:** 2026-12-02  
> **Backend:** Supabase PostgreSQL 17 (`Cars-Workshop-App` / `kxvoeqwelcmcvdfwxduu`)  
> **Branch:** `main`  
> **Test Pass Rate:** 266 / 266 passing (100%)  
> **Static Analysis:** `flutter analyze` — `No issues found!`  
> **Playwright 3-Role E2E:** 19 / 19 steps PASSED cleanly (`0` JS page errors)

---

## 1. Executive Summary

Milestone M8 completed printable invoice export/printing matching [`docs/Invoice.png`](Invoice.png), dynamic configurable PPN tax rates, workshop branding settings, customer self-healing signup/login, admin customer & booking enhancements, multi-mechanic team dispatch, persistent mechanic checklists, full QC/Handover/Reports/Reminders closure, and a comprehensive 19-flow concurrent 3-role Playwright E2E test suite verifying the entire application against live Supabase PostgreSQL.

---

## 2. Completed Features & Bug Fixes

### 2.1 Printable Invoice Export & Dynamic PPN (`lib/features/invoices/`)
- **`PrintableInvoiceSheet` (`lib/features/invoices/presentation/widgets/printable_invoice_sheet.dart`)**: Reproduces the `docs/Invoice.png` Bengkel template on an 820px crisp white paper surface (`Car` emblem, header, `#INV-...`, 3-row metadata grid, `Item Layanan/Jasa/Service:` 8-column table with `MEKANIK`, `Item Brg/Sparepart:` 7-column table, subtotals, boxed `SUBTOTAL` / `PPn (%)` / `DISKON` / `TOTAL TAGIHAN` / `BAYAR & Sisa Tagihan` / `PAYMENT METHOD`, `Garansi Service`, `SERVICE KEMBALI`, Customer/Admin signatures, and footer).
- **`InvoiceExportService` (`lib/features/invoices/services/invoice_export_service.dart`)**:
  - `EXPORT PNG`: Captures hi-res `RepaintBoundary` bytes and downloads (Web via `package:web`) or shares/saves (Mobile via `path_provider` + `share_plus`).
  - `EXPORT JPG`: Encodes image via `package:image` to JPEG (quality 92) and exports cleanly.
  - `PRINT`: Wraps rendered invoice onto A4 PDF (`package:pdf`) and opens native print dialog (`Printing.layoutPdf` via `package:printing`) on both Phone and Web.
- **`InvoiceExportPreviewDialog` (`lib/features/invoices/presentation/widgets/invoice_export_preview_dialog.dart`)**: Live preview and one-tap export/print modal available across Admin Billing and Customer Billing (Pending & Settled History).
- **Dynamic Workshop Settings & Editable PPN**: Added workshop settings dialog (`update_workshop_settings` RPC), per-invoice `PPN TAX (%)` override in Invoice Generator, and dynamic `${formatTaxPercent(taxPercent)}% PPN` labels removing hardcoded `11%` strings.

### 2.2 Auth, Customers, Bookings, Floor & Inventory (`lib/features/auth/`, `lib/features/admin/`, `lib/features/bookings/`, `lib/features/inventory/`, `lib/features/workshop/`)
- Fixed signup/login/OTP customer provisioning (`AuthRepository`, `handle_new_user()`, `ensure_customer_record()` RPC, `BookServiceScreen` self-healing fallback).
- Added Edit Customer & Add Vehicle (`_AdminEditCustomerSheet`) on `AdminCustomersScreen`.
- Added Manual New Booking (`_AdminNewBookingSheet`) on `AdminBookingsScreen` and preserved search filter across refresh via `_searchController`.
- Filtered `CustomerIntakeModal` bay selector to `available` bays; added bay maintenance toggle and quick status actions on `AdminWorkshopFloorScreen`.
- Fixed `InventoryRepository` `purchaseCostCents` edit, added `_loadRequestSeq` stale-response guard on `AdminInventoryScreen`, and adjusted 1280px `DataTable` action spacing.
- Added multi-mechanic team selection (Lead + Helper chips + per-task assignment) on `DispatchOperationsModal` (`dispatch_order_operations` with `p_helper_mechanic_ids`).
- Added additional findings review, `ASSIGN ADDITIONAL INSPECTION` (`create_additional_inspection` RPC), `CREATE SUPPLEMENTARY ESTIMATE`, and fixed `_fetchActiveMechanics` query (`phone_number` instead of nonexistent `email`) on `AdminInspectionReviewScreen`.
- Fixed `AdminMechanicEarningsScreen` to display all mechanics plus `ACCRUED & APPROVED OPERATION INCENTIVES` ledger and `MARK PAID` (`mark_mechanic_earning_paid`).

### 2.3 Mechanic Inspection, Workspace & Earnings (`lib/features/mechanic/`, `lib/features/service_operations/`)
- Fixed **Disappearing Checklists** bug across `START OPERATION`, `PAUSE`, `RESUME`, and `COMPLETE WORK` (`_loadTask(overrideTaskId: ...)`).
- Fixed 100x IDR formatting bug on consumed part totals (`CurrencyFormatter.formatIdr(c.totalCostCents)`).
- Added `MARK ALL 5 CATEGORIES GOOD`, `FINISH & SUBMIT INSPECTION` CTA, and multi-inspection switcher on `InspectionWorkspaceScreen`.
- Added team support card visibility on `MechanicHomeScreen` and live RLS-backed earnings ledger (`"Mechanics view own earnings"`) on `MechanicEarningsScreen`.

### 2.4 QC, Handover Completion, Reports, Reminders & Customer Portal
- Added `NotificationBellButton` and `PASS ALL 5 CHECKS` on `AdminQcScreen` and `AdminHandoverScreen`.
- Fixed Handover active order/invoice join, added `COMPLETE HANDOVER & FINISH SERVICE` closing orders to `Handover History`, freeing bays, and triggering `generate_service_order_reminders`.
- Added WIB (`Asia/Jakarta`) date/month switchers and `COMPLETED & HANDED OVER ORDERS` section to `AdminReportsScreen`.
- Added `NEW REMINDER` modal (`create_maintenance_reminder` RPC) on `AdminRemindersScreen` and multi-order selector + `COMPLETED SERVICE HISTORY` on `CustomerTrackingScreen`.

---

## 3. Database Migrations Added in M8

| Migration | Scope |
|---|---|
| `supabase/migrations/20261202000000_m8_refinements_invoice_export_and_lifecycle.sql` | `workshop_settings` branding columns & `update_workshop_settings`, `handle_new_user` & `ensure_customer_record`, `mechanic_earnings` RLS `"Mechanics view own earnings"` & `mark_mechanic_earning_paid`, `dispatch_order_operations` helpers, `create_additional_inspection`, QC hardening, dynamic tax invoicing & `get_invoice_export_payload`, `record_vehicle_handover` auto-reminders & `create_maintenance_reminder`, WIB report windowing |
| `supabase/migrations/20261202010000_fix_inventory_transactions_rpcs.sql` | Fixed `inventory_transactions` insert columns in `consume_and_return_parts` and `reject_part_request` |
| `supabase/migrations/20261202020000_fix_get_invoice_export_payload.sql` | Fixed `ORDER BY` alias (`paid_at`) inside `get_invoice_export_payload` payment aggregation subquery |

All 17 project migrations (`20261122000000`–`20261202020000`) are synchronized 1:1 with remote Supabase (`kxvoeqwelcmcvdfwxduu`).

---

## 4. Verification & Evidence

1. **Static Analysis:** `flutter analyze` -> `No issues found!`.
2. **Automated Test Suite:** `flutter test --no-pub -r compact` -> `266 / 266` passing (`0` skipped, `0` failed).
3. **Web Release Build:** `flutter build web --release --no-pub` -> succeeded (`Built build/web`).
4. **Android Debug APK Build:** `flutter build apk --debug --no-pub` -> succeeded (`Built build/app/outputs/flutter-apk/app-debug.apk`).
5. **Concurrent 3-Role Playwright E2E (`node test_e2e/m8_full_e2e_test.js`):**
   - `19 / 19` steps (`Flow 1a`, `Flow 1b`, `Flow 2`..`Flow 18`) **PASSED** against localhost `build/web` + live Supabase (`SO-202612-0026`).
   - Verified valid exported PNG (`406610B`) and JPG (`638975B`) invoice downloads, `PRINT` invocation, editable 12% -> 11% PPN setting, `COMPLETED & HANDED OVER ORDERS`, 375px mobile responsive layouts, and `0` uncaught JS page errors.

---

## 5. Known Limitations & Next-Milestone Readiness

- **iOS Physical Device Print / Build:** Not executed on this Linux host (Xcode unavailable); Android APK built and Web print verified (`Printing.layoutPdf`).
- **Simulated Payments:** Cash change and online QRIS/Card/VA settlement continue using pit-workshop simulated transaction tracking per PRD DEC-010 (no third-party payment gateway integration).
- **Per-Feature Subagent Notes:** Preserved at `lib/features/invoices/HANDOFF.md`, `lib/features/admin/HANDOFF.md`, `lib/features/mechanic/HANDOFF.md`, `lib/features/handover/HANDOFF.md`, and `lib/features/reports/HANDOFF.md`.
- **Clean State:** Temporary Playwright screenshot/download directories removed; worktree clean on `main`.
