import 'package:flutter/foundation.dart';

import 'pdf_exporter_stub.dart'
    if (dart.library.js_interop) 'pdf_exporter_web.dart'
    if (dart.library.io) 'pdf_exporter_io.dart'
    as impl;

@visibleForTesting
Future<void> Function(Uint8List bytes, String filename)? pdfExporterOverride;

/// Shares or downloads any file across mobile (iOS/Android) and web targets.
Future<void> shareOrDownloadFile(
  Uint8List bytes,
  String filename, {
  String? mimeType,
}) {
  final override = pdfExporterOverride;
  if (override != null) return override(bytes, filename);
  return impl.shareOrDownloadFileImpl(
    bytes,
    filename,
    mimeType: mimeType ?? 'application/octet-stream',
  );
}

/// Shares or downloads a generated PDF document across mobile and web targets.
Future<void> shareOrDownloadPdf(Uint8List bytes, String filename) =>
    shareOrDownloadFile(bytes, filename, mimeType: 'application/pdf');
