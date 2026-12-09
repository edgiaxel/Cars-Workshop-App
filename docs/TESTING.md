# PitMate — Testing Specification & Procedures

> **Document:** TESTING.md  
> **Status:** Active — Clean Slate  
> **Version:** 2.0  
> **Related:** AGENTS.md, ARCHITECTURE.md, MILESTONE.md  

---

# 1. Testing Philosophy

Automated testing in PitMate protects business logic, data integrity, and role-based security:

1. **State Transitions**: Workflow transitions (Intake → Inspection → Estimate → Dispatch → Repair → QC → Invoiced → Paid → Handover) must be strictly validated.
2. **Financial Precision**: Money calculations, taxes, deposits, and invoice line items must prevent rounding discrepancy.
3. **Inventory Consistency**: Stock balances must always reconcile with the movement ledger.
4. **Security & RLS Boundaries**: Role restrictions (Admin, Mechanic, Customer) must be tested on both client routes and backend queries.

---

# 2. Test Structure

```text
test/
├── unit/            # Business models, calculations, state notifiers
├── widget/          # UI components, forms, role shells, theme rendering
└── integration/     # End-to-end user workflows and Supabase operations
```

---

# 3. Verification Commands

Run static analysis:
```bash
flutter analyze
```

Run test suite:
```bash
flutter test
```

Build verification:
```bash
flutter build web --release
flutter build apk --debug
```

---

# 4. Definition of Done for Tests

- Every new model or business logic module must include unit tests.
- Reusable UI components and role shells must include widget tests covering loading, error, and content states.
- All tests must pass cleanly before milestone completion.

---

# 5. Playwright CLI Localhost Web E2E Verification

For milestone validation, the orchestrator verifies end-to-end user workflows against a running localhost Flutter Web build using Playwright and automated node scripts (`test_e2e/m7_playwright_test.js` for M7 responsive/recovery matrix, `test_e2e/m8_full_e2e_test.js` for M8 full 3-role lifecycle E2E, `test_e2e/m9_final_verification_e2e_test.js` for M9 final guard & 3-role E2E verification, and `test_e2e/m10_notifications_and_templates_e2e_test.js` for M10 realtime top-popup notifications & dynamic service templates/packages):

### 5.1 Local Server Startup
```bash
# Serve Flutter web release build on port 3000
python3 -m http.server 3000 --bind 127.0.0.1 --directory build/web
```

### 5.2 Responsive Viewport Verification Matrix

All screens are validated across the following viewports with zero horizontal scroll (`scrollWidth == clientWidth`) and zero `RenderFlex` overflow:

| Viewport Category | Width x Height | Status | Notes |
|---|---|---|---|
| Compact Mobile | 320px x 640px | **PASSED** | Minimum width (iPhone SE / compact devices). Bottom bar capped at 4 items. |
| Standard Mobile | 375px x 667px / 812px | **PASSED** | Verified in M7, M8, and M9 across Admin, Mechanic, and Customer views. Zero overflow. |
| Large Mobile | 425px x 800px | **PASSED** | Large mobile portrait. Cards stack responsively. |
| Tablet | 768px x 1024px | **PASSED** | Tablet portrait. Top navigation bar with drawer access. |
| Desktop | 1280px x 800px | **PASSED** | Desktop layout. Persistent role sidebar, full inventory table actions, floor coordination cards, and printable invoice preview. |

### 5.3 M7 Automated Responsive & Auth Suite (`test_e2e/m7_playwright_test.js`)
```bash
node test_e2e/m7_playwright_test.js
```

Verified scenarios:
1. **Multi-Viewport Responsive Check:** Renders `/login` on 320px, 375px, 425px, 768px, 1280px without overflow.
2. **PKCE Password Recovery Interception:** Navigates to `http://127.0.0.1:3000/?code=64aa01ae-06bd-4afe-9f53-f0d4229e8319` and verifies automated redirection to `#/reset-password?code=...`.
3. **Forgot Password Screen & Registration Flow:** Validates email submission and customer onboarding.
4. **Universal Profile Screen (`/profile`) & 4-Item Mobile Bottom Nav:** Verified across roles.

### 5.4 M8 Full Concurrent 3-Role End-to-End Suite (`test_e2e/m8_full_e2e_test.js`)
```bash
node test_e2e/m8_full_e2e_test.js
```

Verified across 3 concurrent Playwright browser sessions (Admin, Mechanic 1 -> Mechanic 2, Customer) against localhost `build/web` + live Supabase PostgreSQL (`19/19 steps PASSED`, `0` uncaught JS page errors):
1. **Flow 1a & 1b:** Customer registration (auto DB record + sign out) & 3 concurrent role sign-ins.
2. **Flow 2:** Admin Walk-In Customer creation, Customer Edit, and Add Vehicle.
3. **Flow 3:** Workshop Floor 5-bay readiness & bay maintenance toggle.
4. **Flow 4:** Inventory population (`M8-OIL-*`, `M8-PAD-*`), WAC stock intake, Purchase Cost Edit, Stock Adjustment, and Movement Ledger verification.
5. **Flow 5:** Admin manual booking creation for existing customer.
6. **Flow 6:** Customer Add Vehicle & Book Service -> Admin Booking Approve & Intake Check-In -> Customer Live Tracking sync.
7. **Flow 7:** Mechanic 1 inspection evaluation (`MARK ALL 5 CATEGORIES GOOD` + `FINISH & SUBMIT INSPECTION`).
8. **Flow 8:** Admin Inspection Review -> Estimate Builder (2 Labor + 1 Part) -> Customer Estimate Approval.
9. **Flow 9:** Multi-mechanic dispatch (`Lead` Max + `Helper` Sergio + per-task assignment), Disappearing Checklists regression guard across `START OPERATION`, Part Request, Report Additional Finding, and Pause/Resume.
10. **Flow 10:** Admin follow-up inspection assignment & Part Issue -> Mechanic 2 completes 2nd inspection + Task 2 -> Mechanic 1 consumes part + completes Task 1 (`qc_pending`, 100x IDR regression guard).
11. **Flow 11:** Quality Control Fail/Return to Repair -> Mechanic rework completion -> Pass All 5 Checks -> Pass QC (`completed`).
12. **Flow 12:** Workshop Settings editable default PPN (12% & restored 11%), Invoice generation, `PrintableInvoiceSheet` preview parity check against `docs/Invoice.png`, `EXPORT PNG`, `EXPORT JPG`, and `PRINT` invocation.
13. **Flow 13:** Admin partial Cash settlement (cash tendered + change calculation) -> Customer remaining QRIS online payment -> Settled History + Receipt export.
14. **Flow 14:** Vehicle Handover (`Verify All` + `COMPLETE HANDOVER & FINISH SERVICE` -> History tab + bay release + auto reminders).
15. **Flow 15:** Admin Compensation `MARK PAID` ledger + Mechanic `My Earnings` live visibility.
16. **Flow 16:** Reports & Analytics Daily (`Asia/Jakarta` WIB) & Monthly `COMPLETED & HANDED OVER ORDERS` verification.
17. **Flow 17:** Service Reminders (auto-generated + Admin `NEW REMINDER` + `Process Due`), Notification Bell modal, and Customer `COMPLETED SERVICE HISTORY`.
18. **Flow 18:** Responsive 375px mobile viewport check & 0 uncaught JS errors across all 3 roles.


### 5.5 M9 Final 3-Role End-to-End & Guard Verification Suite (`test_e2e/m9_final_verification_e2e_test.js`)
```bash
NODE_PATH=/usr/lib/node_modules node test_e2e/m9_final_verification_e2e_test.js
```

Verified across 4 concurrent Chromium sessions (`Admin`, `Mechanic 1`, `Mechanic 2`, `Customer`) against localhost `build/web` + live Supabase PostgreSQL (`9/9 flows PASSED`, completed order `SO-202612-0012` / vehicle `B 2015 M9`, SKU `M9-OIL-122015`, `0` uncaught JS page errors, `0` horizontal overflow at 1280px & 375px):
1. **Flow 1 (Setup & Auth):** 4 concurrent sign-ins, fresh vehicle creation, unique SKU + 5L receiving intake, and available bay selection (`Bay 02`).
2. **Flow 2 (Booking Verification & Intake Guards):** `pending` booking check-in gate (`Verify booking before check-in`) -> `VERIFY / CONFIRM` -> Intake with inspection mechanic assigned (`Max Verstappen`) -> Customer `VIEW REPAIR TRACKER` (Cancel hidden) -> duplicate booking block (`TRACK ACTIVE SERVICE`).
3. **Flow 3 (Inspection Submission Lock):** Mechanic 5-category inspection + critical finding -> `FINISH & SUBMIT INSPECTION` -> read-only workspace lock (`BACK TO MY QUEUE`).
4. **Flow 4 (Estimate Finality & Customer Approval):** Admin `+ Labor` -> `Save Draft` -> `Publish to Customer` -> read-only Estimate Builder + Inspection Review duplicate-estimate lock -> Customer authorization + post-approval lock (`Waiting for Workshop Dispatch`).
5. **Flow 5 (Floor Dispatch Idempotency):** Admin `DISPATCH OPERATIONS` -> `CONFIRM & DISPATCH WORK` -> bay transitions to `REPAIR ACTIVE` hiding duplicate dispatch controls.
6. **Flow 6 (Mechanic Execution & Coordination Requests):** `START OPERATION` -> `PAUSE`/`RESUME` -> `REQUEST PART` (3L) -> `REPORT ADDITIONAL FINDING` -> `REQUEST ASSISTANCE` with live assistance status card.
7. **Flow 7 (Admin Floor Coordination & Part Issuance):** Admin `ASSIGN HELPER` (`Sergio Perez`) -> Mech 2 queue visibility -> `MARK RESOLVED` -> Finding `MARK REVIEWED` -> `OPEN REVIEW / ESTIMATE` -> `CREATE SUPPLEMENTARY ESTIMATE` -> Part Requests `ISSUE 3`.
8. **Flow 8 (Supplementary Dispatch, Bounded Usage & Completion Lock):** Customer supplementary approval -> Admin `DISPATCH SUPPLEMENTARY` -> Mechanic `RECORD USAGE` (`2 consumed, 1 returned`) + `'No unrecorded issued parts'` guard -> checklist completion + `COMPLETE WORK` locking workspace cleanly.
9. **Flow 9 (Usage Ledger, QC Finality, Billing, Handover & 375px Audit):** Admin `RECORDED PART USAGE & RETURNS` ledger -> QC `PASS ALL 5 CHECKS` & `PASS QUALITY CONTROL` -> Invoice generation -> Customer QRIS `CONFIRM PAYMENT` & export preview close -> Vehicle Handover (`Verify All` + `COMPLETE HANDOVER & FINISH SERVICE`) -> Customer `COMPLETED SERVICE HISTORY` -> 375px viewport audit across Admin, Mechanic, and Customer portals.

---

### 5.6 M10 Realtime Notifications & Dynamic Service Templates E2E Suite
```bash
NODE_PATH=/usr/lib/node_modules node test_e2e/m10_notifications_and_templates_e2e_test.js
```

Verified across concurrent Chromium sessions (`Admin`, `Mechanic 1`, `Customer`) against localhost `build/web` + live Supabase PostgreSQL/Realtime (`3/3 flows PASSED`, `0` uncaught JS/console errors, `0` horizontal overflow across `320px`, `375px`, `768px`, and `1280px` in both `light` and `dark` themes, `349/349` unit/widget tests passing):
1. **Flow 1 (Live Top-Popup Notifications & Scoped 3-Check Oil Change Lifecycle):** Customer submits `Oil Change Service` (`TPL-OIL`) booking -> Admin receives live top popup & taps to confirm (`AdminBookingsScreen`) -> Customer receives booking confirmation top popup -> Admin checks in `SO-202612-0024` -> Mechanic receives live top popup, verifies scoped 3-item checklist + `MARK ALL 3 ITEMS GOOD`, and submits -> Admin applies 1-click estimate defaults & publishes -> Customer receives estimate top popup & approves -> Admin dispatches -> Mechanic completes -> Admin runs dynamic scoped QC (`PASS ALL 3 CHECKS`), generates invoice -> Customer receives payment top popup & settles QRIS -> Admin completes handover (`Bay 02` released) -> Customer receives handover completion popup.
2. **Flow 2 (Dynamic Catalog CRUD, 4-Tire Package & Runtime Custom Checklist Persistence):** Admin creates `TPL-M10-938666` on `/admin/service-catalog`, toggles active state, creates `4-Tire Replacement Package` (`PKG-4-TIRES`) intake `SO-202612-0025`, and Mechanic adds `Hub Torque Check 938666` via `Customize Checklist` -> verified persisted across browser reload -> cleanup cancels test orders and removes temporary template cleanly.
3. **Flow 3 (Responsive Mobile/Tablet/Desktop & Dark/Light Matrix):** Verifies zero horizontal scroll overflow (`scrollWidth <= innerWidth`) across `320px`, `375px`, `768px`, and `1280px` viewports in both Light and Dark themes on `/admin/service-catalog`, `/admin/qc`, `/mechanic`, and `/customer/book`.
