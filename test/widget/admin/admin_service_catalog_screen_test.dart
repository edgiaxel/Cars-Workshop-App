import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/errors/app_exception.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/service_templates/data/service_template_repository.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';
import 'package:pitmate/features/service_templates/presentation/admin_service_catalog_screen.dart';

class _FakeServiceTemplateRepository implements IServiceTemplateRepository {
  _FakeServiceTemplateRepository({
    List<ServiceTemplateModel>? initial,
    this.shouldFailFetch = false,
  }) : store = List.from(initial ?? const []);

  final List<ServiceTemplateModel> store;
  bool shouldFailFetch;
  int fetchCalls = 0;
  String? lastToggledId;
  bool? lastToggledValue;
  Map<String, dynamic>? lastUpsertedPayload;

  @override
  Future<Result<List<ServiceTemplateModel>>> fetchTemplates({
    bool activeOnly = true,
  }) async {
    fetchCalls++;
    if (shouldFailFetch) {
      return const Result.failure(
        DatabaseException('Catalog connection error'),
      );
    }
    if (activeOnly) {
      return Result.success(store.where((t) => t.isActive).toList());
    }
    return Result.success(List.from(store));
  }

  @override
  Future<Result<ServiceTemplateModel?>> fetchTemplateById(String id) async {
    return Result.success(store.where((t) => t.id == id).firstOrNull);
  }

  @override
  Future<Result<ServiceTemplateModel>> toggleActive({
    required String templateId,
    required bool isActive,
  }) async {
    lastToggledId = templateId;
    lastToggledValue = isActive;
    final idx = store.indexWhere((t) => t.id == templateId);
    final updated = store[idx].copyWith(isActive: isActive);
    store[idx] = updated;
    return Result.success(updated);
  }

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
  }) async {
    lastUpsertedPayload = {
      'id': id,
      'code': code,
      'name': name,
      'templateKind': templateKind,
      'category': category,
      'duration': estimatedDurationMinutes,
      'baseLaborPriceCents': baseLaborPriceCents,
      'inspectionItems': inspectionItems,
      'defaultEstimateItems': defaultEstimateItems,
      'defaultOperations': defaultOperations,
      'defaultQcItems': defaultQcItems,
    };

    final now = DateTime(2026, 12, 9);
    if (id != null && id.isNotEmpty) {
      final idx = store.indexWhere((t) => t.id == id);
      final updated = store[idx].copyWith(
        code: code ?? store[idx].code,
        name: name,
        templateKind: templateKind,
        category: category,
        description: description,
        estimatedDurationMinutes: estimatedDurationMinutes,
        baseLaborPriceCents: baseLaborPriceCents,
        inspectionItems: inspectionItems,
        defaultEstimateItems: defaultEstimateItems,
        defaultOperations: defaultOperations,
        defaultQcItems: defaultQcItems,
        isActive: isActive,
        sortOrder: sortOrder,
        updatedAt: now,
      );
      store[idx] = updated;
      return Result.success(updated);
    }

    final created = ServiceTemplateModel(
      id: 'tpl-new-${store.length + 1}',
      code: (code != null && code.isNotEmpty) ? code : 'TPL-NEW-01',
      name: name,
      templateKind: templateKind,
      category: category,
      description: description,
      estimatedDurationMinutes: estimatedDurationMinutes,
      baseLaborPriceCents: baseLaborPriceCents,
      inspectionItems: inspectionItems,
      defaultEstimateItems: defaultEstimateItems,
      defaultOperations: defaultOperations,
      defaultQcItems: defaultQcItems,
      isActive: isActive,
      sortOrder: sortOrder,
      createdAt: now,
      updatedAt: now,
    );
    store.add(created);
    return Result.success(created);
  }
}

void main() {
  final now = DateTime(2026, 12, 5);
  List<ServiceTemplateModel> sampleCatalog() => [
        ServiceTemplateModel(
          id: 'tpl-oil',
          code: 'TPL-OIL',
          name: 'Oil Change Service',
          templateKind: TemplateKind.template,
          category: 'oil',
          description: 'Engine oil and filter replacement',
          estimatedDurationMinutes: 30,
          baseLaborPriceCents: 15000000,
          inspectionItems: const [
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Engine Oil'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Oil Filter'),
            InspectionCheckItem(category: 'Oil & Engine', itemName: 'Drain Plug'),
          ],
          defaultEstimateItems: const [
            TemplateEstimateLine(
              itemType: 'labor',
              description: 'Oil Replacement Labor',
              unitPriceCents: 15000000,
            ),
          ],
          defaultOperations: const [
            TemplateOperationBlueprint(
              title: 'Oil & Filter Replacement',
              estimatedDurationMinutes: 30,
              checklists: ['Drain old oil', 'Replace filter'],
            ),
          ],
          defaultQcItems: const [
            TemplateQcItem(category: 'Fluids', itemName: 'Oil level verified'),
            TemplateQcItem(category: 'Safety', itemName: 'Drain plug leak-free'),
          ],
          isActive: true,
          sortOrder: 10,
          createdAt: now,
          updatedAt: now,
        ),
        ServiceTemplateModel(
          id: 'pkg-tune',
          code: 'PKG-TUNEUP',
          name: 'Full Tune-Up Package',
          templateKind: TemplateKind.package,
          category: 'tune_up',
          description: 'Multi-step engine tune-up bundle',
          estimatedDurationMinutes: 90,
          baseLaborPriceCents: 45000000,
          inspectionItems: const [
            InspectionCheckItem(category: 'Powertrain', itemName: 'Spark Plugs'),
            InspectionCheckItem(category: 'Powertrain', itemName: 'Air Filter'),
          ],
          defaultEstimateItems: const [
            TemplateEstimateLine(
              itemType: 'package',
              description: 'Tune-Up Package Labor',
              unitPriceCents: 45000000,
            ),
          ],
          defaultQcItems: const [
            TemplateQcItem(category: 'Mechanical', itemName: 'Smooth idle check'),
          ],
          isActive: false,
          sortOrder: 70,
          createdAt: now,
          updatedAt: now,
        ),
      ];

  Widget buildScreen(_FakeServiceTemplateRepository repo) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminServiceCatalogScreen(repositoryOverride: repo),
      ),
    );
  }

  group('AdminServiceCatalogScreen', () {
    testWidgets('renders catalog KPIs, templates, packages, filters, and search',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1000);
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeServiceTemplateRepository(initial: sampleCatalog());
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      expect(find.text('Service Catalog'), findsWidgets);
      expect(find.text('Oil Change Service'), findsOneWidget);
      expect(find.text('Full Tune-Up Package'), findsOneWidget);
      expect(find.text('Base Rp 150.000'), findsOneWidget);
      expect(find.text('30 min'), findsOneWidget);
      expect(find.text('3 inspection checks'), findsOneWidget);
      expect(find.text('2 QC checks'), findsOneWidget);

      await tester.tap(find.byKey(const Key('catalog-filter-packages')));
      await tester.pumpAndSettle();
      expect(find.text('Full Tune-Up Package'), findsOneWidget);
      expect(find.text('Oil Change Service'), findsNothing);

      await tester.tap(find.byKey(const Key('catalog-filter-active')));
      await tester.pumpAndSettle();
      expect(find.text('Oil Change Service'), findsOneWidget);
      expect(find.text('Full Tune-Up Package'), findsNothing);

      await tester.tap(find.byKey(const Key('catalog-filter-all')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('catalog-search-input')),
        'TUNEUP',
      );
      await tester.pumpAndSettle();
      expect(find.text('Full Tune-Up Package'), findsOneWidget);
      expect(find.text('Oil Change Service'), findsNothing);
    });

    testWidgets('toggles active status via repository', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1000);
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeServiceTemplateRepository(initial: sampleCatalog());
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      final toggle = find.byKey(const Key('toggle-template-active-pkg-tune'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();

      expect(repo.lastToggledId, 'pkg-tune');
      expect(repo.lastToggledValue, isTrue);
    });

    testWidgets('creates and edits templates with dynamic rows and integer cents',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(1280, 1100);
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeServiceTemplateRepository(initial: sampleCatalog());
      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('create-template-btn')));
      await tester.pumpAndSettle();

      // Saving without check name shows validation message
      await tester.enterText(
        find.byKey(const Key('template-name-input')),
        'Suspension Check',
      );
      final saveBtn = find.byKey(const Key('btn-save-template'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('template-editor-error')), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('template-code-input')),
        'TPL-SUSP',
      );
      await tester.enterText(
        find.byKey(const Key('template-price-input')),
        '275000',
      );
      await tester.enterText(
        find.byKey(const Key('tpl-check-category-0')),
        'Suspension',
      );
      await tester.enterText(
        find.byKey(const Key('tpl-check-name-0')),
        'Shock Absorbers',
      );

      final addEstBtn = find.byKey(const Key('btn-add-estimate-line'));
      await tester.ensureVisible(addEstBtn);
      await tester.tap(addEstBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tpl-est-desc-0')),
        'Suspension Alignment Labor',
      );
      await tester.enterText(
        find.byKey(const Key('tpl-est-price-0')),
        '275000',
      );

      final addOpBtn = find.byKey(const Key('btn-add-default-operation'));
      await tester.ensureVisible(addOpBtn);
      await tester.tap(addOpBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tpl-op-title-0')),
        'Inspect & Torque Struts',
      );

      final addQcBtn = find.byKey(const Key('btn-add-default-qc'));
      await tester.ensureVisible(addQcBtn);
      await tester.tap(addQcBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('tpl-qc-name-0')),
        'Test drive rattle free',
      );

      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(repo.lastUpsertedPayload?['code'], 'TPL-SUSP');
      expect(repo.lastUpsertedPayload?['baseLaborPriceCents'], 27500000);
      expect(find.text('Suspension Check'), findsOneWidget);

      // Edit existing template
      final editBtn = find.byKey(const Key('edit-template-btn-tpl-oil'));
      await tester.ensureVisible(editBtn);
      await tester.tap(editBtn);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('template-name-input')),
        'Oil Change Express',
      );
      final saveEditBtn = find.byKey(const Key('btn-save-template'));
      await tester.ensureVisible(saveEditBtn);
      await tester.tap(saveEditBtn);
      await tester.pumpAndSettle();

      expect(repo.lastUpsertedPayload?['id'], 'tpl-oil');
      expect(find.text('Oil Change Express'), findsOneWidget);
    });

    testWidgets('shows error state with retry and zero overflow at 320px mobile',
        (tester) async {
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.physicalSize = const Size(320, 740);
      addTearDown(tester.view.resetPhysicalSize);

      final repo = _FakeServiceTemplateRepository(
        initial: sampleCatalog(),
        shouldFailFetch: true,
      );

      await tester.pumpWidget(buildScreen(repo));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('service_catalog_error_card')), findsOneWidget);

      repo.shouldFailFetch = false;
      final retryBtn = find.byKey(const Key('catalog-retry-btn'));
      await tester.ensureVisible(retryBtn);
      await tester.tap(retryBtn);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Oil Change Service'), findsOneWidget);
    });
  });
}
