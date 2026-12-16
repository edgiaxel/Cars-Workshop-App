import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/admin/presentation/admin_estimate_builder_screen.dart';
import 'package:pitmate/features/estimates/data/models/estimate_authorization_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_item_model.dart';
import 'package:pitmate/features/estimates/data/models/estimate_model.dart';
import 'package:pitmate/features/estimates/data/repositories/estimate_repository.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

class _FakeAdminEstimateRepository implements IEstimateRepository {
  int draftCalls = 0;
  int publishCalls = 0;
  int authorizeItemsCalls = 0;
  List<String> lastApprovedItemIds = [];
  List<String> lastRejectedItemIds = [];
  String? lastPreferredPaymentMethod;
  String? lastAuthNotes;

  @override
  Future<Result<EstimateModel>> authorizeEstimate(
    String estimateId,
    EstimateStatus decision, {
    String? notes,
    String? signatureToken,
  }) async {
    return Result.failure(UnimplementedError() as dynamic);
  }

  @override
  Future<Result<EstimateModel>> authorizeEstimateItems(
    String estimateId, {
    required List<String> approvedItemIds,
    required List<String> rejectedItemIds,
    String? notes,
    String? preferredPaymentMethod,
  }) async {
    authorizeItemsCalls++;
    lastApprovedItemIds = List<String>.from(approvedItemIds);
    lastRejectedItemIds = List<String>.from(rejectedItemIds);
    lastAuthNotes = notes;
    lastPreferredPaymentMethod = preferredPaymentMethod;

    final nextStatus = approvedItemIds.isEmpty
        ? EstimateStatus.rejected
        : (rejectedItemIds.isNotEmpty
            ? EstimateStatus.partiallyApproved
            : EstimateStatus.approved);

    return Result.success(
      EstimateModel(
        id: estimateId,
        serviceOrderId: 'so-test-1',
        revisionNumber: 1,
        status: nextStatus,
        subtotalCents: 315000000,
        taxCents: 34650000,
        discountCents: 0,
        totalCents: 349650000,
        notes: notes,
        createdAt: DateTime(2026, 11, 20),
        updatedAt: DateTime(2026, 11, 20),
      ),
    );
  }

  @override
  Future<Result<EstimateModel>> createEstimateDraft(
    EstimateModel estimate,
    List<EstimateItemModel> items,
  ) async {
    draftCalls++;
    return Result.success(
      estimate.copyWith(
        id: estimate.id.isEmpty ? 'est-saved-1' : estimate.id,
        status: EstimateStatus.draft,
      ),
    );
  }

  @override
  Future<Result<List<EstimateAuthorizationModel>>> fetchAuthorizations(
    String estimateId,
  ) async =>
      const Result.success([]);

  @override
  Future<Result<EstimateModel?>> fetchEstimateById(String estimateId) async =>
      const Result.success(null);

  @override
  Future<Result<EstimateModel?>> fetchEstimateByOrderId(String orderId) async =>
      const Result.success(null);

  @override
  Future<Result<List<EstimateItemModel>>> fetchEstimateItems(
    String estimateId,
  ) async =>
      const Result.success([]);

  @override
  Future<Result<Map<String, dynamic>?>> fetchServiceOrderSummary(
    String orderId,
  ) async =>
      const Result.success(null);

  @override
  Future<Result<EstimateModel>> publishEstimate(String estimateId) async {
    publishCalls++;
    return Result.success(
      EstimateModel(
        id: estimateId,
        serviceOrderId: 'so-1',
        revisionNumber: 1,
        status: EstimateStatus.sent,
        subtotalCents: 315000000,
        taxCents: 34650000,
        discountCents: 0,
        totalCents: 349650000,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ),
    );
  }
}

class _FakeEstimateTemplateRepository implements IServiceTemplateRepository {
  _FakeEstimateTemplateRepository(this.templates);

  final List<ServiceTemplateModel> templates;

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async =>
      Result.success(templates);

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async =>
      Result.success(templates.where((t) => t.id == id).firstOrNull);

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) async =>
      Result.success(templates.first);

  @override
  Future<Result<ServiceTemplateModel>> upsertTemplate({
    String? id,
    String? code,
    required String name,
    TemplateKind templateKind = TemplateKind.template,
    String category = 'general',
    String? description,
    int estimatedDurationMinutes = 60,
    int baseLaborPriceCents = 0,
    required List<InspectionCheckItem> inspectionItems,
    List<TemplateEstimateLine> defaultEstimateItems = const [],
    List<TemplateOperationBlueprint> defaultOperations = const [],
    List<TemplateQcItem> defaultQcItems = const [],
    bool isActive = true,
    int sortOrder = 100,
  }) async =>
      Result.success(templates.first);
}

void main() {
  final sampleEstimate = EstimateModel(
    id: 'est-1',
    serviceOrderId: 'so-test-1',
    revisionNumber: 1,
    status: EstimateStatus.draft,
    subtotalCents: 315000000,
    taxCents: 34650000,
    discountCents: 0,
    totalCents: 349650000,
    notes: 'OEM brake overhaul estimate.',
    createdAt: DateTime(2026, 11, 20),
    updatedAt: DateTime(2026, 11, 20),
  );

  final sampleItems = [
    EstimateItemModel.create(
      id: 'item-1',
      estimateId: 'est-1',
      itemType: EstimateItemType.part,
      description: 'Front Brake Pad Set',
      quantity: 1,
      unitPriceCents: 220000000,
    ),
    EstimateItemModel.create(
      id: 'item-2',
      estimateId: 'est-1',
      itemType: EstimateItemType.part,
      description: 'High-Temp Racing Brake Fluid (500ml)',
      quantity: 2,
      unitPriceCents: 22500000,
    ),
    EstimateItemModel.create(
      id: 'item-3',
      estimateId: 'est-1',
      itemType: EstimateItemType.labor,
      description: 'Front Brake Overhaul & Bleeding Service',
      quantity: 1,
      unitPriceCents: 50000000,
    ),
  ];

  final sampleFindings = [
    {
      'item_name': 'Front Brake Pads',
      'condition': 'critical',
      'severity': 'urgent',
      'notes': 'Pad material worn to 1.8mm.',
      'recommended_action': 'Replace front brake pad set.',
      'suggested_type': EstimateItemType.part,
      'suggested_price_cents': 220000000,
    },
    {
      'item_name': 'Brake Fluid Flush & Bleed',
      'condition': 'fair',
      'severity': 'medium',
      'notes': 'Moisture level 2.8%.',
      'recommended_action': 'Flush synthetic brake fluid.',
      'suggested_type': EstimateItemType.part,
      'suggested_price_cents': 45000000,
    },
  ];

  const sampleOrderInfo = {
    'order_number': 'SO-202611-0001',
    'customer_name': 'Axel Zeed',
    'customer_phone': '+62 812-3456-7890',
    'vehicle_display': 'Honda Civic Type R',
    'license_plate': 'B 5678 CIV',
    'assigned_bay': 'Bay 02',
    'odometer': 8200,
    'complaint': 'Grinding noise from front axle',
  };

  Widget buildAdminEstimateBuilderScreen() {
    return ProviderScope(
      overrides: [
        estimateRepositoryProvider.overrideWithValue(
          _FakeAdminEstimateRepository(),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminEstimateBuilderScreen(
          serviceOrderId: 'so-test-1',
          initialEstimate: sampleEstimate,
          initialItems: sampleItems,
          initialFindings: sampleFindings,
          initialOrderInfo: sampleOrderInfo,
        ),
      ),
    );
  }

  group('AdminEstimateBuilderScreen Tests', () {
    testWidgets('renders service order and vehicle telemetry', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      expect(find.text('ESTIMATE BUILDER'), findsWidgets);
      expect(find.text('SERVICE ORDER TELEMETRY'), findsOneWidget);
      expect(find.text('SO-202611-0001'), findsOneWidget);
      expect(find.text('Axel Zeed'), findsOneWidget);
      expect(find.text('Honda Civic Type R'), findsOneWidget);
      expect(find.text('B 5678 CIV'), findsOneWidget);
      expect(find.text('Bay 02'), findsOneWidget);
      expect(find.text('8200 KM'), findsOneWidget);
    });

    testWidgets('displays diagnostic findings summary with Add Line action', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      expect(find.text('DIAGNOSTIC FINDINGS & INSPECTION SUMMARY'), findsOneWidget);
      expect(find.text('Front Brake Pads'), findsOneWidget);
      expect(find.text('URGENT'), findsOneWidget);
      expect(find.text('Brake Fluid Flush & Bleed'), findsOneWidget);
      expect(find.text('Add Line'), findsWidgets);
    });

    testWidgets('renders itemized lines editor with live line totals', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      expect(find.text('ITEMIZED LINES EDITOR'), findsOneWidget);
      expect(find.text('Front Brake Pad Set'), findsOneWidget);
      expect(find.text('High-Temp Racing Brake Fluid (500ml)'), findsOneWidget);
      expect(find.text('Front Brake Overhaul & Bleeding Service'), findsOneWidget);

      expect(find.text('Rp 2.200.000'), findsOneWidget);
      expect(find.text('Rp 450.000'), findsOneWidget);
      expect(find.text('Rp 500.000'), findsOneWidget);
    });

    testWidgets('increments line quantity and updates grand total live', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('text_grand_total')), findsOneWidget);
      expect(find.text('Rp 3.496.500'), findsOneWidget);

      final incBtn = find.byKey(const Key('btn_increment_qty_0'));
      await tester.tap(incBtn);
      await tester.pumpAndSettle();

      expect(find.text('Rp 4.400.000'), findsOneWidget);
      // Subtotal 5.350.000 + 11% tax 588.500 = 5.938.500
      expect(find.text('Rp 5.938.500'), findsOneWidget);
    });

    testWidgets('applies discount before tax and updates grand total', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      final discountField = find.byKey(const Key('field_discount_input'));
      expect(discountField, findsOneWidget);

      await tester.enterText(discountField, '100000');
      await tester.pumpAndSettle();

      // Taxable subtotal = 3.150.000 - 100.000 = 3.050.000; 11% PPN = 335.500 -> Total 3.385.500
      expect(find.text('Rp 3.385.500'), findsOneWidget);
    });

    testWidgets('adds new line item when clicking + Part button', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      final addPartBtn = find.byKey(const Key('btn_add_part'));
      await tester.tap(addPartBtn);
      await tester.pumpAndSettle();

      expect(find.text('New Part'), findsOneWidget);
    });

    testWidgets('triggers save draft and publish estimate actions', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminEstimateBuilderScreen());
      await tester.pumpAndSettle();

      final saveDraftBtn = find.byKey(const Key('btn_save_draft'));
      await tester.tap(saveDraftBtn);
      await tester.pumpAndSettle();
      expect(find.text('Estimate draft saved successfully.'), findsOneWidget);

      final publishBtn = find.byKey(const Key('btn_publish_estimate'));
      await tester.tap(publishBtn);
      await tester.pumpAndSettle();
      expect(find.text('Estimate published to customer.'), findsOneWidget);
      expect(find.byKey(const Key('banner_estimate_readonly')), findsOneWidget);
      expect(find.byKey(const Key('btn_save_draft')), findsNothing);
      expect(find.byKey(const Key('btn_publish_estimate')), findsNothing);
      expect(find.byKey(const Key('btn_bottom_save_draft')), findsNothing);
      expect(find.byKey(const Key('btn_bottom_publish')), findsNothing);
    });

    testWidgets(
        'filters ineligible order statuses and duplicate-primary-estimate orders from dropdown',
        (tester) async {
      final rawOrders = [
        {
          'id': 'so-insp-done',
          'order_number': 'SO-ELIG-1',
          'status': 'inspection_completed',
          'customers': {'full_name': 'Alice'},
          'vehicles': {'license_plate': 'B 1111 AA'},
        },
        {
          'id': 'so-est-pend-clean',
          'order_number': 'SO-ELIG-2',
          'status': 'estimate_pending',
          'customers': {'full_name': 'Bob'},
          'vehicles': {'license_plate': 'B 2222 BB'},
        },
        {
          'id': 'so-est-pend-sent',
          'order_number': 'SO-BLOCKED-SENT',
          'status': 'estimate_pending',
          'customers': {'full_name': 'Charlie'},
          'vehicles': {'license_plate': 'B 3333 CC'},
        },
        {
          'id': 'so-est-rej',
          'order_number': 'SO-ELIG-3',
          'status': 'estimate_rejected',
          'customers': {'full_name': 'Dana'},
          'vehicles': {'license_plate': 'B 4444 DD'},
        },
        {
          'id': 'so-approved',
          'order_number': 'SO-BLOCKED-APPR',
          'status': 'estimate_approved',
        },
        {
          'id': 'so-inprog',
          'order_number': 'SO-BLOCKED-INPROG',
          'status': 'in_progress',
        },
        {
          'id': 'so-qc',
          'order_number': 'SO-BLOCKED-QC',
          'status': 'qc_pending',
        },
        {
          'id': 'so-done',
          'order_number': 'SO-BLOCKED-DONE',
          'status': 'completed',
        },
        {
          'id': 'so-closed',
          'order_number': 'SO-BLOCKED-CLOSED',
          'status': 'closed',
        },
        {
          'id': 'so-cancel',
          'order_number': 'SO-BLOCKED-CANCEL',
          'status': 'cancelled',
        },
      ];

      final estimates = [
        {
          'service_order_id': 'so-est-pend-sent',
          'status': 'sent',
          'is_supplementary': false,
        },
        {
          'service_order_id': 'so-est-pend-clean',
          'status': 'draft',
          'is_supplementary': false,
        },
        {
          'service_order_id': 'so-est-pend-clean',
          'status': 'sent',
          'is_supplementary': true,
        },
        {
          'service_order_id': 'so-est-rej',
          'status': 'rejected',
          'is_supplementary': false,
        },
      ];

      final filtered = AdminEstimateBuilderScreen.filterEligibleOrders(
        rawOrders,
        estimates: estimates,
      );

      expect(
        filtered.map((o) => o['id']).toList(),
        ['so-insp-done', 'so-est-pend-clean', 'so-est-rej'],
      );

      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            estimateRepositoryProvider.overrideWithValue(
              _FakeAdminEstimateRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminEstimateBuilderScreen(
              initialEligibleOrders: [
                rawOrders[0],
                {...rawOrders[2], 'has_active_primary_estimate': true},
                rawOrders[3],
                rawOrders[4],
                rawOrders[5],
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('dropdown_estimate_order_selector')),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('SO-ELIG-1'), findsWidgets);
      expect(find.textContaining('SO-ELIG-3'), findsWidgets);
      expect(find.textContaining('SO-BLOCKED-SENT'), findsNothing);
      expect(find.textContaining('SO-BLOCKED-APPR'), findsNothing);
      expect(find.textContaining('SO-BLOCKED-INPROG'), findsNothing);
    });

    testWidgets(
        'renders read-only banner and disables all edit controls for sent, approved, and rejected estimates',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      Widget buildWithStatus(EstimateStatus status) {
        return ProviderScope(
          overrides: [
            estimateRepositoryProvider.overrideWithValue(
              _FakeAdminEstimateRepository(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: AdminEstimateBuilderScreen(
              key: ValueKey('est_status_$status'),
              serviceOrderId: 'so-test-1',
              initialEstimate: sampleEstimate.copyWith(status: status),
              initialItems: sampleItems,
              initialFindings: sampleFindings,
              initialOrderInfo: sampleOrderInfo,
            ),
          ),
        );
      }

      // 1. Sent estimate locks all edit controls
      await tester.pumpWidget(buildWithStatus(EstimateStatus.sent));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('banner_estimate_readonly')), findsOneWidget);
      expect(
        find.text('Sent to Customer - Awaiting Authorization'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('btn_readonly_next_step')), findsOneWidget);
      expect(find.byKey(const Key('btn_save_draft')), findsNothing);
      expect(find.byKey(const Key('btn_publish_estimate')), findsNothing);
      expect(find.byKey(const Key('btn_bottom_save_draft')), findsNothing);
      expect(find.byKey(const Key('btn_bottom_publish')), findsNothing);

      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('btn_add_part')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('btn_add_labor')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('btn_add_package')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('btn_add_finding_line_0')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('btn_delete_item_0')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('btn_increment_qty_0')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('btn_decrement_qty_0')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilterChip>(find.byKey(const Key('item_optional_chip_0')))
            .onSelected,
        isNull,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('item_desc_field_0')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const Key('item_unit_price_field_0')),
            )
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('field_discount_input')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('field_estimate_notes')))
            .enabled,
        isFalse,
      );

      // 2. Approved estimate shows OPEN WORKSHOP FLOOR CTA and renders cleanly at 375px
      tester.view.physicalSize = const Size(375, 812);
      await tester.pumpWidget(buildWithStatus(EstimateStatus.approved));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('banner_estimate_readonly')), findsOneWidget);
      expect(
        find.text('Approved by Customer - Ready for Workshop Dispatch'),
        findsOneWidget,
      );
      expect(find.text('OPEN WORKSHOP FLOOR'), findsOneWidget);

      // 3. Rejected estimate renders declined banner
      await tester.pumpWidget(buildWithStatus(EstimateStatus.rejected));
      await tester.pumpAndSettle();

      expect(
        find.text('Declined by Customer - Estimate Closed'),
        findsOneWidget,
      );
    });
  });

  group('AdminEstimateBuilderScreen (M10 Template Quick-Fill)', () {
    testWidgets(
      'displays linked template and appends template lines without overwriting manual lines',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final now = DateTime(2026, 12, 9);
        final templateRepo = _FakeEstimateTemplateRepository([
          ServiceTemplateModel(
            id: 'tpl-brake',
            code: 'TPL-BRAKE',
            name: 'Brake Service Inspection',
            templateKind: TemplateKind.template,
            category: 'brakes',
            description: 'Pads and hydraulic flush',
            estimatedDurationMinutes: 45,
            baseLaborPriceCents: 25000000,
            inspectionItems: const [
              InspectionCheckItem(
                category: 'Brakes & Suspension',
                itemName: 'Front Brake Pads',
              ),
            ],
            defaultEstimateItems: const [
              TemplateEstimateLine(
                itemType: 'part',
                description: 'Front Brake Pad Set',
                unitPriceCents: 220000000,
              ),
              TemplateEstimateLine(
                itemType: 'labor',
                description: 'Brake Fluid Flush Labor',
                unitPriceCents: 25000000,
              ),
              TemplateEstimateLine(
                itemType: 'part',
                description: 'Rear Caliper Pin Kit',
                unitPriceCents: 18000000,
              ),
            ],
            isActive: true,
            sortOrder: 20,
            createdAt: now,
            updatedAt: now,
          ),
        ]);

        final manualOnlyItem = EstimateItemModel.create(
          id: 'item-manual-1',
          estimateId: 'est-1',
          itemType: EstimateItemType.labor,
          description: 'Custom Alignment Diagnostic',
          quantity: 1,
          unitPriceCents: 30000000,
        );

        final existingPadItem = EstimateItemModel.create(
          id: 'item-existing-pad',
          estimateId: 'est-1',
          itemType: EstimateItemType.part,
          description: 'Front Brake Pad Set',
          quantity: 2,
          unitPriceCents: 210000000,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              estimateRepositoryProvider.overrideWithValue(
                _FakeAdminEstimateRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AdminEstimateBuilderScreen(
                serviceOrderId: 'so-test-1',
                initialEstimate: sampleEstimate,
                initialItems: [manualOnlyItem, existingPadItem],
                initialFindings: sampleFindings,
                initialOrderInfo: {
                  ...sampleOrderInfo,
                  'service_template_id': 'tpl-brake',
                },
                templateRepository: templateRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_estimate_linked_template')),
          findsOneWidget,
        );
        expect(find.textContaining('Brake Service Inspection'), findsWidgets);
        expect(
          find.byKey(const Key('banner_apply_template_lines')),
          findsOneWidget,
        );

        final applyBtn = find.byKey(const Key('btn_apply_template_lines'));
        await tester.ensureVisible(applyBtn);
        await tester.tap(applyBtn);
        await tester.pumpAndSettle();

        // Manual edit preserved and duplicate description skipped cleanly
        expect(find.text('Custom Alignment Diagnostic'), findsOneWidget);
        expect(find.text('Front Brake Pad Set'), findsOneWidget);
        expect(find.text('Brake Fluid Flush Labor'), findsOneWidget);
        expect(find.text('Rear Caliper Pin Kit'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('AdminEstimateBuilderScreen (M11 Counter Authorization)', () {
    testWidgets(
      'approves walk-in draft at Admin Counter via dialog and transitions to approved read-only state',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAdminEstimateRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              estimateRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AdminEstimateBuilderScreen(
                serviceOrderId: 'so-test-1',
                initialEstimate: sampleEstimate,
                initialItems: sampleItems,
                initialFindings: sampleFindings,
                initialCustomerIsGuest: true,
                initialOrderInfo: {
                  ...sampleOrderInfo,
                  'is_guest': true,
                  'has_app_account': false,
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('badge_estimate_customer_channel')),
          findsOneWidget,
        );
        expect(find.text('WALK-IN GUEST (NO APP)'), findsOneWidget);

        await tester.tap(find.byKey(const Key('btn_approve_at_counter')));
        await tester.pumpAndSettle();

        expect(find.text('APPROVE ESTIMATE AT COUNTER'), findsOneWidget);
        await tester.tap(find.byKey(const Key('chip_counter_payment_qris')));
        await tester.enterText(
          find.byKey(const Key('input_counter_auth_notes')),
          'Walk-in agreed at front desk',
        );
        await tester.tap(find.byKey(const Key('btn_confirm_counter_approval')));
        await tester.pumpAndSettle();

        expect(fakeRepo.draftCalls, 1);
        expect(fakeRepo.publishCalls, 1);
        expect(fakeRepo.authorizeItemsCalls, 1);
        expect(fakeRepo.lastApprovedItemIds, ['item-1', 'item-2', 'item-3']);
        expect(fakeRepo.lastRejectedItemIds, isEmpty);
        expect(fakeRepo.lastPreferredPaymentMethod, 'qris');
        expect(fakeRepo.lastAuthNotes, 'Walk-in agreed at front desk');

        expect(
          find.text('Approved by Customer - Ready for Workshop Dispatch'),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('badge_authorization_channel')),
          findsOneWidget,
        );
        expect(find.text('AUTHORIZED AT ADMIN COUNTER'), findsOneWidget);
      },
    );

    testWidgets(
      'sent estimate shows counter approve/decline controls and pending queue renders walk-in vs registered badges',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 1600);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final fakeRepo = _FakeAdminEstimateRepository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              estimateRepositoryProvider.overrideWithValue(fakeRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: AdminEstimateBuilderScreen(
                serviceOrderId: 'so-test-1',
                initialEstimate:
                    sampleEstimate.copyWith(status: EstimateStatus.sent),
                initialItems: sampleItems,
                initialFindings: sampleFindings,
                initialOrderInfo: sampleOrderInfo,
                initialPendingEstimates: [
                  {
                    'id': 'est-pending-walkin',
                    'service_order_id': 'so-walkin-99',
                    'revision_number': 1,
                    'total_cents': 25000000,
                    'is_supplementary': false,
                    'service_orders': {
                      'order_number': 'SO-WALKIN-99',
                      'customers': {
                        'full_name': 'Budi Santoso',
                        'is_guest': true,
                      },
                      'vehicles': {'license_plate': 'B 7777 WLK'},
                    },
                  },
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('card_pending_counter_approvals')),
          findsOneWidget,
        );
        expect(find.text('WALK-IN (NO APP)'), findsOneWidget);
        expect(
          find.byKey(const Key('btn_counter_approve_sent')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('btn_counter_decline_sent')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const Key('btn_counter_approve_sent')));
        await tester.pumpAndSettle();

        // Toggle off optional/second item for partial approval
        await tester.tap(find.byKey(const Key('chk_counter_item_1')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('btn_confirm_counter_approval')));
        await tester.pumpAndSettle();

        expect(fakeRepo.authorizeItemsCalls, 1);
        expect(fakeRepo.lastApprovedItemIds, ['item-1', 'item-3']);
        expect(fakeRepo.lastRejectedItemIds, ['item-2']);
        expect(
          find.text(
            'Partially Approved by Customer - Ready for Workshop Dispatch',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
