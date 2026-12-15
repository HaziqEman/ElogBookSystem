import 'dart:typed_data';

import 'package:flutter/material.dart';

Widget buildChatPdfPaneImpl(
  Uint8List bytes,
  String filename,
  VoidCallback onShare,
) => Center(
  child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: const Color(0xFFFFE5E5),
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: const Text(
            'PDF',
            style: TextStyle(
              color: Color(0xFFB3261E),
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          filename,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onShare,
          icon: const Icon(Icons.download_rounded),
          label: const Text('Open / Download PDF'),
        ),
      ],
    ),
  ),
);
