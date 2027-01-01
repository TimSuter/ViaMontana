import 'dart:typed_data';

Future<void> saveDownloadedFile({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
}) async {
  throw UnsupportedError(
    'Direct file downloads are currently supported on Flutter Web.',
  );
}
