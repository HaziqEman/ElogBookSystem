import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'chat_pdf_pane_stub.dart'
    if (dart.library.io) 'chat_pdf_pane_io.dart'
    as impl;

/// Builds an inline PDF viewer on mobile/IO or a download/open pane on web.
Widget buildChatPdfPane(
  Uint8List bytes,
  String filename,
  VoidCallback onShare,
) => impl.buildChatPdfPaneImpl(bytes, filename, onShare);
