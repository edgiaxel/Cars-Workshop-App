import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pitmate/app/theme/app_theme.dart';
import 'package:pitmate/core/errors/app_exception.dart';
import 'package:pitmate/core/utils/result.dart';
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/data/models/invoice_model.dart';
import 'package:pitmate/features/invoices/data/repositories/invoice_repository.dart';
import 'package:pitmate/features/invoices/presentation/widgets/invoice_export_preview_dialog.dart';
import 'package:pitmate/features/invoices/presentation/widgets/printable_invoice_sheet.dart';
import 'package:pitmate/features/invoices/services/invoice_export_service.dart';

class _FakeExportRepository implements IInvoiceRepository {
  _FakeExportRepository({
    this.payload,
    this.shouldFail = false,
  });

  InvoiceExportPayload? payload;
  bool shouldFail;
  int fetchCalls = 0;

  @override
  Future<Result<InvoiceExportPayload>> fetchInvoiceExportPayload(
      String invoiceId) async {
    fetchCalls++;
    if (shouldFail || payload == null) {
      return const Result.failure(
        DatabaseException('Failed to fetch export payload'),
      );
    }
    return Result.success(payload!);
  }

  @override
  Future<Result<WorkshopSettingsModel>> fetchWorkshopSettings() async =>
      const Result.success(WorkshopSettingsModel());

  @override
  Future<Result<WorkshopSettingsModel>> updateWorkshopSettings({
    required double taxPercent,
    String? workshopName,
    String? workshopAddress,
    String? workshopPhone,
    String? warrantyNotes,
    String? footerNote,
  }) async =>
      Result.success(WorkshopSettingsModel(taxPercent: taxPercent));

  @override
  Future<Result<List<InvoiceModel>>> fetchInvoices({
    String? customerId,
    InvoiceStatus? statusFilter,
  }) async =>
      const Result.success([]);

  @override
  Future<Result<InvoiceModel?>> fetchInvoiceById(String invoiceId) async =>
      const Result.success(null);

  @override
  Future<Result<InvoiceModel?>> fetchInvoiceByOrderId(String orderId) async =>
      const Result.success(null);

  @override
  Future<Result<List<InvoiceItemModel>>> fetchInvoiceItems(
          String invoiceId) async =>
      const Result.success([]);

  @override
  Future<Result<List<PaymentModel>>> fetchInvoicePayments(
          String invoiceId) async =>
      const Result.success([]);

  @override
  Future<Result<String>> generateInvoice({
    required String serviceOrderId,
    double taxPercent = 11.0,
    int discountCents = 0,
    int depositCents = 0,
    int insuranceCents = 0,
    String? adminId,
    String? discountReason,
  }) async =>
      const Result.success('inv-1');

  @override
  Future<Result<String>> recordPayment({
    required String invoiceId,
    required int amountCents,
    required PaymentMethod paymentMethod,
    String? referenceNumber,
    int? cashTenderedCents,
    int changeCents = 0,
    String? adminId,
  }) async =>
      const Result.success('pay-1');

  @override
  Future<Result<String>> recordRefund({
    required String paymentId,
    required int refundAmountCents,
    required String refundReason,
  }) async =>
      const Result.success('ref-1');

  @override
  Future<Result<List<Map<String, dynamic>>>>
      fetchEligibleServiceOrdersForInvoice() async =>
          const Result.success([]);
}

class _FakeInvoiceExportService extends InvoiceExportService {
  _FakeInvoiceExportService({
    this.completer,
    this.throwError = false,
  });

  Completer<String>? completer;
  bool throwError;
  int pngExportCalls = 0;
  int jpgExportCalls = 0;
  int printCalls = 0;

  @override
  Future<String> exportPng(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
  }) async {
    pngExportCalls++;
    if (completer != null) return completer!.future;
    if (throwError) throw StateError('Simulated PNG failure');
    return 'Downloaded Invoice_$invoiceNumber.png';
  }

  @override
  Future<String> exportJpg(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
    int quality = 92,
  }) async {
    jpgExportCalls++;
    if (throwError) throw StateError('Simulated JPG failure');
    return 'Downloaded Invoice_$invoiceNumber.jpg';
  }

  @override
  Future<bool> printInvoice(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
  }) async {
    printCalls++;
    if (throwError) throw StateError('Simulated print failure');
    return true;
  }

  @override
  Future<Uint8List> capturePngBytes(
    GlobalKey boundaryKey, {
    double pixelRatio = 2.5,
  }) async {
    return Uint8List.fromList([0x89, 0x50, 0x4E, 0x47]);
  }
}

InvoiceExportPayload _buildSamplePayload({
  String paymentMethodLabel = 'TEMPO',
  int amountPaidCents = 0,
  int balanceDueCents = 55687500,
  int cashTenderedCents = 0,
  int changeGivenCents = 0,
  int discountCents = 0,
  int depositCents = 0,
  int insuranceCents = 0,
  bool emptyLines = false,
}) {
  return InvoiceExportPayload(
    workshop: const WorkshopSettingsModel(
      taxPercent: 12.5,
      workshopName: 'BENGKEL MOBIL NS MEDIA',
      workshopAddress: 'JL. KH. USMAN DHOMIRI NO.59 - CIMAHI',
      workshopPhone: '085317594499',
      warrantyNotes: '- Service: 2 Minggu / 500 KM\n- Service Berat: 1 Bulan / 1000 KM',
      footerNote: '---Terima kasih atas kesetiaan dan kepercayaan Anda kepada kami---',
    ),
    invoiceId: 'inv-001',
    invoiceNumber: '20220111-0001',
    status: balanceDueCents == 0 ? 'paid' : 'issued',
    issuedAt: DateTime(2022, 1, 11, 12, 0),
    subtotalLaborCents: emptyLines ? 0 : 40000000,
    subtotalPartsCents: emptyLines ? 0 : 9500000,
    subtotalCents: emptyLines ? 0 : 49500000,
    taxPercent: 12.5,
    taxAmountCents: emptyLines ? 0 : 6187500,
    discountCents: discountCents,
    depositAppliedCents: depositCents,
    insuranceCoverageCents: insuranceCents,
    totalAmountCents: emptyLines ? 0 : 55687500,
    amountPaidCents: amountPaidCents,
    balanceDueCents: balanceDueCents,
    cashTenderedCents: cashTenderedCents,
    changeGivenCents: changeGivenCents,
    notes: 'full tune up service',
    orderId: 'so-001',
    orderNumber: '#WO-00001',
    orderCreatedAt: DateTime(2021, 12, 12, 7, 51),
    orderCompletedAt: DateTime(2022, 1, 11, 11, 18),
    complaintSummary: '1. REPLACE TIMING BELT\n2. REPLACE FR BRAKE PAD',
    mileageIn: 54521,
    customerId: 'cust-001',
    customerCode: '2112110001',
    customerName: 'Dedi Koswara',
    vehicleId: 'veh-001',
    licensePlate: 'D1234XYZ',
    brand: 'TOYOTA',
    model: 'RUSH 2000',
    year: 2020,
    engineType: '2000',
    vin: 'SAD3434SC',
    currentMileage: 54521,
    adminName: 'Admin',
    mechanics: const ['MAMAN HERMAN'],
    laborItems: emptyLines
        ? const []
        : const [
            ExportLaborLine(
              seq: 1,
              code: 'L0001',
              description: 'SERVICE FULL MESIN (TUNE UP) MINI BUS',
              mechanicName: 'MAMAN HERMAN',
              quantity: 1,
              unitPriceCents: 40000000,
              discountCents: 0,
              lineTotalCents: 40000000,
            ),
          ],
    partItems: emptyLines
        ? const []
        : const [
            ExportPartLine(
              seq: 1,
              code: 'S00001 | 54845121',
              description: 'OLI SHELL HELIX 5LT',
              quantity: 1,
              unitPriceCents: 9500000,
              discountCents: 0,
              lineTotalCents: 9500000,
            ),
          ],
    paymentMethodLabel: paymentMethodLabel,
    nextServiceDueDate: DateTime(2022, 4, 11),
    nextServiceDueMileage: 59521,
  );
}

void main() {
  group('PrintableInvoiceSheet Widget Tests', () {
    testWidgets('renders full Invoice.png layout with RepaintBoundary and dynamic PPN',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final boundaryKey = GlobalKey();
      final payload = _buildSamplePayload(
        paymentMethodLabel: 'TEMPO',
        amountPaidCents: 10000000,
        balanceDueCents: 45687500,
        discountCents: 5000000,
        depositCents: 2500000,
        insuranceCents: 3000000,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PrintableInvoiceSheet(
                payload: payload,
                boundaryKey: boundaryKey,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(boundaryKey), findsOneWidget);
      expect(find.byKey(const Key('invoice_car_emblem')), findsOneWidget);
      expect(find.text('BENGKEL MOBIL NS MEDIA'), findsOneWidget);
      expect(find.text('INVOICE'), findsOneWidget);
      expect(find.text('No. Invoice: #20220111-0001'), findsOneWidget);

      // Metadata grid labels & values
      expect(find.text('No. WO'), findsOneWidget);
      expect(find.text('#WO-00001'), findsOneWidget);
      expect(find.text('ID Customer'), findsOneWidget);
      expect(find.text('D1234XYZ'), findsOneWidget);
      expect(find.text('TOYOTA RUSH 2000'), findsOneWidget);
      expect(find.text('54.521'), findsOneWidget);

      // Tables
      expect(find.text('Item Layanan/Jasa/Service:'), findsOneWidget);
      expect(find.text('SERVICE FULL MESIN (TUNE UP) MINI BUS'), findsOneWidget);
      expect(find.text('Item Brg/Sparepart:'), findsOneWidget);
      expect(find.text('OLI SHELL HELIX 5LT'), findsOneWidget);
      expect(find.text('SUBTOTAL JASA: Rp 400.000'), findsOneWidget);
      expect(find.text('SUBTOTAL SPAREPART: Rp 95.000'), findsOneWidget);

      // Summary box with dynamic PPn (12.5%) & TEMPO balance due
      expect(find.text('PPn (12.5%)'), findsOneWidget);
      expect(find.text('ASURANSI'), findsOneWidget);
      expect(find.text('DEPOSIT'), findsOneWidget);
      expect(find.text('BAYAR & Sisa Tagihan'), findsOneWidget);
      expect(find.text('PAYMENT METHOD :'), findsOneWidget);
      expect(find.text('TEMPO'), findsOneWidget);

      // Footer
      expect(find.text('Garansi Service:'), findsOneWidget);
      expect(find.text('SERVICE KEMBALI:'), findsOneWidget);
      expect(find.text('11-Apr-2022'), findsOneWidget);
      expect(find.text('59.521'), findsOneWidget);
      expect(find.text('( DEDI KOSWARA )'), findsOneWidget);
      expect(find.text('( ADMIN )'), findsOneWidget);
      expect(find.text('*****'), findsOneWidget);
    });

    testWidgets('handles empty labor and part lists and cash change cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final payload = _buildSamplePayload(
        paymentMethodLabel: 'CASH',
        amountPaidCents: 55687500,
        balanceDueCents: 0,
        cashTenderedCents: 60000000,
        changeGivenCents: 4312500,
        emptyLines: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PrintableInvoiceSheet(payload: payload),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('BAYAR & Kembali'), findsOneWidget);
      expect(find.text('Rp 600.000 | Rp 43.125'), findsOneWidget);
      expect(find.text('CASH'), findsOneWidget);
      expect(find.text('-'), findsWidgets);
    });
  });

  group('InvoiceExportPreviewDialog Responsive & State Tests', () {
    testWidgets('renders with zero overflow on 375px mobile and 1280px desktop',
        (tester) async {
      final payload = _buildSamplePayload();
      final fakeRepo = _FakeExportRepository(payload: payload);
      final fakeService = _FakeInvoiceExportService();

      for (final size in [const Size(375, 812), const Size(1280, 900)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: AppTheme.lightTheme,
              home: Scaffold(
                body: Builder(
                  builder: (context) => InvoiceExportPreviewDialog(
                    invoiceId: 'inv-001',
                    invoiceNumber: '20220111-0001',
                    repository: fakeRepo,
                    exportService: fakeService,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('btn_export_png')), findsOneWidget);
        expect(find.byKey(const Key('btn_export_jpg')), findsOneWidget);
        expect(find.byKey(const Key('btn_print_invoice')), findsOneWidget);

        // Touch target >= 44px height check
        expect(
          tester.getSize(find.byKey(const Key('btn_export_png'))).height,
          greaterThanOrEqualTo(44.0),
        );
        expect(
          tester.getSize(find.byKey(const Key('btn_export_jpg'))).height,
          greaterThanOrEqualTo(44.0),
        );
        expect(
          tester.getSize(find.byKey(const Key('btn_print_invoice'))).height,
          greaterThanOrEqualTo(44.0),
        );
      }
      tester.view.resetPhysicalSize();
    });

    testWidgets('handles payload error with retry and shows export feedback',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final fakeRepo = _FakeExportRepository(
        payload: _buildSamplePayload(),
        shouldFail: true,
      );
      final completer = Completer<String>();
      final fakeService = _FakeInvoiceExportService(completer: completer);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: InvoiceExportPreviewDialog(
                invoiceId: 'inv-001',
                repository: fakeRepo,
                exportService: fakeService,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Error state and retry
      expect(find.text('Failed to load invoice export payload'), findsOneWidget);
      expect(find.byKey(const Key('btn_retry_export_payload')), findsOneWidget);

      fakeRepo.shouldFail = false;
      await tester.tap(find.byKey(const Key('btn_retry_export_payload')));
      await tester.pumpAndSettle();

      expect(fakeRepo.fetchCalls, 2);
      expect(find.text('No. Invoice: #20220111-0001'), findsOneWidget);

      // Tap EXPORT PNG and confirm button is disabled + progress shown while active
      await tester.tap(find.byKey(const Key('btn_export_png')));
      await tester.pump();
      expect(find.text('Exporting PNG...'), findsOneWidget);
      final pngBtn =
          tester.widget<OutlinedButton>(find.byKey(const Key('btn_export_png')));
      expect(pngBtn.onPressed, isNull);

      completer.complete('Downloaded Invoice_20220111-0001.png');
      await tester.pumpAndSettle();

      expect(fakeService.pngExportCalls, 1);
      expect(
        find.text('Downloaded Invoice_20220111-0001.png'),
        findsOneWidget,
      );

      // Tap EXPORT JPG & PRINT
      await tester.tap(find.byKey(const Key('btn_export_jpg')));
      await tester.pumpAndSettle();
      expect(fakeService.jpgExportCalls, 1);

      await tester.tap(find.byKey(const Key('btn_print_invoice')));
      await tester.pumpAndSettle();
      expect(fakeService.printCalls, 1);
    });

    testWidgets('shows honest error SnackBar when export fails', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final failingService = _FakeInvoiceExportService(throwError: true);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: Scaffold(
              body: InvoiceExportPreviewDialog(
                invoiceId: 'inv-001',
                initialPayload: _buildSamplePayload(),
                exportService: failingService,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('btn_export_jpg')));
      await tester.pumpAndSettle();

      expect(find.textContaining('JPG export failed:'), findsOneWidget);
    });

    testWidgets('prints transaction channel line when populated on export payload',
        (tester) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final payload = InvoiceExportPayload.fromJson({
        ..._buildSamplePayload().toJson(),
        'transaction_channel': 'walk_in',
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PrintableInvoiceSheet(payload: payload),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Channel:', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('Walk-in (Admin Counter)', findRichText: true),
        findsOneWidget,
      );
    });
  });
}
