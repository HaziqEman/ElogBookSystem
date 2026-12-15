import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:path_provider/path_provider.dart';

Widget buildChatPdfPaneImpl(
  Uint8List bytes,
  String filename,
  VoidCallback onShare,
) => _IoPdfPane(bytes: bytes, filename: filename, onShare: onShare);

class _IoPdfPane extends StatefulWidget {
  const _IoPdfPane({
    required this.bytes,
    required this.filename,
    required this.onShare,
  });

  final Uint8List bytes;
  final String filename;
  final VoidCallback onShare;

  @override
  State<_IoPdfPane> createState() => _IoPdfPaneState();
}

class _IoPdfPaneState extends State<_IoPdfPane> {
  late final Future<String> _filePath = _writeTempPdf();

  Future<String> _writeTempPdf() async {
    final dir = await getTemporaryDirectory();
    final safeName = widget.filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final file = File(
      '${dir.path}${Platform.pathSeparator}chat_${DateTime.now().microsecondsSinceEpoch}_$safeName',
    );
    await file.writeAsBytes(widget.bytes, flush: true);
    return file.path;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: _filePath,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Could not preview PDF: ${snapshot.error}'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: widget.onShare,
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Open / Share PDF'),
                  ),
                ],
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return PDFView(
          filePath: snapshot.data!,
          enableSwipe: true,
          autoSpacing: true,
          pageFling: true,
        );
      },
    );
  }
}
