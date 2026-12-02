# PitMate Feature Handoff: Invoice Export, Print & Dynamic PPN Settings (Milestone M8)

> **Feature Domain:** Invoicing, Printable Export (PNG/JPG/Print) & Workshop Tax Settings (F-015)  
> **Status:** Implementation Complete & Verified  
> **Branch:** `feature/m8-invoice-export`

---

## 1. Strict Ownership & Scope
- Modified and created files strictly under:
  - `lib/features/invoices/`
  - `test/unit/invoices/`
  - `test/widget/invoices/`
- Zero edits to `app_router.dart`, `role_navigation.dart`, `pitmate_theme.dart`, `pubspec.yaml`, `supabase/migrations/`, or any other feature folder.
- Existing unstaged modification in `docs/MILESTONE.md` from workspace initialization was left untouched and excluded from commits.

---

## 2. Files Touched & Exported Entry Points

### Data Models (`lib/features/invoices/data/models/`)
- **`invoice_export_payload.dart`** (new):
  - `formatTaxPercent(double tax)` (formats e.g. `11.0 -> '11'`, `12.5 -> '12.5'`)
  - `WorkshopSettingsModel` (`taxPercent`, `maxDiscountPercent`, `workshopName`, `workshopAddress`, `workshopPhone`, `warrantyNotes`, `footerNote`; getters `name`, `address`, `phone`; parses both `workshop_settings` row and nested `get_invoice_export_payload.workshop` JSONB)
  - `ExportLaborLine`, `ExportPartLine`, `ExportPaymentLine`
  - `InvoiceExportPayload` (immutable model matching `public.get_invoice_export_payload` JSONB; all monetary fields stored as `int` cents / `BIGINT`)
- **`invoice_model.dart`** (updated):
  - Updated `isPaid` and `isPartiallyPaid` so `InvoiceStatus.cancelled` is never treated as paid or partially paid.

### Repository (`lib/features/invoices/data/repositories/`)
- **`invoice_repository.dart`** (updated):
  - Added to `IInvoiceRepository` and `InvoiceRepository`:
    - `fetchWorkshopSettings()` querying `workshop_settings` (`id = 1`, `maybeSingle()`)
    - `updateWorkshopSettings(...)` calling RPC `update_workshop_settings`
    - `fetchInvoiceExportPayload(String invoiceId)` calling RPC `get_invoice_export_payload(p_invoice_id)`
  - Preserved all existing methods (`generateInvoice` supports `taxPercent`, `recordPayment`, `recordRefund`, etc.) and enriched `fetchEligibleServiceOrdersForInvoice()` with approved estimate / task / part consumption fields for live pre-invoice tax estimation.

### Export & Print Services (`lib/features/invoices/services/`)
- **`invoice_export_service.dart`** (new):
  - `InvoiceExportService` & `invoiceExportServiceProvider`
  - `capturePngBytes(GlobalKey boundaryKey, {double pixelRatio = 2.5})`
  - `convertPngToJpgBytes(Uint8List pngBytes, {int quality = 92})` (composites onto opaque white canvas via `package:image`)
  - `buildPdfBytes(Uint8List pngBytes)` (centered A4 PDF via `package:pdf`)
  - `exportPng(...)`, `exportJpg(...)`, `printInvoice(...)` (`Printing.layoutPdf` via `package:printing`)
- **`invoice_downloader_stub.dart`**, **`invoice_downloader_web.dart`**, **`invoice_downloader_io.dart`** (new):
  - Conditional imports (`dart.library.js_interop` for Web `Blob` + `<a download>` via `package:web`; `dart.library.io` for temp file write + `Share.shareXFiles` via `path_provider` & `share_plus`).

### Presentation (`lib/features/invoices/presentation/`)
- **`widgets/printable_invoice_sheet.dart`** (new):
  - `PrintableInvoiceSheet` (`820.0` px `#FFFFFF` paper replica of `docs/Invoice.png` with `#111827` ink, `#E5E7EB` headers, `CustomPaint` car silhouette emblem, 3-row WO/Customer/Vehicle grid, Labor & Sparepart tables with totals & empty `-` handling, bottom Mekanik/Keterangan/Keluhan + summary box + `PAYMENT METHOD :`, 3-column warranty/service-kembali/signatures footer, optional `RepaintBoundary(key: boundaryKey)`).
- **`widgets/invoice_export_preview_dialog.dart`** (new):
  - `InvoiceExportPreviewDialog` (hydrates live `InvoiceExportPayload`, loading/error/retry states, optional `initialPayload` / `exportService` injection, `InteractiveViewer` + `FittedBox` responsive preview for 375px & 1280px, `Key('btn_export_png')`, `Key('btn_export_jpg')`, `Key('btn_print_invoice')`, `Key('btn_close_export_preview')` >= 44px height, disabled with progress indicator during export + SnackBar feedback).
- **`admin_invoices_screen.dart`** (updated):
  - Added `TAX & WORKSHOP SETTINGS` button (`Key('btn_tax_settings')`) and `_TaxAndWorkshopSettingsDialog` calling `updateWorkshopSettings` and refreshing live state.
  - Replaced read-only tax box in `_GenerateInvoiceDialog` with editable `TextFormField` (`Key('input_invoice_tax_percent')`) initialized from `workshop_settings.tax_percent` plus live tax & total estimate preview.
  - Replaced `_DigitalReceiptDialog` with `InvoiceExportPreviewDialog` via `VIEW / EXPORT` (`Key('btn_view_export_invoice_${inv.id}')`) on all non-cancelled invoices (`paid`, `partially_paid`, `issued`, `draft`).
  - Removed all hardcoded `11%` / `11% PPN` strings; fixed 375px responsiveness in header, `_buildFilterAndSearchControls`, and invoice cards; zero em dashes.
- **`customer_invoices_screen.dart`** (updated):
  - Removed all hardcoded `11%` / `11% PPN` strings.
  - Wired `InvoiceExportPreviewDialog` on Pending Settlements (`VIEW / EXPORT`) and Settled History (`RECEIPT / EXPORT`).
  - Preserved `PAY ONLINE` (`QRIS`, `Bank Transfer / VA`, `Saved Debit / Credit Card`) calling `recordPayment` RPC and refreshing into Settled History.
  - Replaced `Row + Spacer()` card sections with `Wrap` / `LayoutBuilder` for zero overflow on 375px mobile; zero em dashes.

---

## 3. Caveats & Operational Notes
- On Linux desktop environments where `share_plus` does not implement `shareXFiles` (`UnimplementedError`), `invoice_downloader_io.dart` saves the PNG/JPG cleanly to the system temporary directory and reports the file path; on iOS/Android it opens the native share sheet, and on Web it triggers browser download.
- `generate_service_order_invoice` in PostgreSQL computes authoritative totals server-side; the live total preview in `_GenerateInvoiceDialog` mirrors that logic using approved estimate items (or fallback task/part consumption data) when present on the fetched eligible order.
- Real end-to-end DB export & workshop settings updates require a live authenticated Supabase session (`admin` for `update_workshop_settings` and `generate_service_order_invoice`; `admin` or owning `customer` for `get_invoice_export_payload`).

---

## 4. Verification Results
- `flutter analyze`: **0 issues**
- `flutter test test/unit/invoices test/widget/invoices`: **34/34 PASSED** (`invoice_calculation_test.dart`, `invoice_export_service_test.dart`, `printable_invoice_sheet_test.dart`, `admin_invoices_screen_test.dart`, `customer_invoices_screen_test.dart`)
- `flutter test test/unit/core/business_rules_regression_test.dart`: **3/3 PASSED**
- `flutter build web --no-pub`: **PASSED** (`Built build/web`, Wasm dry run succeeded)
