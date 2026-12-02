import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pitmate/features/admin/presentation/admin_inventory_screen.dart';
import 'package:pitmate/features/inventory/data/models/inventory_transaction_model.dart';
import 'package:pitmate/features/inventory/data/models/part_model.dart';
import 'package:pitmate/features/inventory/data/repositories/inventory_repository.dart';

class _FakeInventoryRepository implements InventoryRepository {
  _FakeInventoryRepository(this.parts);

  final List<PartModel> parts;
  String? updatedId;
  int? updatedPurchaseCostCents;
  int? updatedSellingPriceCents;
  int? updatedMinimumStock;

  @override
  Future<List<PartModel>> fetchParts({String? categorySearch, String? query}) async {
    return List<PartModel>.from(parts);
  }

  @override
  Future<PartModel> createPart({
    required String sku,
    required String name,
    required String category,
    required String unitOfMeasurement,
    required int purchaseCostCents,
    required int sellingPriceCents,
    required int minimumStock,
    int initialQuantity = 0,
  }) async {
    final created = PartModel(
      id: 'part-new',
      sku: sku,
      name: name,
      category: category,
      unitOfMeasurement: unitOfMeasurement,
      purchaseCostCents: purchaseCostCents,
      sellingPriceCents: sellingPriceCents,
      minimumStock: minimumStock,
      quantityOnHand: initialQuantity,
      quantityAvailable: initialQuantity,
    );
    parts.add(created);
    return created;
  }

  @override
  Future<void> updatePart({
    required String id,
    required String sku,
    required String name,
    required String category,
    required String unitOfMeasurement,
    required int purchaseCostCents,
    required int sellingPriceCents,
    required int minimumStock,
  }) async {
    updatedId = id;
    updatedPurchaseCostCents = purchaseCostCents;
    updatedSellingPriceCents = sellingPriceCents;
    updatedMinimumStock = minimumStock;
    final idx = parts.indexWhere((p) => p.id == id);
    if (idx != -1) {
      final old = parts[idx];
      parts[idx] = PartModel(
        id: old.id,
        sku: sku,
        name: name,
        category: category,
        unitOfMeasurement: unitOfMeasurement,
        purchaseCostCents: purchaseCostCents,
        sellingPriceCents: sellingPriceCents,
        minimumStock: minimumStock,
        quantityOnHand: old.quantityOnHand,
        quantityReserved: old.quantityReserved,
        quantityAvailable: old.quantityAvailable,
      );
    }
  }

  @override
  Future<Map<String, dynamic>> receiveStock({
    required String partId,
    required int quantity,
    required int unitCostCents,
    String? supplierRef,
    String? notes,
  }) async =>
      const {};

  @override
  Future<Map<String, dynamic>> adjustStock({
    required String partId,
    required int quantityChange,
    required String reason,
  }) async =>
      const {};

  @override
  Future<List<InventoryTransactionModel>> fetchTransactionHistory(String partId) async =>
      const [];
}

void main() {
  testWidgets('AdminInventoryScreen renders catalog telemetry, filter bar and action controls', (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AdminInventoryScreen(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(AdminInventoryScreen), findsOneWidget);
    expect(find.text('TOTAL PARTS'), findsOneWidget);
    expect(find.text('LOW STOCK'), findsOneWidget);
    expect(find.text('OUT OF STOCK'), findsOneWidget);
  });

  testWidgets('Edit part updates purchaseCostCents alongside sellingPriceCents and minimumStock', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(1280, 1024);
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeInventoryRepository([
      const PartModel(
        id: 'part-1',
        sku: 'OIL-01',
        name: 'Synthetic Engine Oil 5W-30',
        category: 'fluids',
        unitOfMeasurement: 'liter',
        purchaseCostCents: 9000000,
        sellingPriceCents: 13500000,
        minimumStock: 4,
        quantityOnHand: 12,
        quantityAvailable: 12,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminInventoryScreen(repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final editBtn = find.byKey(const Key('btn_edit_part_part-1'));
    await tester.ensureVisible(editBtn);
    await tester.pumpAndSettle();
    await tester.tap(editBtn);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('part_cost_field')), '105000');
    await tester.enterText(find.byKey(const Key('part_price_field')), '150000');
    await tester.enterText(find.byKey(const Key('part_min_stock_field')), '6');
    await tester.tap(find.byKey(const Key('btn_save_part')));
    await tester.pumpAndSettle();

    expect(repo.updatedId, 'part-1');
    expect(repo.updatedPurchaseCostCents, 10500000);
    expect(repo.updatedSellingPriceCents, 15000000);
    expect(repo.updatedMinimumStock, 6);
  });

  testWidgets('AdminInventoryScreen renders part cards without overflow on 375px mobile', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(375, 812);
    addTearDown(tester.view.resetPhysicalSize);

    final repo = _FakeInventoryRepository([
      const PartModel(
        id: 'part-mob-1',
        sku: 'BRK-BREMBO-01',
        name: 'Front Ceramic Brake Pad Set',
        category: 'brakes',
        unitOfMeasurement: 'set',
        purchaseCostCents: 45000000,
        sellingPriceCents: 65000000,
        minimumStock: 2,
        quantityOnHand: 5,
        quantityAvailable: 5,
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: AdminInventoryScreen(repository: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('btn_edit_part_part-mob-1')), findsOneWidget);
  });
}
