import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';
import 'package:pitmate/features/invoices/data/repositories/invoice_repository.dart';
import 'package:pitmate/features/invoices/presentation/admin_invoices_screen.dart';

class _FakeInvoiceRepository implements IInvoiceRepository {
  _FakeInvoiceRepository(
    this.invoices, {
    WorkshopSettingsModel? settings,
  }) : workshopSettings = settings ?? const WorkshopSettingsModel();

  List<InvoiceModel> invoices;
  WorkshopSettingsModel workshopSettings;
  double? lastGeneratedTaxPercent;
  double? lastUpdatedSettingsTaxPercent;

  @override
  Future<Result<List<InvoiceModel>>> fetchInvoices({
    String? customerId,
    InvoiceStatus? statusFilter,
  }) async {
    return Result.success(invoices);
  }

  @override
  Future<Result<InvoiceModel?>> fetchInvoiceById(String invoiceId) async {
    final inv = invoices.where((i) => i.id == invoiceId).firstOrNull;
    return Result.success(inv);
  }

  @override
  Future<Result<InvoiceModel?>> fetchInvoiceByOrderId(String orderId) async {
    final inv = invoices.where((i) => i.serviceOrderId == orderId).firstOrNull;
    return Result.success(inv);
  }

  @override
  Future<Result<String>> recordRefund({
    required String paymentId,
    required int refundAmountCents,
    required String refundReason,
  }) async {
    return const Result.success('ref-001');
  }

  @override
  Future<Result<List<InvoiceItemModel>>> fetchInvoiceItems(
      String invoiceId) async {
    final inv = invoices.where((i) => i.id == invoiceId).firstOrNull;
    return Result.success(inv?.items ?? []);
  }

  @override
  Future<Result<List<PaymentModel>>> fetchInvoicePayments(
      String invoiceId) async {
    final inv = invoices.where((i) => i.id == invoiceId).firstOrNull;
    return Result.success(inv?.payments ?? []);
  }

  @override
  Future<Result<String>> generateInvoice({
    required String serviceOrderId,
    double taxPercent = 11.0,
    int discountCents = 0,
    String? discountReason,
    int depositCents = 0,
    int insuranceCents = 0,
    String? adminId,
  }) async {
    lastGeneratedTaxPercent = taxPercent;
    return const Result.success('new-inv-uuid');
  }

  @override
  Future<Result<String>> recordPayment({
    required String invoiceId,
    required int amountCents,
    required PaymentMethod paymentMethod,
    String? referenceNumber,
    int? cashTenderedCents,
    int changeCents = 0,
    String? adminId,
  }) async {
    return const Result.success('new-pay-uuid');
  }

  @override
  Future<Result<List<Map<String, dynamic>>>>
      fetchEligibleServiceOrdersForInvoice() async {
    return Result.success([
      {
        'id': 'so-uuid-1',
        'order_number': 'SO-202611-0001',
        'status': 'completed',
        'subtotal_labor_cents': 100000000,
        'subtotal_parts_cents': 100000000,
        'customers': {'full_name': 'Alex Pratama'},
        'vehicles': {'license_plate': 'B 5678 CIV'},
      }
    ]);
  }

  @override
  Future<Result<WorkshopSettingsModel>> fetchWorkshopSettings() async {
    return Result.success(workshopSettings);
  }

  @override
  Future<Result<WorkshopSettingsModel>> updateWorkshopSettings({
    required double taxPercent,
    String? workshopName,
    String? workshopAddress,
    String? workshopPhone,
    String? warrantyNotes,
    String? footerNote,
  }) async {
    lastUpdatedSettingsTaxPercent = taxPercent;
    workshopSettings = workshopSettings.copyWith(
      taxPercent: taxPercent,
      workshopName: workshopName,
      workshopAddress: workshopAddress,
      workshopPhone: workshopPhone,
      warrantyNotes: warrantyNotes,
      footerNote: footerNote,
    );
    return Result.success(workshopSettings);
  }

  @override
  Future<Result<InvoiceExportPayload>> fetchInvoiceExportPayload(
      String invoiceId) async {
    final inv = invoices.where((i) => i.id == invoiceId).firstOrNull ??
        invoices.first;
    final vehicleParts = (inv.vehicleModel ?? 'Vehicle').split(' ');
    final brand = vehicleParts.isNotEmpty ? vehicleParts.first : 'PitMate';
    final model = vehicleParts.length > 1
        ? vehicleParts.sublist(1).join(' ')
        : 'Vehicle';

    return Result.success(
      InvoiceExportPayload(
        workshop: workshopSettings,
        invoiceId: inv.id,
        invoiceNumber: inv.invoiceNumber,
        status: inv.status.toDbString(),
        issuedAt: inv.createdAt,
        subtotalLaborCents: inv.subtotalLaborCents,
        subtotalPartsCents: inv.subtotalPartsCents,
        subtotalCents: inv.subtotalCents,
        taxPercent: inv.taxPercent,
        taxAmountCents: inv.taxAmountCents,
        discountCents: inv.discountCents,
        depositAppliedCents: inv.depositAppliedCents,
        insuranceCoverageCents: inv.insuranceCoverageCents,
        totalAmountCents: inv.totalAmountCents,
        amountPaidCents: inv.amountPaidCents,
        balanceDueCents: inv.outstandingBalanceCents,
        orderId: inv.serviceOrderId,
        orderNumber: inv.orderNumber ?? 'SO-0001',
        orderCreatedAt: inv.createdAt,
        orderCompletedAt: inv.updatedAt,
        customerId: inv.customerId,
        customerCode: 'CUST-001',
        customerName: inv.customerName ?? 'Customer',
        vehicleId: 'veh-1',
        licensePlate: inv.vehiclePlate ?? 'B 1234 ABC',
        brand: brand,
        model: model,
        paymentMethodLabel: inv.isPaid ? 'CASH' : 'TEMPO',
        laborItems: inv.items
            .where((i) => i.itemType == InvoiceItemType.labor)
            .map(
              (i) => ExportLaborLine(
                seq: 1,
                code: 'JASA-01',
                description: i.description,
                mechanicName: 'Maman Herman',
                quantity: i.quantity,
                unitPriceCents: i.unitPriceCents,
                lineTotalCents: i.totalPriceCents,
              ),
            )
            .toList(),
        partItems: inv.items
            .where((i) => i.itemType == InvoiceItemType.part)
            .map(
              (i) => ExportPartLine(
                seq: 1,
                code: 'PART-01',
                description: i.description,
                quantity: i.quantity,
                unitPriceCents: i.unitPriceCents,
                lineTotalCents: i.totalPriceCents,
              ),
            )
            .toList(),
      ),
    );
  }
}

void main() {
  final now = DateTime.now();
  final sampleInvoices = [
    InvoiceModel(
      id: 'inv-1',
      invoiceNumber: 'INV-20261124-1001',
      serviceOrderId: 'so-1',
      customerId: 'cust-1',
      status: InvoiceStatus.issued,
      subtotalLaborCents: 50000000,
      subtotalPartsCents: 265000000,
      taxPercent: 11.0,
      taxAmountCents: 34650000,
      discountCents: 0,
      depositAppliedCents: 0,
      insuranceCoverageCents: 0,
      totalAmountCents: 349650000,
      amountPaidCents: 0,
      outstandingBalanceCents: 349650000,
      createdAt: now,
      updatedAt: now,
      customerName: 'Alex Pratama',
      customerPhone: '+62 812-3456-7890',
      vehiclePlate: 'B 5678 CIV',
      vehicleModel: 'Honda Civic Type R (FL5)',
      orderNumber: 'SO-202611-0001',
      items: [
        InvoiceItemModel(
          id: 'item-1',
          invoiceId: 'inv-1',
          itemType: InvoiceItemType.part,
          description: 'Honda OEM Brembo Front Brake Pad Set',
          quantity: 1,
          unitPriceCents: 220000000,
          totalPriceCents: 220000000,
          createdAt: now,
        ),
        InvoiceItemModel(
          id: 'item-2',
          invoiceId: 'inv-1',
          itemType: InvoiceItemType.labor,
          description: 'Front Brake Overhaul Service',
          quantity: 1,
          unitPriceCents: 50000000,
          totalPriceCents: 50000000,
          createdAt: now,
        ),
      ],
    ),
    InvoiceModel(
      id: 'inv-2',
      invoiceNumber: 'INV-20261124-1002',
      serviceOrderId: 'so-2',
      customerId: 'cust-2',
      status: InvoiceStatus.paid,
      subtotalLaborCents: 150000000,
      subtotalPartsCents: 100000000,
      taxPercent: 12.5,
      taxAmountCents: 31250000,
      discountCents: 0,
      depositAppliedCents: 0,
      insuranceCoverageCents: 0,
      totalAmountCents: 281250000,
      amountPaidCents: 281250000,
      outstandingBalanceCents: 0,
      createdAt: now.subtract(const Duration(days: 1)),
      updatedAt: now.subtract(const Duration(days: 1)),
      customerName: 'Siti Rahma',
      customerPhone: '+62 813-9876-5432',
      vehiclePlate: 'B 1234 ABC',
      vehicleModel: 'Toyota GR Yaris',
      orderNumber: 'SO-202611-0002',
      items: [
        InvoiceItemModel(
          id: 'item-3',
          invoiceId: 'inv-2',
          itemType: InvoiceItemType.labor,
          description: 'Major Engine Inspection & Tune-up',
          quantity: 1,
          unitPriceCents: 150000000,
          totalPriceCents: 150000000,
          createdAt: now,
        ),
      ],
    ),
    InvoiceModel(
      id: 'inv-3',
      invoiceNumber: 'INV-20261124-1003',
      serviceOrderId: 'so-3',
      customerId: 'cust-3',
      status: InvoiceStatus.cancelled,
      subtotalLaborCents: 10000000,
      subtotalPartsCents: 0,
      taxPercent: 11.0,
      taxAmountCents: 1100000,
      totalAmountCents: 11100000,
      amountPaidCents: 0,
      outstandingBalanceCents: 0,
      createdAt: now.subtract(const Duration(days: 2)),
      updatedAt: now.subtract(const Duration(days: 2)),
      customerName: 'Cancelled Order',
      vehiclePlate: 'B 9999 XX',
      vehicleModel: 'Mazda MX-5',
      orderNumber: 'SO-202611-0003',
    ),
  ];

  Widget buildAdminInvoicesScreen({
    List<InvoiceModel>? invoices,
    _FakeInvoiceRepository? repository,
  }) {
    final fakeRepo =
        repository ?? _FakeInvoiceRepository(invoices ?? sampleInvoices);

    return ProviderScope(
      overrides: [
        invoiceRepositoryProvider.overrideWithValue(fakeRepo),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: AdminInvoicesScreen(
          initialInvoices: invoices ?? sampleInvoices,
          repository: fakeRepo,
        ),
      ),
    );
  }

  group('AdminInvoicesScreen Widget Tests', () {
    testWidgets('renders screen title, dynamic tax metrics, and filter tabs',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      expect(find.text('INVOICES & SETTLEMENT'), findsOneWidget);
      expect(find.text('FINANCIAL SETTLEMENT'), findsOneWidget);
      expect(find.text('TAX RATE: 11% PPN STANDARD'), findsOneWidget);
      expect(find.byKey(const Key('btn_tax_settings')), findsOneWidget);

      expect(find.text('SETTLED REVENUE'), findsOneWidget);
      expect(find.text('OUTSTANDING BALANCE'), findsOneWidget);
      expect(find.text('11% PPN TAX COLLECTED'), findsOneWidget);
      expect(find.text('TOTAL INVOICES'), findsOneWidget);

      expect(find.text('ALL INVOICES (3)'), findsOneWidget);
      expect(find.text('ISSUED & UNPAID (1)'), findsOneWidget);
      expect(find.text('PAID & SETTLED (1)'), findsOneWidget);
    });

    testWidgets(
        'renders VIEW / EXPORT on all non-cancelled invoices and dynamic tax labels',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      // Unpaid issued invoice 1 has both VIEW / EXPORT and RECORD PAYMENT
      expect(find.byKey(const Key('btn_view_export_invoice_inv-1')),
          findsOneWidget);
      expect(find.byKey(const Key('btn_record_payment_INV-20261124-1001')),
          findsOneWidget);
      expect(find.text('11% PPN'), findsWidgets);

      // Paid invoice 2 has VIEW / EXPORT and dynamic 12.5% PPN
      expect(find.byKey(const Key('btn_view_export_invoice_inv-2')),
          findsOneWidget);
      expect(find.text('12.5% PPN'), findsOneWidget);

      // Cancelled invoice 3 has NO VIEW / EXPORT and NO RECORD PAYMENT
      expect(find.byKey(const Key('btn_view_export_invoice_inv-3')),
          findsNothing);
      expect(find.byKey(const Key('btn_record_payment_INV-20261124-1003')),
          findsNothing);
    });

    testWidgets('renders cleanly with zero overflow on 375px mobile viewport',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('btn_tax_settings')), findsOneWidget);
      expect(find.byKey(const Key('btn_open_generate_invoice')), findsOneWidget);
      expect(find.byKey(const Key('input_search_invoices')), findsOneWidget);
    });

    testWidgets('switches between filter tabs correctly', (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      await tester.tap(find.text('ISSUED & UNPAID (1)'));
      await tester.pumpAndSettle();

      expect(find.text('INV-20261124-1001'), findsOneWidget);
      expect(find.text('INV-20261124-1002'), findsNothing);

      await tester.tap(find.text('PAID & SETTLED (1)'));
      await tester.pumpAndSettle();

      expect(find.text('INV-20261124-1002'), findsOneWidget);
      expect(find.text('INV-20261124-1001'), findsNothing);
    });

    testWidgets('opens itemized breakdown bottom sheet with dynamic tax label',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_breakdown_INV-20261124-1002')));
      await tester.pumpAndSettle();

      expect(find.text('INVOICE ITEMIZED BREAKDOWN'), findsOneWidget);
      expect(find.text('Major Engine Inspection & Tune-up'), findsOneWidget);
      expect(find.text('PPN (12.5%)'), findsOneWidget);
    });

    testWidgets('opens payment settlement modal and tests cash change calc',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const Key('btn_record_payment_INV-20261124-1001')));
      await tester.pumpAndSettle();

      expect(find.text('SELECT SETTLEMENT METHOD'), findsOneWidget);
      await tester.enterText(
          find.byKey(const Key('input_cash_tendered')), '3500000');
      await tester.pumpAndSettle();

      expect(find.text('Rp 3.500'), findsOneWidget);

      await tester.tap(find.byKey(const Key('chip_payment_qris')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('input_payment_reference')), findsOneWidget);
    });

    testWidgets(
        'opens InvoiceExportPreviewDialog with PNG/JPG/Print actions on VIEW / EXPORT tap',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildAdminInvoicesScreen());
      await tester.pumpAndSettle();

      await tester
          .tap(find.byKey(const Key('btn_view_export_invoice_inv-2')));
      await tester.pumpAndSettle();

      expect(find.text('INVOICE PREVIEW & EXPORT'), findsOneWidget);
      expect(find.text('No. Invoice: #INV-20261124-1002'), findsOneWidget);
      expect(find.byKey(const Key('btn_export_png')), findsOneWidget);
      expect(find.byKey(const Key('btn_export_jpg')), findsOneWidget);
      expect(find.byKey(const Key('btn_print_invoice')), findsOneWidget);
    });

    testWidgets(
        'edits workshop settings and PPN tax rate and reloads screen headers',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = _FakeInvoiceRepository(sampleInvoices);
      await tester.pumpWidget(buildAdminInvoicesScreen(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_tax_settings')));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('input_settings_tax_percent')), '12.5');
      await tester.enterText(
          find.byKey(const Key('input_settings_workshop_name')),
          'PITMATE PRO GARAGE');
      await tester.tap(find.byKey(const Key('btn_save_workshop_settings')));
      await tester.pumpAndSettle();

      expect(repo.lastUpdatedSettingsTaxPercent, 12.5);
      expect(repo.workshopSettings.workshopName, 'PITMATE PRO GARAGE');
      expect(find.text('TAX RATE: 12.5% PPN STANDARD'), findsOneWidget);
      expect(find.text('12.5% PPN TAX COLLECTED'), findsOneWidget);
    });

    testWidgets(
        'Generate Invoice dialog allows live editable PPN tax rate and updates estimate',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = _FakeInvoiceRepository(
        sampleInvoices,
        settings: const WorkshopSettingsModel(taxPercent: 11.0),
      );
      await tester.pumpWidget(buildAdminInvoicesScreen(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_open_generate_invoice')));
      await tester.pumpAndSettle();

      final taxField = find.byKey(const Key('input_invoice_tax_percent'));
      expect(taxField, findsOneWidget);
      // Initialized to 11% on Rp 2.000.000 subtotal => Rp 220.000 tax => Rp 2.220.000 total
      expect(find.text('PPN (11%)'), findsOneWidget);
      expect(find.text('Rp 2.220.000'), findsOneWidget);

      // Edit PPN to 12.5% => Rp 250.000 tax => Rp 2.250.000 total
      await tester.enterText(taxField, '12.5');
      await tester.pumpAndSettle();

      expect(find.text('PPN (12.5%)'), findsOneWidget);
      expect(find.text('Rp 250.000'), findsOneWidget);
      expect(find.text('Rp 2.250.000'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_confirm_generate_invoice')));
      await tester.pumpAndSettle();

      expect(repo.lastGeneratedTaxPercent, 12.5);
    });
  });
}
