# PitMate Exam & Fast-Modification Cheat Sheet (`EXAM_QUICK_MAP.md`)

> **Disposable local quick-reference file** (untracked throwaway map for fast exam edits; delete whenever finished).

## AI Instructions for a New Session (STRICT READ-ONLY COACH MODE)
When the user asks how to change UI, colors, titles, cards, routes, fields, or business behavior during an exam:
1. **DO NOT EDIT FILES.** You are a coach only. The user MUST type and apply all edits themselves. Never call `edit_file`, `write_file`, or edit commands on the codebase.
2. **DO NOT ASK QUESTIONS.** Never ask for clarification, options, or confirmation. Pick the most direct standard approach and answer immediately in the very first reply.
3. **Read ONLY this file first.** Do NOT scan the repository, run `find`, or read unrelated docs (`PRD.md`, `HANDOFF.md`, etc.).
4. **Answer in seconds:** If exact lines are already listed here, answer directly without opening extra files. Only read the specific target file range (using `read_file` with tight `StartLine`/`EndLine`) when you need exact surrounding code lines to show the user.
5. **Multi-file changes:** Clearly number every file in order (`File 1`, `File 2`, ...) with clickable `file://` path + exact line numbers + exact Before/After code snippet so the user can copy-paste straight into their editor.
6. **Preserve invariants in your instructions:**
   - Remind only if relevant: money uses integer cents (`int` / PostgreSQL `BIGINT`) formatted via `CurrencyFormatter.formatIdr(cents)`.
   - Use semantic tokens (`AppColors`, `AppSpacing`, `AppTypography`, `PitCard`, `StatusBadge`) preserving Light & Dark mode.
   - Keep existing `Key(...)` widget test identifiers intact.
7. **End every answer with the reload key:**
   - UI / text / card / color edits -> tell user to press **`r`** (hot reload) in `flutter run -d chrome`.
   - `main.dart`, `app_router.dart`, `RoleNavigation`, or state/provider changes -> tell user to press **`R`** (hot restart).

---

## 1. Global Config, Theme, Shared UI & Routing

| What you want to inspect or change | Exact File | Exact Lines / Symbols |
|---|---|---|
| **App name / version / Supabase config** | `lib/config/app_config.dart` | `AppConfig.appName` (L10), `appVersion` (L13), `supabaseUrl` (L16), `supabaseAnonKey` (L22) |
| **Root boot, ThemeMode, ProviderScope, Router** | `lib/main.dart` | `main()` (L13), `PitMateApp` (L37), `theme: AppTheme.lightTheme` (L46), `darkTheme: AppTheme.darkTheme` (L47), `themeMode: ThemeMode.system` (L48), `RealtimeNotificationOverlay` (L50) |
| **Global colors (Light & Dark)** | `lib/app/theme/app_colors.dart` | Brand (`racingRed` L11, `accentRed` L12), Surfaces (`backgroundLight`/`Dark` L20-21, `surfaceLight`/`Dark` L24-25), Borders (L32-35), Text (L38-43), Semantic status (`success`, `warning`, `danger`, `info` L46-53), Plates (L56-57) |
| **Spacing, border radius & breakpoint** | `lib/app/theme/app_spacing.dart` | `space4`..`space48` (L11-17), `p4`..`p32` (L20-25), `radiusCard = 12.0` (L38), `mobileBreakpoint = 900.0` (L50) |
| **Fonts & text styles** | `lib/app/theme/app_typography.dart` | Barlow Condensed headings (`display*`, `headline*` L14-52), Space Grotesk (`spaceGroteskHeader` L55), Inter body/labels (L67-114), JetBrains Mono (`telemetry*` L117-139) |
| **Material 3 ThemeData builder** | `lib/app/theme/app_theme.dart` | `AppTheme.lightTheme` (L14), `AppTheme.darkTheme` (L47), shared `_buildTheme()` (L81) |
| **Standard card widget** | `lib/shared/widgets/pit_card.dart` | `PitCard` (L13): `padding`, `margin`, `color`, `borderColor`, `borderRadius`, `onTap`, `accentBorderLeft`, `accentBorderTop` |
| **Status pill widget** | `lib/shared/widgets/status_badge.dart` | `StatusBadgeType` enum (L8), `StatusBadge` + `.success` / `.warning` / `.inProgress` / `.queued` / `.danger` / `.info` (L23-61), `_resolveColor()` (L63) |
| **Logo widget** | `lib/shared/widgets/pitmate_logo.dart` | `PitMateLogo` (L7): `Icons.speed` (L40), `'PITMATE'` (L60), `'WORKSHOP OS'` (L70) |
| **Outer sidebar / mobile bar shell** | `lib/shared/widgets/responsive_role_scaffold.dart` | `ResponsiveRoleScaffold` (L33): desktop sidebar width 250px (`>= 900px`) vs mobile drawer + bottom bar (`< 900px`) |
| **All URL strings** | `lib/app/router/route_paths.dart` | `RoutePaths`: Auth (L6-12), Admin (L15-29), Mechanic (L32-35), Customer (L38-45) |
| **GoRouter, role guard & home redirects** | `lib/app/router/app_router.dart` | `appRouter` (L40), role landing switch `UserRole.admin`/`mechanic`/`customer` (L69-73), URL prefix guards `/admin`, `/mechanic`, `/customer` (L78-86), `routes: [...]` (L94+) |
| **Sidebar / mobile nav items & handler** | `lib/shared/navigation/role_navigation.dart` | `adminNavItems` (L15, 15 items `0..14`), `adminMobileNavItems` (L124, max 4), `mechanicNavItems` (L152, 4 items `0..3`), `customerNavItems` (L180, 7 items `0..6`), `customerMobileNavItems` (L226, max 4), `navigate()` (L256) |
| **Currency & 11% PPN helper** | `lib/core/utils/currency_formatter.dart` | `formatIdr(cents)` (L11), `idrToCents()` (L29), `centsToIdr()` (L32), `calculatePpn()` (L35) |
| **Auth state & login/signup** | `lib/features/auth/presentation/providers/auth_notifier.dart` | `authRepositoryProvider` (L11), `authNotifierProvider` (L20), `AuthNotifier` (L25): `checkAuthStatus()`, `signIn()`, signOut |

---

## 2. Exact Sidebar `currentIndex` Map (CRITICAL when adding/moving nav items)

Every screen passes `currentIndex` to BOTH `ResponsiveRoleScaffold(...)` and `RoleNavigation.navigate(..., currentIndex: N)`.
If you insert/reorder an item in `RoleNavigation`, update every shifted screen's `currentIndex`. Appending a new item at the END avoids shifting indices.

### Admin (`RoleNavigation.adminNavItems`, 15 items: `0..14`)
- `0`: Workshop Overview -> `lib/features/admin/presentation/admin_overview_screen.dart`
- `1`: Customers & Fleet -> `lib/features/admin/presentation/admin_customers_screen.dart`
- `2`: Workshop Floor -> `lib/features/admin/presentation/admin_workshop_floor_screen.dart`
- `3`: Bay Schedule & Bookings -> `lib/features/admin/presentation/admin_bookings_screen.dart`
- `4`: Inspection Review -> `lib/features/admin/presentation/admin_inspection_review_screen.dart`
- `5`: Estimates & Approvals -> `lib/features/admin/presentation/admin_estimate_builder_screen.dart`
- `6`: Inventory & Stock -> `lib/features/admin/presentation/admin_inventory_screen.dart`
- `7`: Part Requests -> `lib/features/admin/presentation/admin_part_requests_screen.dart`
- `8`: Compensation -> `lib/features/admin/presentation/admin_mechanic_earnings_screen.dart`
- `9`: Quality Control -> `lib/features/quality_control/presentation/admin_qc_screen.dart`
- `10`: Invoices & Billing -> `lib/features/invoices/presentation/admin_invoices_screen.dart`
- `11`: Vehicle Handover -> `lib/features/handover/presentation/admin_handover_screen.dart`
- `12`: Reports & Analytics -> `lib/features/reports/presentation/admin_reports_screen.dart`
- `13`: Service Reminders -> `lib/features/reminders/presentation/admin_reminders_screen.dart`
- `14`: Service Catalog -> `lib/features/service_templates/presentation/admin_service_catalog_screen.dart`

### Mechanic (`RoleNavigation.mechanicNavItems`, 4 items: `0..3`)
- `0`: My Work -> `lib/features/mechanic/presentation/mechanic_home_screen.dart`
- `1`: Active Workspace -> `lib/features/mechanic/presentation/operation_workspace_screen.dart`
- `2`: Vehicle Inspection -> `lib/features/mechanic/presentation/inspection_workspace_screen.dart`
- `3`: My Earnings -> `lib/features/mechanic/presentation/mechanic_earnings_screen.dart`

### Customer (`RoleNavigation.customerNavItems`, 7 items: `0..6`)
- `0`: My Garage -> `lib/features/customers/presentation/customer_garage_screen.dart`
- `1`: Book Service -> `lib/features/bookings/presentation/screens/book_service_screen.dart`
- `2`: Appointments -> `lib/features/bookings/presentation/screens/customer_appointments_screen.dart`
- `3`: Estimates & Approval -> `lib/features/customers/presentation/customer_estimate_approval_screen.dart`
- `4`: Invoices & Payments -> `lib/features/invoices/presentation/customer_invoices_screen.dart`
- `5`: Live Tracking -> `lib/features/customer_tracking/presentation/customer_tracking_screen.dart`
- `6`: Maintenance Reminders -> `lib/features/reminders/presentation/customer_reminders_screen.dart`

### Shared Profile
- `-1`: Profile Screen -> `lib/features/profile/presentation/profile_screen.dart` (`RoutePaths.profile`)

---

## 3. Feature Architecture Directory (Controller -> Cards/Modals -> Repository)

Pattern inside `lib/features/<feature>/`:
- `*_screen.dart` = Stateful Riverpod screen holding state + async Supabase/repository calls.
- `presentation/widgets/*_cards.dart` = Stateless/pure UI cards (edit here to add/change cards).
- `presentation/widgets/*_dialogs.dart` or `*_sheet.dart` = Modals and bottom sheets.
- `data/repositories/*_repository.dart` = Supabase queries and RPC wrappers.

### A. Admin Screens & Widgets
| Screen | Controller (`*_screen.dart`) | UI Cards / Modals (`widgets/`) | Primary Data / Repo |
|---|---|---|---|
| **Overview** | `admin_overview_screen.dart` (`AdminOverviewScreen`) | `admin_overview_cards.dart`: `AdminOverviewNavBanner`, `AdminOverviewSecondaryShortcuts`, `AdminOverviewKpiStrip`, `AdminOverviewTriageRow`, `AdminOverviewEmptyBaysCard`, `AdminOverviewOccupiedBayCard` | `WorkshopBayRepository` + direct queries |
| **Customers & Intake** | `admin_customers_screen.dart` (`AdminCustomersScreen`) | `admin_customer_cards.dart` (`AdminCustomerSummaryStrip`, `AdminCustomerRowCard`), `admin_new_customer_sheet.dart`, `admin_edit_customer_sheet.dart`, `customer_intake_modal.dart` (`CustomerIntakeModal`) | Direct Supabase `customers`, `vehicles`, `service_orders` |
| **Workshop Floor** | `admin_workshop_floor_screen.dart` (`AdminWorkshopFloorScreen`) | `admin_workshop_floor_cards.dart` (`AdminFloorHeaderCard`, `AdminWorkshopBaysGrid`, `AdminUnassignedQueueSection`, `AdminAssistanceRequestsSection`, `AdminAdditionalFindingsSection`), `dispatch_operations_modal.dart` (`DispatchOperationsModal`) | `WorkshopBayRepository`, `ServiceOrderRepository`, `ServiceOperationsRepository` |
| **Bookings** | `admin_bookings_screen.dart` (`AdminBookingsScreen`) | `admin_booking_cards.dart` (`AdminBookingSummaryStrip`, `AdminBookingRowCard`), `admin_new_booking_sheet.dart`, `customer_intake_modal.dart` | `BookingRepository` |
| **Inspection Review** | `admin_inspection_review_screen.dart` (`AdminInspectionReviewScreen`) | `admin_inspection_review_cards.dart` (`AdminInspectionSelectorCard`, `AdminInspectionHeaderCard`, `AdminInspectionSummaryCounters`, `AdminInspectionFindingsList`, `AdminAdditionalFindingsReviewSection`, `AdminInspectionActionBar`), `admin_inspection_review_dialogs.dart` (`AssignInspectionMechanicDialog`, `AssignAdditionalInspectionDialog`, `SupplementaryEstimateDialog`, `EditChecklistScopeDialog`) | `InspectionRepository`, `EstimateRepository` |
| **Estimates & Counter Approvals** | `admin_estimate_builder_screen.dart` (`AdminEstimateBuilderScreen`) | `admin_estimate_builder_cards.dart` (`EstimatePendingApprovalsCard`, `EstimateOrderSelectorCard`, `EstimateHeaderBanner`, `EstimateReadOnlyBanner`, `EstimateOrderTelemetryCard`, `EstimateFindingsImportCard`, `EstimateItemizedLinesCard`, `EstimateFinancialSummarySection`), `admin_estimate_builder_dialogs.dart` (`AdminCounterAuthorizationDialog`, `AdminCounterDeclineDialog`) | `EstimateRepository` (`authorize_estimate_items` RPC with `authorization_channel`) |
| **Inventory** | `admin_inventory_screen.dart` (`AdminInventoryScreen`) | `admin_inventory_cards.dart` (`AdminInventoryMetricsBar`, `AdminInventoryFilterBar`, `AdminInventoryDesktopTable`, `AdminInventoryMobileList`), `admin_inventory_dialogs.dart` | `InventoryRepository` |
| **Part Requests** | `admin_part_requests_screen.dart` (`AdminPartRequestsScreen`) | `admin_part_request_cards.dart` (`AdminPartRequestCard`, `AdminPartConsumptionsSection`, `CustomFulfillPartDialog`) | `PartOperationsRepository` |
| **Mechanic Compensation** | `admin_mechanic_earnings_screen.dart` (`AdminMechanicEarningsScreen`) | `admin_mechanic_earnings_cards.dart` (`AdminCompensationMetricsRow`, `AdminMechanicProfileCard`, `AdminEarningAllocationCard`, `AdminPayrollAdjustmentCard`) | `MechanicCompensationRepository` |
| **Quality Control** | `admin_qc_screen.dart` (`AdminQcScreen`) | `admin_qc_cards.dart` (`QcPendingOrdersSidebar`, `QcPendingOrdersDropdown`, `QcFinalizedBanner`, `QcNoActiveInspectionCard`, `QcOrderHeaderCard`, `QcChecklistCategoriesView`, `QcActionButtonsBar`), `admin_qc_dialogs.dart` (`QcCorrectionDialog`, `AddCustomQcCheckDialog`) | `QcRepository` |
| **Invoices & Settlement** | `admin_invoices_screen.dart` (`AdminInvoicesScreen`) | `admin_invoice_cards.dart` (`AdminInvoicesHeaderCard`, `AdminInvoicesMetricsOverview`, `AdminInvoicesFilterCard`, `AdminInvoiceCard`), `admin_invoice_dialogs.dart` (`TaxAndWorkshopSettingsDialog`, `PaymentSettlementDialog`, `GenerateInvoiceDialog`), `printable_invoice_sheet.dart`, `invoice_export_preview_dialog.dart` | `InvoiceRepository` |
| **Vehicle Handover** | `admin_handover_screen.dart` (`AdminHandoverScreen`) | `admin_handover_cards.dart` (`AdminHandoverHeader`, `AdminHandoverErrorBanner`, `AdminHandoverQueueView`, `AdminHandoverFormView`) | `HandoverRepository` |
| **Reports & Analytics** | `admin_reports_screen.dart` (`AdminReportsScreen`) | `admin_reports_cards.dart` (`AdminReportsPeriodSwitcher`, `AdminReportsDailyTab`, `AdminReportsMonthlyTab`, `AdminCompletedOrdersSection`), `admin_channel_analytics_cards.dart` (`AdminChannelMixCard`, `AdminPaymentChannelCard`) | `ReportsRepository` (`get_workshop_daily_metrics`, `get_workshop_monthly_metrics`) |
| **Service Reminders** | `admin_reminders_screen.dart` (`AdminRemindersScreen`) | `admin_reminder_cards.dart` (`AdminRemindersFilterBar`, `AdminReminderCard`), `admin_reminder_dialogs.dart` (`NewReminderDialog`, `GenerateRemindersFromOrderDialog`) | `ReminderRepository` |
| **Service Catalog** | `admin_service_catalog_screen.dart` (`AdminServiceCatalogScreen`) | `service_catalog_cards.dart` (`ServiceCatalogHeaderBanner`, `ServiceCatalogKpiStrip`, `ServiceCatalogItemCard`), `service_template_editor_sheet.dart` (`ServiceTemplateEditorSheet`) | `ServiceTemplateRepository` |

### B. Mechanic Screens & Widgets
| Screen | Controller (`lib/features/mechanic/presentation/`) | UI Cards / Modals (`widgets/`) | Primary Data / Repo |
|---|---|---|---|
| **My Work Queue** | `mechanic_home_screen.dart` (`MechanicHomeScreen`) | `mechanic_home_cards.dart` (`MechanicKpiRow`, `PendingInspectionBanner`, `MechanicInspectionCard`, `MechanicTaskCard`), `mechanic_template_pill.dart` (`MechanicTemplatePill`) | `ServiceOperationsRepository` |
| **Inspection Workspace** | `inspection_workspace_screen.dart` (`InspectionWorkspaceScreen`) | `inspection_workspace_cards.dart` (`InspectionSelectorCard`, `InspectionVehicleHeaderCard`, `InspectionScopeHeaderBar`, `InspectionClaimBanner`, `InspectionCategoryTabs`, `InspectionChecklistItemCard`, `InspectionSummaryCard`, `InspectionSubmitBar`), `customize_checklist_sheet.dart` (`CustomizeChecklistSheet`) | `InspectionRepository` |
| **Operation Workspace** | `operation_workspace_screen.dart` (`OperationWorkspaceScreen`) | `operation_workspace_cards.dart` (`OperationTaskSwitcherCard`, `OperationTaskHeaderCard`, `OperationCompletionBanner`, `OperationChecklistSection`, `OperationPartsSection`, `OperationAssistanceCard`, `OperationFindingsCard`, `OperationExecutionControls`), `operation_workspace_dialogs.dart` (`AdditionalFindingInput`, `PartRequestInput`, `PartConsumptionInput`) | `ServiceOperationsRepository`, `PartOperationsRepository` |
| **My Earnings** | `mechanic_earnings_screen.dart` (`MechanicEarningsScreen`) | `mechanic_earnings_cards.dart` (`MechanicEarningsHeroCard`, `MechanicEarningsMetricsRow`, `MechanicAllocationCard`, `MechanicAdjustmentCard`) | `MechanicCompensationRepository` |

### C. Customer Screens & Widgets
| Screen | Controller | UI Cards / Modals | Primary Data / Repo |
|---|---|---|---|
| **My Garage** | `lib/features/customers/presentation/customer_garage_screen.dart` | `customer_garage_cards.dart` (`CustomerGarageStatsRow`, `CustomerVehicleCard`), `add_vehicle_sheet.dart` (`AddVehicleSheet`) | `CustomerPortalRepository` |
| **Book Service** | `lib/features/bookings/presentation/screens/book_service_screen.dart` | `booking_service_cards.dart` (`ActiveOrderBlockBanner`, `ServiceTypeSelectionCard`) | `CustomerPortalRepository`, `BookingRepository` |
| **Appointments** | `lib/features/bookings/presentation/screens/customer_appointments_screen.dart` | `customer_booking_card.dart` (`CustomerBookingCard`) | `BookingRepository` |
| **Estimate Approval** | `lib/features/customers/presentation/customer_estimate_approval_screen.dart` | `estimate_approval_cards.dart` (`EstimateHeaderCard`, `EstimateStatusBanners`, `EstimateCostBreakdownRow`, `EstimateItemizedTableCard`, `EstimateGrandTotalCard`, `EstimateDecisionBar`), `reject_estimate_dialog.dart` | `EstimateRepository` |
| **Invoices & Pay** | `lib/features/invoices/presentation/customer_invoices_screen.dart` | `customer_invoice_cards.dart` (`CustomerInvoicesHeader`, `CustomerOutstandingDueBanner`, `CustomerInvoiceCard`), `customer_payment_sheet.dart` (`CustomerPaymentSheet`) | `InvoiceRepository`, `CustomerPortalRepository` |
| **Live Tracking** | `lib/features/customer_tracking/presentation/customer_tracking_screen.dart` | `tracking_cards.dart` (`TrackingVehicleHeaderCard`, `TrackingStageGuidanceBanner`, `TrackingLifecycleStepperCard`, `TrackingEstimateActionCard`, `TrackingInvoiceActionCard`, `TrackingTasksCard`, `TrackingFindingsCard`, `TrackingCompletedHistoryCard`) | `CustomerTrackingRepository` |
| **Reminders** | `lib/features/reminders/presentation/customer_reminders_screen.dart` | `customer_reminder_card.dart` (`CustomerReminderCard`) | `ReminderRepository` |

---

## 4. Workshop Lifecycle & Transaction Channels

1. **Full Order Lifecycle:**
   Booking / Walk-in Intake -> Service Order created (`service_orders`) -> Mechanic Inspection -> Estimate Built (`draft` -> `sent`) -> Authorization (`approved` / `partially_approved` / `rejected`) -> Dispatch Operations (`service_order_tasks`) -> Mechanic Repair + Parts Issuance/Consumption -> Quality Control (`qc_pass`) -> Invoice Generation (`invoices`) -> Payment Settlement (`payments`) -> Vehicle Handover (`closed`).
2. **3 Transaction Channels (Differentiated in Invoices, Receipts & Reports):**
   - `walkin_counter`: Walk-in guest (`customers.is_guest = true`), checked in and approved + settled at Admin Counter.
   - `registered_counter`: Registered account (`customers.is_guest = false`), approved and/or settled at Admin Counter.
   - `registered_app`: Registered account, approved and settled via Customer App.
3. **Key Business Guards:**
   - One active service order per vehicle (`idx_service_orders_single_active_vehicle` partial unique index).
   - Stock cannot go negative; all stock changes must log `inventory_transactions`.
   - All financial amounts stored in integer cents (`int` / `BIGINT`).

---

## 5. Fast Exam Recipes (Jump Straight Here When Editing)

| Task Requested by Examiner | Exact Steps / Files to Edit | Reload |
|---|---|---|
| **Change app title / logo text** | Edit `AppConfig.appName` in `lib/config/app_config.dart:10` and `'PITMATE'` / `'WORKSHOP OS'` / icon in `lib/shared/widgets/pitmate_logo.dart:40-74`. | `r` / `R` |
| **Change global colors (Light/Dark)** | Edit hex tokens in `lib/app/theme/app_colors.dart` (accent L11-13, surfaces L20-29, status L46-53). `AppTheme` (`app_theme.dart`) consumes them automatically. | `r` |
| **Add manual Light / Dark mode toggle** | Right now `lib/main.dart:48` uses `ThemeMode.system`. 1) Add `final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.system);` in `lib/main.dart`, make `PitMateApp` a `ConsumerWidget`, pass `themeMode: ref.watch(themeModeProvider)`. 2) Add an `IconButton` or `SwitchListTile` toggling `ref.read(themeModeProvider.notifier).state` in `ResponsiveRoleScaffold` (`responsive_role_scaffold.dart`) or `ProfileScreen` (`profile_screen.dart`). | `R` |
| **Change card radius, padding, breakpoint** | Edit `radiusCard` (L38), `space*` (L11-17), or `mobileBreakpoint` (L50) in `lib/app/theme/app_spacing.dart`. | `r` |
| **Change global font family or sizes** | Edit `AppTypography` methods in `lib/app/theme/app_typography.dart`. | `r` |
| **Style one specific card differently** | Pass `accentBorderTop:`, `accentBorderLeft:`, `color:`, `borderColor:`, `borderRadius:`, `padding:`, `onTap:` directly to `PitCard(...)` (`lib/shared/widgets/pit_card.dart`). | `r` |
| **Add a new StatusBadge color/preset** | Add enum value to `StatusBadgeType`, factory constructor, and `switch` branch in `_resolveColor()` inside `lib/shared/widgets/status_badge.dart:8-80`. | `r` |
| **Add a KPI / summary card** | - Admin Overview: pass state count in `admin_overview_screen.dart` -> add `buildKpi(...)` inside `AdminOverviewKpiStrip` (`admin_overview_cards.dart:170-281`).<br>- Customer Garage: add `_GarageStatCard` in `CustomerGarageStatsRow` (`customer_garage_cards.dart:39-72`).<br>- Mechanic Home: add tuple `('LABEL', '$val', AppColors.info)` in `MechanicKpiRow` (`mechanic_home_cards.dart:33-38`). | `r` |
| **Add a banner or action card on any screen** | Add a `PitCard(...)` inside the target screen's `Column` (in `*_screen.dart` or its companion `*_cards.dart`). | `r` |
| **Rename or reorder sidebar items** | Edit `adminNavItems` / `mechanicNavItems` / `customerNavItems` in `lib/shared/navigation/role_navigation.dart`. If order changes, update `currentIndex` on every shifted `*_screen.dart`. | `R` |
| **Add a brand-new screen & route** | 1) Create `*_screen.dart` + `widgets/*_cards.dart`. 2) Add path constant in `lib/app/router/route_paths.dart`. 3) Add `GoRoute(...)` in `lib/app/router/app_router.dart` (`/admin/*`, `/mechanic/*`, `/customer/*` automatically get role protection). 4) Append `RoleNavItem` at the end of `RoleNavigation.*NavItems` (avoids renumbering existing `currentIndex`). | `R` |
| **Change default post-login home route** | Edit `homeRoute = switch (role)` in `lib/app/router/app_router.dart:69-73`. | `R` |
| **Change tax rate (`tax_percent`) or currency formatting** | Tax rate lives in DB table `workshop_settings` (editable live in Admin Invoices settings dialog `admin_invoice_dialogs.dart:12`). Display formatting and 11% fallback helper are in `lib/core/utils/currency_formatter.dart`. | `r` |
| **Add a filter chip / list tab to a screen** | Add filter string/enum state in `*_screen.dart`, compute filtered getter, and render `FilterChip` / `ChoiceChip` row in `*_cards.dart`. | `r` |


ALTER TABLE public.workshop_bays
  DROP CONSTRAINT IF EXISTS workshop_bays_bay_number_check;

ALTER TABLE public.workshop_bays
  ADD CONSTRAINT workshop_bays_bay_number_check CHECK (bay_number >= 1);

INSERT INTO public.workshop_bays (bay_number, name, status)
VALUES (6, 'Bay 06 - Express & Tire', 'available')
ON CONFLICT (bay_number) DO NOTHING;