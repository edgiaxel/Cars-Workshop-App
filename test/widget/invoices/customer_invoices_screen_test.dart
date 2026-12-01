import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';
import 'package:pitmate/features/invoices/data/repositories/invoice_repository.dart';
import 'package:pitmate/features/invoices/presentation/customer_invoices_screen.dart';

class _FakeCustomerInvoiceRepository implements IInvoiceRepository {
  _FakeCustomerInvoiceRepository(this.invoices);

  List<InvoiceModel> invoices;
  PaymentMethod? lastPaymentMethod;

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
    return const Result.success([]);
  }

  @override
  Future<Result<List<PaymentModel>>> fetchInvoicePayments(
      String invoiceId) async {
    return const Result.success([]);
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
    return const Result.success('inv-uuid');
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
    lastPaymentMethod = paymentMethod;
    invoices = invoices.map((inv) {
      if (inv.id == invoiceId) {
        return inv.copyWith(
          status: InvoiceStatus.paid,
          amountPaidCents: inv.totalAmountCents,
          outstandingBalanceCents: 0,
        );
      }
      return inv;
    }).toList();
    return const Result.success('pay-uuid');
  }

  @override
  Future<Result<List<Map<String, dynamic>>>>
      fetchEligibleServiceOrdersForInvoice() async {
    return const Result.success([]);
  }

  @override
  Future<Result<WorkshopSettingsModel>> fetchWorkshopSettings() async {
    return const Result.success(WorkshopSettingsModel());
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
    return Result.success(WorkshopSettingsModel(taxPercent: taxPercent));
  }

  @override
  Future<Result<InvoiceExportPayload>> fetchInvoiceExportPayload(
      String invoiceId) async {
    final inv = invoices.where((i) => i.id == invoiceId).firstOrNull ??
        invoices.first;
    return Result.success(
      InvoiceExportPayload(
        workshop: WorkshopSettingsModel(taxPercent: inv.taxPercent),
        invoiceId: inv.id,
        invoiceNumber: inv.invoiceNumber,
        status: inv.status.toDbString(),
        issuedAt: inv.createdAt,
        subtotalLaborCents: inv.subtotalLaborCents,
        subtotalPartsCents: inv.subtotalPartsCents,
        subtotalCents: inv.subtotalCents,
        taxPercent: inv.taxPercent,
        taxAmountCents: inv.taxAmountCents,
        totalAmountCents: inv.totalAmountCents,
        amountPaidCents: inv.amountPaidCents,
        balanceDueCents: inv.outstandingBalanceCents,
        orderId: inv.serviceOrderId,
        orderNumber: inv.orderNumber ?? 'SO-001',
        orderCreatedAt: inv.createdAt,
        orderCompletedAt: inv.updatedAt,
        customerId: inv.customerId,
        customerCode: 'CUST-001',
        customerName: inv.customerName ?? 'Alex Pratama',
        vehicleId: 'veh-1',
        licensePlate: inv.vehiclePlate ?? 'B 5678 CIV',
        brand: 'Honda',
        model: inv.vehicleModel ?? 'Civic Type R (FL5)',
        paymentMethodLabel: inv.isPaid ? 'BANK TRANSFER' : 'TEMPO',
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
      taxPercent: 12.5,
      taxAmountCents: 39375000,
      totalAmountCents: 354375000,
      amountPaidCents: 0,
      outstandingBalanceCents: 354375000,
      createdAt: now,
      updatedAt: now,
      customerName: 'Alex Pratama',
      vehiclePlate: 'B 5678 CIV',
      vehicleModel: 'Honda Civic Type R (FL5)',
    ),
  ];

  Widget buildCustomerInvoicesScreen({
    Key? screenKey,
    List<InvoiceModel>? invoices,
    _FakeCustomerInvoiceRepository? repository,
  }) {
    final fakeRepo =
        repository ?? _FakeCustomerInvoiceRepository(invoices ?? sampleInvoices);

    return ProviderScope(
      overrides: [
        invoiceRepositoryProvider.overrideWithValue(fakeRepo),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: CustomerInvoicesScreen(
          key: screenKey,
          initialInvoices: invoices ?? sampleInvoices,
          repository: fakeRepo,
          customerId: 'cust-1',
        ),
      ),
    );
  }

  group('CustomerInvoicesScreen Widget Tests', () {
    testWidgets(
        'renders outstanding balance banner, dynamic tax label, and VIEW / EXPORT',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildCustomerInvoicesScreen());
      await tester.pumpAndSettle();

      expect(find.text('INVOICES & PAYMENTS'), findsOneWidget);
      expect(find.text('TOTAL OUTSTANDING BALANCE DUE'), findsOneWidget);
      expect(find.text('TAX INVOICE 12.5% PPN'), findsOneWidget);
      expect(find.textContaining('12.5% PPN:'), findsOneWidget);
      expect(find.text('Rp 3.543.750'), findsWidgets);
      expect(find.byKey(const Key('btn_pay_all_or_first_due')), findsOneWidget);

      expect(find.text('INV-20261124-1001'), findsOneWidget);
      expect(find.textContaining('Honda Civic Type R (FL5)'), findsOneWidget);
      expect(find.byKey(const Key('btn_customer_pay_now_INV-20261124-1001')),
          findsOneWidget);
      expect(
          find.byKey(const Key('btn_customer_view_receipt_INV-20261124-1001')),
          findsOneWidget);
      expect(find.text('VIEW / EXPORT'), findsOneWidget);
    });

    testWidgets('renders cleanly with zero overflow on 375px mobile viewport',
        (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildCustomerInvoicesScreen());
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('VIEW / EXPORT'), findsOneWidget);
      expect(find.byKey(const Key('btn_customer_pay_now_INV-20261124-1001')),
          findsOneWidget);
    });

    testWidgets(
        'opens InvoiceExportPreviewDialog on Pending and Settled invoices',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(buildCustomerInvoicesScreen());
      await tester.pumpAndSettle();

      await tester.tap(
          find.byKey(const Key('btn_customer_view_receipt_INV-20261124-1001')));
      await tester.pumpAndSettle();

      expect(find.text('INVOICE PREVIEW & EXPORT'), findsOneWidget);
      expect(find.byKey(const Key('btn_export_png')), findsOneWidget);
      expect(find.byKey(const Key('btn_export_jpg')), findsOneWidget);
      expect(find.byKey(const Key('btn_print_invoice')), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_close_export_preview')));
      await tester.pumpAndSettle();

      // Also check Settled History shows RECEIPT / EXPORT
      final paidInv = [
        sampleInvoices.first.copyWith(
          status: InvoiceStatus.paid,
          amountPaidCents: sampleInvoices.first.totalAmountCents,
          outstandingBalanceCents: 0,
        ),
      ];
      await tester.pumpWidget(
        buildCustomerInvoicesScreen(
          screenKey: const Key('settled_customer_screen'),
          invoices: paidInv,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tab_customer_paid')));
      await tester.pumpAndSettle();

      expect(find.text('RECEIPT / EXPORT'), findsOneWidget);
    });

    testWidgets(
        'opens 1-click settlement sheet, switches channels, and moves invoice to Settled History',
        (tester) async {
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final repo = _FakeCustomerInvoiceRepository(sampleInvoices);
      await tester.pumpWidget(buildCustomerInvoicesScreen(repository: repo));
      await tester.pumpAndSettle();

      await tester.tap(
          find.byKey(const Key('btn_customer_pay_now_INV-20261124-1001')));
      await tester.pumpAndSettle();

      expect(find.text('SECURE 1-CLICK SETTLEMENT'), findsOneWidget);
      expect(find.text('Pay Rp 3.543.750'), findsOneWidget);
      expect(find.byKey(const Key('channel_tile_qris')), findsOneWidget);
      expect(find.byKey(const Key('channel_tile_card')), findsOneWidget);
      expect(find.byKey(const Key('channel_tile_bankTransfer')), findsOneWidget);

      await tester.tap(find.byKey(const Key('channel_tile_bankTransfer')));
      await tester.pumpAndSettle();
      expect(find.text('Bank Transfer / VA'), findsOneWidget);

      await tester.tap(find.byKey(const Key('channel_tile_card')));
      await tester.pumpAndSettle();
      expect(find.text('Saved Debit / Credit Card'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_confirm_customer_settlement')));
      await tester.pumpAndSettle();

      expect(repo.lastPaymentMethod, PaymentMethod.card);
      expect(find.text('INVOICE PREVIEW & EXPORT'), findsOneWidget);

      await tester.tap(find.byKey(const Key('btn_close_export_preview')));
      await tester.pumpAndSettle();

      expect(find.text('PENDING SETTLEMENT (0)'), findsOneWidget);
      expect(find.text('SETTLED HISTORY (1)'), findsOneWidget);
      expect(find.text('RECEIPT / EXPORT'), findsOneWidget);
    });
  });
}
