import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/features/service_templates/models/service_template_model.dart';

void main() {
  group('TemplateKind', () {
    test('fromString parses template and package cleanly', () {
      expect(TemplateKind.fromString('template'), TemplateKind.template);
      expect(TemplateKind.fromString('PACKAGE'), TemplateKind.package);
      expect(TemplateKind.fromString(' package '), TemplateKind.package);
      expect(TemplateKind.fromString('unknown'), TemplateKind.template);
      expect(TemplateKind.fromString(null), TemplateKind.template);

      expect(TemplateKind.template.toDbString(), 'template');
      expect(TemplateKind.package.toDbString(), 'package');
      expect(TemplateKind.template.label, 'Template');
      expect(TemplateKind.package.label, 'Package');
    });
  });

  group('InspectionCheckItem', () {
    test('supports snake_case/camelCase JSON and case-insensitive equality', () {
      final a = InspectionCheckItem.fromJson({
        'category': ' Brakes ',
        'item_name': ' Front Brake Pads ',
        'required': true,
      });
      final b = InspectionCheckItem.fromJson({
        'category': 'brakes',
        'itemName': 'front brake pads',
      });

      expect(a.category, 'Brakes');
      expect(a.itemName, 'Front Brake Pads');
      expect(a.required, isTrue);
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a.toJson(), {
        'category': 'Brakes',
        'item_name': 'Front Brake Pads',
        'required': true,
      });

      final optional = a.copyWith(required: false);
      expect(optional.required, isFalse);
      expect(optional == a, isFalse);
    });
  });

  group('TemplateEstimateLine, OperationBlueprint & QcItem', () {
    test('calculates integer cent subtotals and filters blank checklists', () {
      final line = TemplateEstimateLine.fromJson({
        'item_type': 'part',
        'description': 'Synthetic Oil 5W-30 (4L)',
        'quantity': 2,
        'unit_price_cents': 42000000,
      });
      expect(line.subtotalCents, 84000000);
      expect(line.toJson()['unit_price_cents'], 42000000);
      expect(line.copyWith(quantity: 3).subtotalCents, 126000000);

      final op = TemplateOperationBlueprint.fromJson({
        'title': 'Oil & Filter Service',
        'description': 'Drain and refill engine oil',
        'estimatedDurationMinutes': 30,
        'checklists': ['Drain oil', ' ', 'Torque drain plug'],
      });
      expect(op.estimatedDurationMinutes, 30);
      expect(op.checklists, ['Drain oil', 'Torque drain plug']);
      expect(op.toJson()['estimated_duration_minutes'], 30);

      final qc = TemplateQcItem.fromJson({
        'category': 'Fluids',
        'itemName': 'Dipstick level checked',
      });
      expect(qc.toJson(), {
        'category': 'Fluids',
        'item_name': 'Dipstick level checked',
      });
    });
  });

  group('ServiceTemplateModel', () {
    test('formatIdrCents formats integer cents without drift', () {
      expect(ServiceTemplateModel.formatIdrCents(0), 'Rp 0');
      expect(ServiceTemplateModel.formatIdrCents(-500), 'Rp 0');
      expect(ServiceTemplateModel.formatIdrCents(15000000), 'Rp 150.000');
      expect(ServiceTemplateModel.formatIdrCents(349650000), 'Rp 3.496.500');
    });

    test('fromJson/toJson roundtrip and computed package/check properties', () {
      final json = {
        'id': 'tpl-pkg-1',
        'code': 'PKG-TUNEUP',
        'name': 'Full Tune-Up Package',
        'template_kind': 'package',
        'category': 'tune_up',
        'description': 'Complete engine tune-up',
        'estimated_duration_minutes': 90,
        'base_labor_price_cents': 45000000,
        'inspection_items': [
          {'category': 'Ignition', 'item_name': 'Spark Plugs', 'required': true},
          {'category': 'Ignition', 'item_name': '', 'required': true},
          {'category': 'Fluids', 'item_name': 'Engine Oil', 'required': true},
        ],
        'default_estimate_items': [
          {
            'item_type': 'package',
            'description': 'Tune-Up Labor',
            'quantity': 1,
            'unit_price_cents': 45000000,
          },
          {
            'item_type': 'part',
            'description': 'Iridium Spark Plugs',
            'quantity': 4,
            'unit_price_cents': 9500000,
          },
        ],
        'default_operations': [
          {
            'title': 'Ignition & Intake Tune-Up',
            'description': 'Replace plugs and clean throttle body',
            'estimated_duration_minutes': 60,
            'checklists': ['Replace spark plugs'],
          },
        ],
        'default_qc_items': [
          {'category': 'Mechanical', 'item_name': 'Smooth idle verified'},
        ],
        'is_active': true,
        'is_system': true,
        'sort_order': 70,
        'created_at': '2026-12-01T08:00:00.000Z',
        'updated_at': '2026-12-01T08:00:00.000Z',
      };

      final model = ServiceTemplateModel.fromJson(json);

      expect(model.isPackage, isTrue);
      expect(model.isFullInspection, isFalse);
      expect(model.checkCount, 2);
      expect(model.qcCount, 1);
      expect(model.estimatedPackageTotalCents, 83000000);
      expect(model.formattedBasePrice, 'Rp 450.000');
      expect(model.formattedBundleEstimate, 'Rp 830.000');
      expect(model.toJson()['code'], 'PKG-TUNEUP');

      final emptyEst = model.copyWith(defaultEstimateItems: const []);
      expect(emptyEst.estimatedPackageTotalCents, 45000000);

      final fullInspect = model.copyWith(code: 'TPL-FULL-INSPECT');
      expect(fullInspect.isFullInspection, isTrue);
    });

    test('mergeChecklistItems deduplicates across templates case-insensitively', () {
      final now = DateTime(2026, 12, 1);
      final oil = ServiceTemplateModel(
        id: 't1',
        code: 'TPL-OIL',
        name: 'Oil',
        inspectionItems: const [
          InspectionCheckItem(category: 'Oil & Engine', itemName: 'Engine Oil'),
          InspectionCheckItem(category: 'Oil & Engine', itemName: 'Oil Filter'),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final maint = ServiceTemplateModel(
        id: 't2',
        code: 'TPL-MAINT',
        name: 'Maint',
        inspectionItems: const [
          InspectionCheckItem(category: 'oil & engine', itemName: 'engine oil'),
          InspectionCheckItem(category: 'Fluids', itemName: 'Coolant'),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final merged = ServiceTemplateModel.mergeChecklistItems([oil, maint]);
      expect(merged.length, 3);
      expect(merged.map((e) => e.itemName).toList(), [
        'Engine Oil',
        'Oil Filter',
        'Coolant',
      ]);
    });

    test('groupedInspectionItems preserves order and defaults blank category', () {
      final now = DateTime(2026, 12, 1);
      final tpl = ServiceTemplateModel(
        id: 't3',
        code: 'TPL-TEST',
        name: 'Test',
        inspectionItems: const [
          InspectionCheckItem(category: 'Brakes', itemName: 'Front Pads'),
          InspectionCheckItem(category: '', itemName: 'Wipers'),
          InspectionCheckItem(category: 'Brakes', itemName: 'Brake Fluid'),
        ],
        createdAt: now,
        updatedAt: now,
      );

      final grouped = tpl.groupedInspectionItems;
      expect(grouped.keys.toList(), ['Brakes', 'General']);
      expect(grouped['Brakes']!.length, 2);
      expect(grouped['General']!.single.itemName, 'Wipers');
    });
  });
}
