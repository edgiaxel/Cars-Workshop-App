import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'invoice_downloader_stub.dart'
    if (dart.library.js_interop) 'invoice_downloader_web.dart'
    if (dart.library.io) 'invoice_downloader_io.dart';

/// Service for capturing printable invoice sheets into PNG/JPG images and A4 print PDFs.
class InvoiceExportService {
  const InvoiceExportService();

  /// Waits for the current frame to finish painting and captures the [RepaintBoundary]
  /// referenced by [boundaryKey] into PNG bytes at [pixelRatio].
  Future<Uint8List> capturePngBytes(
    GlobalKey boundaryKey, {
    double pixelRatio = 2.5,
  }) async {
    await WidgetsBinding.instance.endOfFrame;

    final context = boundaryKey.currentContext;
    if (context == null || !context.mounted) {
      throw StateError('Invoice preview boundary is not currently mounted.');
    }

    final renderObject = context.findRenderObject();
    if (renderObject is! RenderRepaintBoundary) {
      throw StateError('Expected RenderRepaintBoundary for invoice capture.');
    }

    final ui.Image image = await renderObject.toImage(pixelRatio: pixelRatio);
    try {
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode rendered invoice to PNG bytes.');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }

  /// Decodes PNG bytes and composites onto an opaque white background before
  /// encoding to JPEG at the specified [quality] (default 92).
  Uint8List convertPngToJpgBytes(
    Uint8List pngBytes, {
    int quality = 92,
  }) {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) {
      throw const FormatException('Unable to decode PNG invoice bytes.');
    }

    final whiteCanvas = img.Image(
      width: decoded.width,
      height: decoded.height,
    );
    img.fill(whiteCanvas, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(whiteCanvas, decoded);

    return Uint8List.fromList(img.encodeJpg(whiteCanvas, quality: quality));
  }

  /// Wraps PNG invoice bytes into a centered A4 PDF document for cross-platform printing.
  Future<Uint8List> buildPdfBytes(Uint8List pngBytes) async {
    final document = pw.Document();
    final pdfImage = pw.MemoryImage(pngBytes);

    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(16),
        build: (context) {
          return pw.Center(
            child: pw.Image(pdfImage, fit: pw.BoxFit.contain),
          );
        },
      ),
    );

    return document.save();
  }

  /// Captures the invoice sheet as PNG and triggers Web download or native share/save sheet.
  Future<String> exportPng(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
  }) async {
    final pngBytes = await capturePngBytes(boundaryKey, pixelRatio: pixelRatio);
    final fileName = 'Invoice_${_sanitizeFilePart(invoiceNumber)}.png';
    return saveAndShareInvoiceBytes(
      bytes: pngBytes,
      fileName: fileName,
      mimeType: 'image/png',
    );
  }

  /// Captures the invoice sheet, converts to opaque-white JPG, and triggers download/share.
  Future<String> exportJpg(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
    int quality = 92,
  }) async {
    final pngBytes = await capturePngBytes(boundaryKey, pixelRatio: pixelRatio);
    final jpgBytes = convertPngToJpgBytes(pngBytes, quality: quality);
    final fileName = 'Invoice_${_sanitizeFilePart(invoiceNumber)}.jpg';
    return saveAndShareInvoiceBytes(
      bytes: jpgBytes,
      fileName: fileName,
      mimeType: 'image/jpeg',
    );
  }

  /// Captures the invoice sheet as high-DPI PNG inside an A4 PDF and opens the
  /// native print dialog on both Phone and Web.
  Future<bool> printInvoice(
    GlobalKey boundaryKey,
    String invoiceNumber, {
    double pixelRatio = 2.5,
  }) async {
    final pngBytes = await capturePngBytes(boundaryKey, pixelRatio: pixelRatio);
    final pdfBytes = await buildPdfBytes(pngBytes);
    final jobName = 'Invoice_${_sanitizeFilePart(invoiceNumber)}';

    return Printing.layoutPdf(
      name: jobName,
      format: PdfPageFormat.a4,
      onLayout: (_) async => pdfBytes,
    );
  }

  String _sanitizeFilePart(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.isEmpty ? 'Document' : cleaned;
  }
}

/// Global Riverpod provider for [InvoiceExportService].
final invoiceExportServiceProvider = Provider<InvoiceExportService>((ref) {
  return const InvoiceExportService();
});
