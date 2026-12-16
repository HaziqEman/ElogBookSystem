import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';

import 'data/mobile_api.dart';
import 'models/logbook_entry.dart';
import 'widgets/app_feedback_snackbar.dart';

class LogbookAttachmentViewer extends StatefulWidget {
  const LogbookAttachmentViewer({
    required this.api,
    required this.attachment,
    super.key,
  });

  final MobileApi api;
  final LogbookAttachment attachment;

  @override
  State<LogbookAttachmentViewer> createState() =>
      _LogbookAttachmentViewerState();
}

class _LogbookAttachmentViewerState extends State<LogbookAttachmentViewer> {
  late Future<Uint8List> _attachment;
  late final Future<String> _pdfPath = _attachment.then(_savePdf);

  @override
  void initState() {
    super.initState();
    _attachment = widget.api.attachmentBytes(widget.attachment.url);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.attachment.name)),
      body: FutureBuilder<Uint8List>(
        future: _attachment,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _AttachmentMessage(
              message: 'Could not open this attachment: ${snapshot.error}',
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final bytes = snapshot.data!;
          return switch (widget.attachment.kind) {
            'image' => InteractiveViewer(
              minScale: 0.5,
              maxScale: 5,
              child: Center(
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const _AttachmentMessage(
                    message:
                        'This image format cannot be previewed on this device.',
                  ),
                ),
              ),
            ),
            'pdf' => _pdfViewer(),
            'doc' when widget.attachment.name.toLowerCase().endsWith('.docx') =>
              _docxPreview(bytes),
            'doc' => const _AttachmentMessage(
              message: 'Preview is not available for legacy .doc files. Save the document as .docx or PDF to preview it here.',
            ),
            _ => const _AttachmentMessage(
              message: 'Preview is not available for this file type.',
            ),
          };
        },
      ),
    );
  }

  Widget _pdfViewer() => FutureBuilder<String>(
    future: _pdfPath,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return _AttachmentMessage(
          message: 'Could not prepare this PDF: ${snapshot.error}',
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

  Future<String> _savePdf(Uint8List bytes) async {
    final directory = await getTemporaryDirectory();
    final safeName = widget.attachment.name.replaceAll(
      RegExp(r'[^A-Za-z0-9._-]'),
      '_',
    );
    final path =
        '${directory.path}${Platform.pathSeparator}'
        '${widget.attachment.id}_$safeName';
    await File(path).writeAsBytes(bytes, flush: true);
    return path;
  }

  Widget _docxPreview(Uint8List bytes) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes);
      final documentFile = archive.findFile('word/document.xml');
      if (documentFile == null) {
        return const _AttachmentMessage(
          message: 'This Word document does not contain readable text.',
        );
      }
      final document = XmlDocument.parse(utf8.decode(documentFile.content));
      final paragraphs = document
          .findAllElements('w:p')
          .map((paragraph) {
            return paragraph
                .findAllElements('w:t')
                .map((text) => text.innerText)
                .join();
          })
          .where((text) => text.trim().isNotEmpty);
      final text = paragraphs.join('\n\n');
      if (text.isEmpty) {
        return const _AttachmentMessage(
          message: 'This Word document does not contain readable text.',
        );
      }
      return SelectionArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(text, style: const TextStyle(fontSize: 15, height: 1.6)),
          ],
        ),
      );
    } on FormatException catch (_) {
      return const _AttachmentMessage(
        message: 'Could not read this Word document.',
      );
    } catch (error) {
      return _AttachmentMessage(
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not read this Word document.',
        ),
      );
    }
  }
}

class _AttachmentMessage extends StatelessWidget {
  const _AttachmentMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );
}
