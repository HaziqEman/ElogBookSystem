import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:xml/xml.dart';

import '../services/chat_media_cache.dart';
import '../services/pdf_exporter.dart';
import 'app_feedback_snackbar.dart';
import 'chat_pdf_pane.dart';

const _blue = Color(0xFF0058BC);

/// A single photo or document staged for WhatsApp-style preview & sending.
class StagedChatMedia {
  StagedChatMedia({
    required this.name,
    required this.bytes,
    required this.isImage,
    this.caption = '',
  });

  final String name;
  final Uint8List bytes;
  final bool isImage;
  String caption;

  int get sizeBytes => bytes.length;
}

/// Filter result keeping files under [ChatMediaPicker.maxBytes].
class ChatMediaPickResult {
  const ChatMediaPickResult({
    required this.accepted,
    this.skippedOversized = const [],
  });

  final List<StagedChatMedia> accepted;
  final List<String> skippedOversized;
}

/// Cross-platform (iOS + Android) media picker for chat photos, camera & docs.
class ChatMediaPicker {
  const ChatMediaPicker();

  static const int maxBytes = 10 * 1024 * 1024;
  static const List<String> allowedDocumentExtensions = [
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'txt',
    'csv',
    'jpg',
    'jpeg',
    'png',
    'gif',
    'webp',
  ];

  @visibleForTesting
  static ChatMediaPicker? testOverride;

  /// Returns [testOverride] when set in tests, otherwise the live picker.
  static ChatMediaPicker resolve() => testOverride ?? const ChatMediaPicker();

  static bool isImageFilename(String name) {
    final lower = name.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.gif') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif');
  }

  static ChatMediaPickResult filterMaxSize(List<StagedChatMedia> items) {
    final accepted = <StagedChatMedia>[];
    final skipped = <String>[];
    for (final item in items) {
      if (item.sizeBytes > maxBytes) {
        skipped.add(item.name);
      } else {
        accepted.add(item);
      }
    }
    return ChatMediaPickResult(accepted: accepted, skippedOversized: skipped);
  }

  /// Opens native multi-photo picker (PHPicker on iOS, Photo Picker on Android).
  Future<List<StagedChatMedia>> pickMultiPhotos() async {
    final files = await ImagePicker().pickMultiImage(imageQuality: 85);
    final items = <StagedChatMedia>[];
    for (final file in files) {
      final bytes = await file.readAsBytes();
      items.add(StagedChatMedia(name: file.name, bytes: bytes, isImage: true));
    }
    return items;
  }

  /// Opens native camera to capture a photo on iOS or Android.
  Future<StagedChatMedia?> capturePhoto() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return StagedChatMedia(name: file.name, bytes: bytes, isImage: true);
  }

  /// Opens native document/file picker supporting single or multiple files.
  Future<List<StagedChatMedia>> pickDocuments() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedDocumentExtensions,
    );
    final items = <StagedChatMedia>[];
    for (final file in files) {
      final bytes = await file.xFile.readAsBytes();
      items.add(
        StagedChatMedia(
          name: file.name,
          bytes: bytes,
          isImage: isImageFilename(file.name),
        ),
      );
    }
    return items;
  }
}

/// Full-screen WhatsApp-style editor/preview for 1+ staged photos or documents.
class WhatsAppMediaPreviewScreen extends StatefulWidget {
  const WhatsAppMediaPreviewScreen({
    required this.initialItems,
    required this.recipientName,
    required this.picker,
    super.key,
  });

  final List<StagedChatMedia> initialItems;
  final String recipientName;
  final ChatMediaPicker picker;

  @override
  State<WhatsAppMediaPreviewScreen> createState() =>
      _WhatsAppMediaPreviewScreenState();
}

class _WhatsAppMediaPreviewScreenState
    extends State<WhatsAppMediaPreviewScreen> {
  late final List<StagedChatMedia> _items;
  late final PageController _pageController;
  late final TextEditingController _captionController;
  int _currentIndex = 0;
  bool _pickingMore = false;
  bool _syncingPage = false;

  @override
  void initState() {
    super.initState();
    _items = List<StagedChatMedia>.from(widget.initialItems);
    _pageController = PageController();
    _captionController = TextEditingController(
      text: _items.isNotEmpty ? _items.first.caption : '',
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _captionController.dispose();
    super.dispose();
  }

  void _syncCaptionToCurrentItem() {
    if (_currentIndex >= 0 && _currentIndex < _items.length) {
      _items[_currentIndex].caption = _captionController.text;
    }
  }

  void _onPageChanged(int index) {
    if (_syncingPage) return;
    _syncCaptionToCurrentItem();
    setState(() {
      _currentIndex = index;
      _captionController.text = _items[index].caption;
      _captionController.selection = TextSelection.collapsed(
        offset: _captionController.text.length,
      );
    });
  }

  void _jumpToPage(int index) {
    if (index < 0 || index >= _items.length) return;
    _syncCaptionToCurrentItem();
    setState(() {
      _currentIndex = index;
      _captionController.text = _items[index].caption;
      _captionController.selection = TextSelection.collapsed(
        offset: _captionController.text.length,
      );
    });
    if (_pageController.hasClients) {
      _syncingPage = true;
      _pageController.jumpToPage(index);
      _syncingPage = false;
    }
  }

  void _removeAt(int index) {
    if (_items.length <= 1) {
      Navigator.pop(context);
      return;
    }
    _syncCaptionToCurrentItem();
    HapticFeedback.selectionClick();
    final nextIndex = math.min(index, _items.length - 2);
    setState(() {
      _items.removeAt(index);
      _currentIndex = nextIndex;
      _captionController.text = _items[nextIndex].caption;
      _captionController.selection = TextSelection.collapsed(
        offset: _captionController.text.length,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _syncingPage = true;
        _pageController.jumpToPage(_currentIndex);
        _syncingPage = false;
      }
    });
  }

  void _appendItems(List<StagedChatMedia> raw) {
    if (raw.isEmpty) return;
    final filtered = ChatMediaPicker.filterMaxSize(raw);
    if (filtered.skippedOversized.isNotEmpty && mounted) {
      final firstSkipped = filtered.skippedOversized.first;
      showAppFeedbackSnackBar(
        context,
        message: '$firstSkipped is larger than 10 MB.',
        tone: AppFeedbackTone.warning,
      );
    }
    if (filtered.accepted.isEmpty || !mounted) return;

    _syncCaptionToCurrentItem();
    final targetIndex = _items.length;
    setState(() {
      _items.addAll(filtered.accepted);
      _currentIndex = targetIndex;
      _captionController.text = _items[targetIndex].caption;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _syncingPage = true;
        _pageController.jumpToPage(targetIndex);
        _syncingPage = false;
      }
    });
  }

  Future<void> _addMorePhotos() async {
    if (_pickingMore) return;
    setState(() => _pickingMore = true);
    try {
      final picked = await widget.picker.pickMultiPhotos();
      if (!mounted) return;
      _appendItems(picked);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'Could not pick photos.'),
        tone: AppFeedbackTone.error,
      );
    } finally {
      if (mounted) setState(() => _pickingMore = false);
    }
  }

  Future<void> _captureMorePhoto() async {
    if (_pickingMore) return;
    setState(() => _pickingMore = true);
    try {
      final captured = await widget.picker.capturePhoto();
      if (!mounted) return;
      if (captured != null) {
        _appendItems([captured]);
      }
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'Could not open camera.'),
        tone: AppFeedbackTone.error,
      );
    } finally {
      if (mounted) setState(() => _pickingMore = false);
    }
  }

  Future<void> _addMoreDocuments() async {
    if (_pickingMore) return;
    setState(() => _pickingMore = true);
    try {
      final picked = await widget.picker.pickDocuments();
      if (!mounted) return;
      _appendItems(picked);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'Could not select files.'),
        tone: AppFeedbackTone.error,
      );
    } finally {
      if (mounted) setState(() => _pickingMore = false);
    }
  }

  void _openAddMoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Material(
          key: const Key('media-preview-add-sheet'),
          color: const Color(0xFF1C1F23),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  key: const Key('media-preview-more-photos'),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF0A66C2),
                    foregroundColor: Colors.white,
                    child: Icon(Icons.photo_library_rounded),
                  ),
                  title: const Text(
                    'Add more photos',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Select multiple images from library',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _addMorePhotos();
                  },
                ),
                ListTile(
                  key: const Key('media-preview-more-camera'),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF2F353B),
                    foregroundColor: Colors.white,
                    child: Icon(Icons.photo_camera_rounded),
                  ),
                  title: const Text(
                    'Take another photo',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Capture a new picture and add to batch',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _captureMorePhoto();
                  },
                ),
                ListTile(
                  key: const Key('media-preview-more-files'),
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF1D6F72),
                    foregroundColor: Colors.white,
                    child: Icon(Icons.description_rounded),
                  ),
                  title: const Text(
                    'Add more documents',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'PDF, Word, Excel, or presentation',
                    style: TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _addMoreDocuments();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _sendAll() {
    _syncCaptionToCurrentItem();
    HapticFeedback.lightImpact();
    Navigator.pop(context, List<StagedChatMedia>.from(_items));
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('whatsapp-media-preview'),
        backgroundColor: Colors.black,
        resizeToAvoidBottomInset: true,
        body: Column(
          children: [
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    _PreviewCircleButton(
                      key: const Key('media-preview-close'),
                      icon: Icons.close_rounded,
                      tooltip: 'Cancel',
                      onTap: () => Navigator.pop(context),
                    ),
                    const Spacer(),
                    if (_items.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_currentIndex + 1} / ${_items.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    const Spacer(),
                    _PreviewCircleButton(
                      key: const Key('media-preview-add-camera'),
                      icon: Icons.photo_camera_outlined,
                      tooltip: 'Take another photo',
                      onTap: _captureMorePhoto,
                    ),
                    const SizedBox(width: 8),
                    _PreviewCircleButton(
                      key: const Key('media-preview-delete-current'),
                      icon: Icons.delete_outline_rounded,
                      tooltip: 'Remove item',
                      onTap: () => _removeAt(_currentIndex),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _items.length,
                  onPageChanged: _onPageChanged,
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    if (item.isImage) {
                      return InteractiveViewer(
                        minScale: 1,
                        maxScale: 4,
                        child: Center(
                          child: Image.memory(item.bytes, fit: BoxFit.contain),
                        ),
                      );
                    }
                    final ext = item.name.contains('.')
                        ? item.name.split('.').last.toUpperCase()
                        : 'FILE';
                    return Center(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: 28),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1B1F24),
                          borderRadius: BorderRadius.circular(22),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 64,
                              height: 64,
                              decoration: BoxDecoration(
                                color: _blue.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                ext,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              item.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _formatSize(item.sizeBytes),
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            SizedBox(
              height: 66,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final item = _items[index];
                  final selected = index == _currentIndex;
                  return GestureDetector(
                    key: Key('media-preview-thumb-$index'),
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (index == _currentIndex) {
                        _removeAt(index);
                      } else {
                        _jumpToPage(index);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected ? Colors.white : Colors.white24,
                          width: selected ? 2 : 1,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (item.isImage)
                              Image.memory(item.bytes, fit: BoxFit.cover)
                            else
                              Container(
                                color: const Color(0xFF23282E),
                                child: const Icon(
                                  Icons.insert_drive_file_outlined,
                                  color: Colors.white70,
                                  size: 22,
                                ),
                              ),
                            if (selected)
                              Container(
                                color: Colors.black.withValues(alpha: 0.44),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 4, 12, 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F2428),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('media-preview-add-more'),
                      tooltip: 'Add media',
                      onPressed: _pickingMore ? null : _openAddMoreSheet,
                      icon: const Icon(
                        Icons.add_photo_alternate_outlined,
                        color: Colors.white,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: const Key('media-preview-caption'),
                        controller: _captionController,
                        cursorColor: Colors.white,
                        onChanged: (value) {
                          _items[_currentIndex].caption = value;
                        },
                        maxLines: 3,
                        minLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Add a caption',
                          hintStyle: TextStyle(
                            color: Colors.white54,
                            fontSize: 15,
                          ),
                          filled: false,
                          fillColor: Colors.transparent,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          disabledBorder: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1F2428),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        widget.recipientName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Material(
                          color: _blue,
                          shape: const CircleBorder(),
                          child: InkWell(
                            key: const Key('media-preview-send'),
                            onTap: _sendAll,
                            customBorder: const CircleBorder(),
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                        if (_items.length > 1)
                          Positioned(
                            right: -2,
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${_items.length}',
                                style: const TextStyle(
                                  color: _blue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PreviewCircleButton extends StatelessWidget {
  const _PreviewCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    ),
  );
}

/// Full-screen photo viewer opened when tapping an image or collage in chat.
class ChatPhotoLightbox extends StatefulWidget {
  const ChatPhotoLightbox({
    required this.photos,
    this.initialIndex = 0,
    this.fetchBytes,
    super.key,
  });

  final List<
    ({
      Uint8List? bytes,
      String? url,
      String name,
      String caption,
      String time,
      String sender,
    })
  >
  photos;
  final int initialIndex;
  final Future<Uint8List> Function(String url)? fetchBytes;

  @override
  State<ChatPhotoLightbox> createState() => _ChatPhotoLightboxState();
}

class _ChatPhotoLightboxState extends State<ChatPhotoLightbox> {
  late final PageController _controller;
  late int _index;
  bool _sharing = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, math.max(0, widget.photos.length - 1));
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _shareCurrent() async {
    if (_sharing) return;
    final photo = widget.photos[_index];
    setState(() => _sharing = true);
    try {
      var data = photo.bytes ?? ChatMediaCache.peek(photo.url);
      if (data == null &&
          photo.url != null &&
          photo.url!.isNotEmpty &&
          widget.fetchBytes != null) {
        data = await ChatMediaCache.getOrFetch(photo.url, widget.fetchBytes!);
      }
      if (data == null) {
        if (!mounted) return;
        showAppFeedbackSnackBar(
          context,
          message: 'Photo data is not available to share yet.',
          tone: AppFeedbackTone.info,
        );
        return;
      }
      await shareOrDownloadFile(data, photo.name, mimeType: 'image/png');
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'Could not share photo.'),
        tone: AppFeedbackTone.error,
      );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.photos[_index];
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('chat-photo-lightbox'),
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.photos.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final photo = widget.photos[i];
                final Widget image;
                if (photo.bytes != null) {
                  image = Image.memory(
                    photo.bytes!,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                  );
                } else if (widget.fetchBytes != null &&
                    (photo.url ?? '').isNotEmpty) {
                  image = _CachedLightboxImage(
                    url: photo.url!,
                    fetchBytes: widget.fetchBytes!,
                  );
                } else {
                  image = Image.network(
                    photo.url ?? '',
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.broken_image_outlined,
                      color: Colors.white54,
                      size: 48,
                    ),
                  );
                }
                return InteractiveViewer(
                  minScale: 1,
                  maxScale: 4,
                  child: Center(child: image),
                );
              },
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Row(
                    children: [
                      _PreviewCircleButton(
                        key: const Key('lightbox-close'),
                        icon: Icons.close_rounded,
                        tooltip: 'Close',
                        onTap: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              active.sender,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (active.time.isNotEmpty)
                              Text(
                                active.time,
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (widget.photos.length > 1) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${_index + 1} / ${widget.photos.length}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      _PreviewCircleButton(
                        key: const Key('lightbox-share'),
                        icon: Icons.ios_share_rounded,
                        tooltip: 'Share or save',
                        onTap: _shareCurrent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (active.caption.trim().isNotEmpty)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    color: Colors.black.withValues(alpha: 0.65),
                    child: Text(
                      active.caption,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 14),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Full-screen document viewer opened when tapping any file card in chat.
class ChatDocumentViewer extends StatefulWidget {
  const ChatDocumentViewer({
    required this.name,
    this.url,
    this.mime,
    this.initialBytes,
    this.fetchBytes,
    super.key,
  });

  final String name;
  final String? url;
  final String? mime;
  final Uint8List? initialBytes;
  final Future<Uint8List> Function(String url)? fetchBytes;

  @override
  State<ChatDocumentViewer> createState() => _ChatDocumentViewerState();
}

class _ChatDocumentViewerState extends State<ChatDocumentViewer> {
  late Future<Uint8List> _bytesFuture;

  @override
  void initState() {
    super.initState();
    _bytesFuture = _loadBytes();
  }

  Future<Uint8List> _loadBytes() async {
    if (widget.initialBytes != null) return widget.initialBytes!;
    final url = widget.url ?? '';
    if (url.isNotEmpty && widget.fetchBytes != null) {
      return widget.fetchBytes!(url);
    }
    throw StateError('Document content is unavailable.');
  }

  Future<void> _share(Uint8List bytes) async {
    try {
      await shareOrDownloadFile(
        bytes,
        widget.name,
        mimeType: widget.mime ?? 'application/octet-stream',
      );
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'Could not open file.'),
        tone: AppFeedbackTone.error,
      );
    }
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildPreview(Uint8List bytes) {
    final lower = widget.name.toLowerCase();
    final mime = (widget.mime ?? '').toLowerCase();

    if (ChatMediaPicker.isImageFilename(lower) || mime.startsWith('image/')) {
      return InteractiveViewer(
        minScale: 0.5,
        maxScale: 5,
        child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
      );
    }

    if (lower.endsWith('.pdf') || mime == 'application/pdf') {
      return buildChatPdfPane(bytes, widget.name, () => _share(bytes));
    }

    if (lower.endsWith('.docx')) {
      try {
        final archive = ZipDecoder().decodeBytes(bytes);
        final documentFile = archive.findFile('word/document.xml');
        if (documentFile != null) {
          final document = XmlDocument.parse(utf8.decode(documentFile.content));
          final text = document
              .findAllElements('w:p')
              .map(
                (p) => p.findAllElements('w:t').map((t) => t.innerText).join(),
              )
              .where((line) => line.trim().isNotEmpty)
              .join('\n\n');
          if (text.isNotEmpty) {
            return SelectionArea(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(text, style: const TextStyle(fontSize: 15, height: 1.6)),
                ],
              ),
            );
          }
        }
      } catch (_) {}
    }

    if (lower.endsWith('.txt') ||
        lower.endsWith('.csv') ||
        mime.startsWith('text/')) {
      final decoded = utf8.decode(bytes, allowMalformed: true);
      return SelectionArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Text(
            decoded.trim().isEmpty ? '(Empty file)' : decoded,
            style: const TextStyle(fontSize: 14.5, height: 1.55),
          ),
        ),
      );
    }

    final ext = widget.name.contains('.')
        ? widget.name.split('.').last.toUpperCase()
        : 'FILE';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: _blue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(20),
              ),
              alignment: Alignment.center,
              child: Text(
                ext,
                style: const TextStyle(
                  color: _blue,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              _formatSize(bytes.length),
              style: const TextStyle(color: Color(0xFF636366), fontSize: 13),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: () => _share(bytes),
              icon: const Icon(Icons.open_in_new_rounded),
              label: const Text('Open / Share file'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('chat-document-viewer'),
      appBar: AppBar(
        title: Text(widget.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          FutureBuilder<Uint8List>(
            future: _bytesFuture,
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox.shrink();
              return IconButton(
                key: const Key('chat-document-share'),
                tooltip: 'Open or share',
                onPressed: () => _share(snapshot.data!),
                icon: const Icon(Icons.ios_share_rounded),
              );
            },
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _bytesFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      size: 42,
                      color: Color(0xFF636366),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Could not open ${widget.name}: ${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _buildPreview(snapshot.data!);
        },
      ),
    );
  }
}

class _CachedLightboxImage extends StatefulWidget {
  const _CachedLightboxImage({
    required this.url,
    required this.fetchBytes,
  });

  final String url;
  final Future<Uint8List> Function(String url) fetchBytes;

  @override
  State<_CachedLightboxImage> createState() => _CachedLightboxImageState();
}

class _CachedLightboxImageState extends State<_CachedLightboxImage> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _CachedLightboxImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _load();
  }

  void _load() {
    final mem = ChatMediaCache.peek(widget.url);
    if (mem != null) {
      _bytes = mem;
      _failed = false;
      return;
    }
    _bytes = null;
    _failed = false;
    final target = widget.url;
    ChatMediaCache.getOrFetch(target, widget.fetchBytes).then((data) {
      if (!mounted || widget.url != target) return;
      setState(() {
        if (data != null && data.isNotEmpty) {
          _bytes = data;
          _failed = false;
        } else {
          _failed = true;
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_bytes != null) {
      return Image.memory(_bytes!, fit: BoxFit.contain, gaplessPlayback: true);
    }
    if (_failed) {
      return const Icon(
        Icons.broken_image_outlined,
        color: Colors.white54,
        size: 48,
      );
    }
    return const SizedBox(
      width: 36,
      height: 36,
      child: CircularProgressIndicator(color: Colors.white70, strokeWidth: 2.5),
    );
  }
}
