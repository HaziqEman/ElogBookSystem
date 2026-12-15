import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

Future<void> shareOrDownloadFileImpl(
  Uint8List bytes,
  String filename, {
  String mimeType = 'application/octet-stream',
}) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mimeType, name: filename)],
      subject: filename,
    ),
  );
}
