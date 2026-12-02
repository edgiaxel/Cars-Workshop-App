import 'dart:typed_data';

Future<String> saveAndShareInvoiceBytes({
  required Uint8List bytes,
  required String fileName,
  required String mimeType,
}) {
  throw UnsupportedError('Invoice download is not supported on this platform.');
}
