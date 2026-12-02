import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pitmate/features/invoices/data/models/invoice_export_payload.dart';
import 'package:pitmate/features/invoices/services/invoice_export_service.dart';

void main() {
  group('formatTaxPercent & Export Payload Models Unit Tests', () {
    test('formatTaxPercent formats whole and fractional tax rates cleanly', () {
      expect(formatTaxPercent(11.0), '11');
      expect(formatTaxPercent(11.00), '11');
      expect(formatTaxPercent(12.5), '12.5');
      expect(formatTaxPercent(10.25), '10.25');
      expect(formatTaxPercent(0.0), '0');
      expect(formatTaxPercent(100.0), '100');
      expect(formatTaxPercent(double.nan), '0');
    });

    test('WorkshopSettingsModel parses both table and RPC payload schemas', () {
      final fromTable = WorkshopSettingsModel.fromJson({
        'tax_percent': 12.5,
        'max_discount_percent': 15.0,
        'workshop_name': 'BENGKEL PITMATE TEST',
        'workshop_address': 'Jl. Balap No. 1, Bandung',
        'workshop_phone': '022-777888',
        'warranty_notes': 'Garansi 30 Hari',
        'footer_note': 'Terima kasih',
      });

      expect(fromTable.taxPercent, 12.5);
      expect(fromTable.maxDiscountPercent, 15.0);
      expect(fromTable.workshopName, 'BENGKEL PITMATE TEST');
      expect(fromTable.name, 'BENGKEL PITMATE TEST');
      expect(fromTable.address, 'Jl. Balap No. 1, Bandung');
      expect(fromTable.phone, '022-777888');
      expect(fromTable.warrantyNotes, 'Garansi 30 Hari');
      expect(fromTable.footerNote, 'Terima kasih');

      final fromRpcNested = WorkshopSettingsModel.fromJson({
        'name': 'PITMATE RPC',
        'address': 'Jl. Sudirman No. 9',
        'phone': '021-998877',
        'tax_percent': 11,
        'warranty_notes': 'Garansi 14 Hari',
        'footer_note': 'Hati-hati di jalan',
      });

      expect(fromRpcNested.workshopName, 'PITMATE RPC');
      expect(fromRpcNested.workshopAddress, 'Jl. Sudirman No. 9');
      expect(fromRpcNested.workshopPhone, '021-998877');
      expect(fromRpcNested.taxPercent, 11.0);

      final copied = fromRpcNested.copyWith(taxPercent: 12.0);
      expect(copied.taxPercent, 12.0);
      expect(copied.workshopName, 'PITMATE RPC');
    });

    test('InvoiceExportPayload parses RPC JSONB and preserves integer cents', () {
      final rawPayload = <String, dynamic>{
        'workshop': {
          'name': 'BENGKEL MOBIL NS MEDIA',
          'address': 'JL. KH. USMAN DHOMIRI NO.59 - CIMAHI',
          'phone': '085317594499',
          'tax_percent': 12.5,
          'warranty_notes': '- Service: 2 Minggu / 500 KM',
          'footer_note': '---Terima kasih---',
        },
        'invoice': {
          'id': 'inv-100',
          'invoice_number': '20220111-0001',
          'status': 'partially_paid',
          'issued_at': '2022-01-11T10:00:00Z',
          'subtotal_labor_cents': 40000000,
          'subtotal_parts_cents': 9500000,
          'subtotal_cents': 49500000,
          'tax_percent': 12.5,
          'tax_amount_cents': 6187500,
          'discount_cents': 0,
          'deposit_applied_cents': 0,
          'insurance_coverage_cents': 0,
          'total_amount_cents': 55687500,
          'amount_paid_cents': 20000000,
          'balance_due_cents': 35687500,
          'cash_tendered_cents': 0,
          'change_given_cents': 0,
          'notes': 'full tune up service',
        },
        'order': {
          'id': 'so-100',
          'order_number': 'WO-00001',
          'created_at': '2021-12-12T07:51:00Z',
          'completed_at': '2022-01-11T11:18:00Z',
          'complaint_summary': '1. REPLACE TIMING BELT\n2. WATER PUMP REMBES',
          'mileage_in': 54521,
          'assigned_bay': 'Bay 01',
        },
        'customer': {
          'id': 'cust-100',
          'code': 'CUST-211211',
          'full_name': 'DEDI KOSWARA',
          'phone': '08123456789',
          'email': 'dedi@example.com',
          'customer_type': 'individual',
          'company_name': null,
        },
        'vehicle': {
          'id': 'veh-100',
          'license_plate': 'D1234XYZ',
          'brand': 'TOYOTA',
          'model': 'RUSH 2000',
          'year': 2020,
          'engine_type': '2000',
          'vin': 'SAD3434SC',
          'color': 'Silver',
          'current_mileage': 54521,
        },
        'admin_name': 'ADMIN',
        'mechanics': ['MAMAN HERMAN', 'MAMAN HERMAN', 'BUDI'],
        'labor_items': [
          {
            'seq': 1,
            'code': 'L0001',
            'description': 'SERVICE FULL MESIN (TUNE UP) MINI BUS',
            'mechanic_name': 'MAMAN HERMAN',
            'quantity': 1,
            'unit_price_cents': 40000000,
            'discount_cents': 0,
            'line_total_cents': 40000000,
          },
        ],
        'part_items': [
          {
            'seq': 1,
            'code': 'S00001 | 54845121',
            'description': 'OLI SHELL HELIX 5LT',
            'quantity': 1,
            'unit_price_cents': 9500000,
            'discount_cents': 0,
            'line_total_cents': 9500000,
          },
        ],
        'payments': [
          {
            'payment_number': 'PAY-01',
            'payment_method': 'qris',
            'amount_cents': 20000000,
            'tendered_cents': 20000000,
            'change_cents': 0,
            'paid_at': '2022-01-11T10:05:00Z',
          },
        ],
        'payment_method_label': 'TEMPO',
        'next_service': {
          'due_date': '2022-04-11',
          'due_mileage': 59521,
        },
      };

      final payload = InvoiceExportPayload.fromJson(rawPayload);
      expect(payload.invoiceNumber, '20220111-0001');
      expect(payload.subtotalLaborCents, 40000000);
      expect(payload.subtotalPartsCents, 9500000);
      expect(payload.taxPercent, 12.5);
      expect(payload.taxAmountCents, 6187500);
      expect(payload.balanceDueCents, 35687500);
      expect(payload.vehicleUnit, 'TOYOTA RUSH 2000');
      expect(payload.mechanicsJoined, 'MAMAN HERMAN, BUDI');
      expect(payload.totalLaborQty, 1);
      expect(payload.totalLaborLineCents, 40000000);
      expect(payload.totalPartsQty, 1);
      expect(payload.totalPartsLineCents, 9500000);
      expect(payload.paymentMethodLabel, 'TEMPO');
      expect(payload.nextServiceDueMileage, 59521);

      final roundtrip = InvoiceExportPayload.fromJson(payload.toJson());
      expect(roundtrip.invoiceNumber, payload.invoiceNumber);
      expect(roundtrip.totalAmountCents, payload.totalAmountCents);
      expect(roundtrip.laborItems.length, 1);
      expect(roundtrip.partItems.length, 1);
      expect(roundtrip.payments.length, 1);
    });
  });

  group('InvoiceExportService Unit & Capture Tests', () {
    const service = InvoiceExportService();

    test('convertPngToJpgBytes composites transparent PNG onto white JPG', () {
      // Create a 20x20 RGBA image with transparent background and a dark pixel.
      final source = img.Image(width: 20, height: 20, numChannels: 4);
      img.fill(source, color: img.ColorRgba8(0, 0, 0, 0));
      source.setPixelRgba(10, 10, 17, 24, 39, 255);
      final pngBytes = Uint8List.fromList(img.encodePng(source));

      final jpgBytes = service.convertPngToJpgBytes(pngBytes, quality: 92);

      // JPEG SOI (0xFF 0xD8) and EOI (0xFF 0xD9) markers.
      expect(jpgBytes.length, greaterThan(10));
      expect(jpgBytes[0], 0xFF);
      expect(jpgBytes[1], 0xD8);
      expect(jpgBytes[jpgBytes.length - 2], 0xFF);
      expect(jpgBytes[jpgBytes.length - 1], 0xD9);

      final decodedJpg = img.decodeJpg(jpgBytes);
      expect(decodedJpg, isNotNull);
      expect(decodedJpg!.width, 20);
      expect(decodedJpg.height, 20);
      // Background pixel (0,0) should be opaque white (255, 255, 255), not black.
      final bgPixel = decodedJpg.getPixel(0, 0);
      expect(bgPixel.r.toInt(), greaterThan(250));
      expect(bgPixel.g.toInt(), greaterThan(250));
      expect(bgPixel.b.toInt(), greaterThan(250));
    });

    test('buildPdfBytes wraps PNG bytes into a valid A4 PDF document', () async {
      final source = img.Image(width: 40, height: 60);
      img.fill(source, color: img.ColorRgb8(255, 255, 255));
      final pngBytes = Uint8List.fromList(img.encodePng(source));

      final pdfBytes = await service.buildPdfBytes(pngBytes);
      expect(pdfBytes.length, greaterThan(100));
      final header = String.fromCharCodes(pdfBytes.sublist(0, 5));
      expect(header, '%PDF-');
    });

    testWidgets('capturePngBytes rasterizes mounted RepaintBoundary into PNG', (tester) async {
      final boundaryKey = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: Container(
                  width: 120,
                  height: 80,
                  color: Colors.white,
                  alignment: Alignment.center,
                  child: const Text('INVOICE'),
                ),
              ),
            ),
          ),
        ),
      );

      final futureBytes = tester.runAsync(() async {
        // Trigger frame completion and capture image via RepaintBoundary.
        return service.capturePngBytes(boundaryKey, pixelRatio: 1.5);
      });
      await tester.pump();
      final pngBytes = await futureBytes;

      expect(pngBytes, isNotNull);
      expect(pngBytes!.length, greaterThan(8));
      // PNG magic bytes: 89 50 4E 47 0D 0A 1A 0A
      expect(pngBytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    });
  });
}
