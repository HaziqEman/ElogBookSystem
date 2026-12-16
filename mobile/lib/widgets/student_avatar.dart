import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../data/mobile_api.dart';
import '../services/chat_media_cache.dart';

/// Displays a student's circular profile photo (cached via [ChatMediaCache]),
/// falling back cleanly to their initial monogram when no photo is set.
class StudentAvatar extends StatefulWidget {
  const StudentAvatar({
    required this.initial,
    this.photoUrl,
    this.api,
    this.size = 36,
    this.backgroundColor = const Color(0xFF0058BC),
    this.textColor = Colors.white,
    this.fontSize = 14,
    this.fontFamily,
    this.border,
    super.key,
  });

  final String initial;
  final String? photoUrl;
  final MobileApi? api;
  final double size;
  final Color backgroundColor;
  final Color textColor;
  final double fontSize;
  final String? fontFamily;
  final BoxBorder? border;

  @override
  State<StudentAvatar> createState() => _StudentAvatarState();
}

class _StudentAvatarState extends State<StudentAvatar> {
  Uint8List? _bytes;
  String? _resolvedUrl;
  bool _loadFailed = false;

  String? _resolveUrl() {
    final trimmed = (widget.photoUrl ?? '').trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final api = widget.api;
    if (api == null) return trimmed;
    final base = Uri.tryParse(api.serverUrl);
    return base == null ? trimmed : base.resolve(trimmed).toString();
  }

  @override
  void initState() {
    super.initState();
    _syncImage();
  }

  @override
  void didUpdateWidget(covariant StudentAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.photoUrl != widget.photoUrl ||
        oldWidget.api?.serverUrl != widget.api?.serverUrl) {
      _syncImage();
    }
  }

  void _syncImage() {
    final url = _resolveUrl();
    _resolvedUrl = url;
    _loadFailed = false;

    if (url == null) {
      _bytes = null;
      return;
    }

    final cached = ChatMediaCache.peek(url);
    if (cached != null) {
      _bytes = cached;
      return;
    }

    _bytes = null;
    final api = widget.api;
    if (api == null) return;

    ChatMediaCache.getOrFetch(url, api.attachmentBytes).then((bytes) {
      if (!mounted || _resolvedUrl != url) return;
      setState(() {
        _bytes = bytes;
        _loadFailed = bytes == null || bytes.isEmpty;
      });
    });
  }

  Widget _fallback() {
    return Center(
      child: Text(
        widget.initial,
        style: TextStyle(
          fontFamily: widget.fontFamily,
          color: widget.textColor,
          fontSize: widget.fontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final url = _resolvedUrl;
    Widget content;

    if (_bytes != null && _bytes!.isNotEmpty) {
      content = Image.memory(
        _bytes!,
        key: const Key('student-avatar-image'),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else if (widget.api == null &&
        !_loadFailed &&
        url != null &&
        (url.startsWith('http://') || url.startsWith('https://'))) {
      content = Image.network(
        url,
        key: const Key('student-avatar-image'),
        width: double.infinity,
        height: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallback(),
      );
    } else {
      content = _fallback();
    }

    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        color: widget.backgroundColor,
        shape: BoxShape.circle,
        border: widget.border,
      ),
      clipBehavior: Clip.antiAlias,
      child: ClipOval(child: content),
    );
  }
}
