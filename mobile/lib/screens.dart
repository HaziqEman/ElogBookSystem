import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart' show XFile;

import 'data/mobile_api.dart';
import 'models/logbook_entry.dart';
import 'models/logbook_plan.dart';
import 'dashboard_skeleton_loader.dart';
import 'services/chat_media_cache.dart';
import 'widgets/app_feedback_snackbar.dart';
import 'widgets/apple_physics.dart';
import 'widgets/student_avatar.dart';
import 'widgets/whatsapp_media_preview.dart';

export 'attendance_screen.dart';
export 'calendar_screen.dart';
export 'dashboard_screen.dart';
export 'logbook_screen.dart';
export 'profile_screen.dart';

const _card = Colors.white;
const _ink = Color(0xFF1C1C1E);
const _mute = Color(0xFF636366);
const _line = Color(0xFFC6C6C8);
const _blue = Color(0xFF0058BC);
const _purple = Color(0xFF4C4ACA);
const _green = Color(0xFF006E28);
const _red = Color(0xFFBA1A1A);

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({
    required this.api,
    required this.studentId,
    this.onNotificationsTap,
    this.onProfileTap,
    this.profileInitial = 'S',
    this.profilePhotoUrl,
    this.unreadCount = 0,
    this.headerCollapsed = false,
    this.activationEpoch = 0,
    this.isActive = true,
    this.onMessagesRead,
    super.key,
  });

  final MobileApi api;
  final int studentId;
  final VoidCallback? onNotificationsTap;
  final VoidCallback? onProfileTap;
  final String profileInitial;
  final String? profilePhotoUrl;
  final int unreadCount;
  final bool headerCollapsed;
  final int activationEpoch;
  final bool isActive;
  final VoidCallback? onMessagesRead;

  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen>
    with WidgetsBindingObserver {
  int _activeContact = 0;
  int? _conversationId;
  String _partnerName = '';
  List<_ChatMessage> _messages = [];
  final _controller = TextEditingController();
  final _messageScrollController = ScrollController();
  final _messageFocusNode = FocusNode();
  String? _replyQuote;
  bool _attachmentTrayOpen = false;
  bool _sendingAttachment = false;
  final ValueNotifier<bool> _showJumpToLatest = ValueNotifier<bool>(false);
  bool _pinnedToBottom = true;
  bool _userDragging = false;
  Timer? _pollTimer;
  bool _polling = false;
  bool _appVisible = true;
  bool _loading = true;
  bool _hasMoreOlder = false;
  bool _loadingOlder = false;
  Object? _error;
  List<_ChatMessage>? _groupedSource;
  Map<String, List<_ChatRenderItem>> _cachedGroupedRenderItems = const {};
  final Map<
    int,
    ({int id, String partnerName, List<_ChatMessage> messages, bool hasMore})
  >
  _conversationCache = {};

  @override
  void dispose() {
    _pollTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _messageFocusNode.removeListener(_onMessageFocusChanged);
    _messageScrollController.removeListener(_onMessageScroll);
    _showJumpToLatest.dispose();
    _controller.dispose();
    _messageFocusNode.dispose();
    _messageScrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _messageFocusNode.addListener(_onMessageFocusChanged);
    _messageScrollController.addListener(_onMessageScroll);
    _loadConversation(0);
    _syncPollTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final visible =
        state != AppLifecycleState.paused &&
        state != AppLifecycleState.hidden &&
        state != AppLifecycleState.detached;
    if (visible != _appVisible) {
      _appVisible = visible;
      _syncPollTimer();
    }
    if (state == AppLifecycleState.resumed && widget.isActive) {
      unawaited(_pollActiveConversation());
    }
  }

  void _syncPollTimer() {
    final shouldPoll = widget.isActive && _appVisible;
    if (!shouldPoll) {
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }
    _pollTimer ??= Timer.periodic(
      const Duration(milliseconds: 1500),
      (_) => unawaited(_pollActiveConversation()),
    );
  }

  void _onMessageFocusChanged() {
    if (_messageFocusNode.hasFocus && _attachmentTrayOpen) {
      setState(() => _attachmentTrayOpen = false);
    }
  }

  void _dismissKeyboard() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (_attachmentTrayOpen && mounted) {
      setState(() => _attachmentTrayOpen = false);
    }
  }

  @override
  void didUpdateWidget(covariant MessagesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      _syncPollTimer();
      if (widget.isActive) {
        unawaited(_pollActiveConversation(forceJumpToBottom: _pinnedToBottom));
      }
    } else if (widget.activationEpoch != oldWidget.activationEpoch &&
        widget.isActive) {
      unawaited(_pollActiveConversation(forceJumpToBottom: _pinnedToBottom));
    }
  }

  Future<void> _loadConversation(int contact) async {
    final cached = _conversationCache[contact];
    _pinnedToBottom = true;
    _showJumpToLatest.value = false;
    _loadingOlder = false;
    if (cached != null) {
      setState(() {
        _activeContact = contact;
        _conversationId = cached.id;
        _partnerName = cached.partnerName;
        _messages = List<_ChatMessage>.from(cached.messages);
        _hasMoreOlder = cached.hasMore;
        _loading = false;
        _error = null;
      });
      _jumpMessagesToBottom();
    } else if (_activeContact != contact || !_loading) {
      setState(() {
        _activeContact = contact;
        _loading = true;
        _hasMoreOlder = false;
        _error = null;
        _conversationId = null;
        _messages = [];
      });
    }

    try {
      final role = contact == 0 ? 'lecturer' : 'supervisor';
      final conversation = await widget.api.conversation(role);
      final id = conversation['conversation_id'] as int;
      final partner = Map<String, dynamic>.from(conversation['partner'] as Map);
      final partnerName = partner['name'] as String? ?? role;
      final serverHasMore = conversation['has_more'] == true;
      final rawServer = (conversation['messages'] as List<dynamic>)
          .map(
            (item) => _messageFromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      final sameCachedConversation = cached != null && cached.id == id;
      final cachedServer = sameCachedConversation
          ? cached.messages.where((m) => !m.pending).toList()
          : const <_ChatMessage>[];
      final mergedServer = _mergeServerMessages(cachedServer, rawServer);
      final preservedOlder =
          mergedServer.length > rawServer.length && sameCachedConversation;
      final hasMore = preservedOlder ? cached.hasMore : serverHasMore;
      final messages = _preserveLocalBytes(
        mergedServer,
        cached?.messages ?? (_activeContact == contact ? _messages : const []),
      );
      final pending = await widget.api.pendingMessages(id);
      var repairedOutbox = false;
      for (final item in pending) {
        final existingId = item['client_message_id'] as String? ?? '';
        if (!_uuidRegex.hasMatch(existingId)) {
          item['client_message_id'] = _generateUuidV4();
          repairedOutbox = true;
        }
      }
      if (repairedOutbox) {
        await widget.api.savePendingMessages(id, pending);
      }
      messages.addAll(
        pending.map(
          (item) => _ChatMessage(
            clientId: item['client_message_id'] as String,
            text: item['message'] as String,
            fromMe: true,
            time: item['time'] as String? ?? '',
            pending: true,
            dateGroup: 'Today',
          ),
        ),
      );

      _conversationCache[contact] = (
        id: id,
        partnerName: partnerName,
        messages: List<_ChatMessage>.from(messages),
        hasMore: hasMore,
      );
      if (!mounted || _activeContact != contact) return;
      setState(() {
        _conversationId = id;
        _partnerName = partnerName;
        _messages = messages;
        _hasMoreOlder = hasMore;
        _loading = false;
        _error = null;
      });
      _jumpMessagesToBottom();

      for (final item in pending) {
        await _deliverPending(id, item);
      }

      try {
        await widget.api.markMessagesRead(id);
        widget.onMessagesRead?.call();
      } catch (error) {
        if (mounted) {
          showAppFeedbackSnackBar(
            context,
            message: friendlyErrorMessage(
              error,
              fallback: 'Could not update read status.',
            ),
            tone: AppFeedbackTone.error,
          );
        }
      }
    } catch (error) {
      if (!mounted || _activeContact != contact) return;
      if (cached == null) {
        setState(() {
          _error = error;
          _loading = false;
        });
      }
    }
  }

  List<_ChatMessage> _preserveLocalBytes(
    List<_ChatMessage> incoming,
    List<_ChatMessage> previous,
  ) {
    if (previous.isEmpty) return incoming;
    final byUrl = <String, _ChatMessage>{};
    final byId = <int, _ChatMessage>{};
    for (final msg in previous) {
      if (msg.localImageBytes == null && msg.localFileBytes == null) continue;
      if (msg.serverId != null) byId[msg.serverId!] = msg;
      final url = (msg.attachmentUrl ?? '').trim();
      if (url.isNotEmpty) byUrl[url] = msg;
    }
    if (byUrl.isEmpty && byId.isEmpty) return incoming;
    return incoming.map((msg) {
      final match =
          (msg.serverId != null ? byId[msg.serverId!] : null) ??
          byUrl[(msg.attachmentUrl ?? '').trim()];
      if (match == null) return msg;
      return msg.copyWith(
        localImageBytes: match.localImageBytes,
        localFileBytes: match.localFileBytes,
      );
    }).toList();
  }

  bool _messagesListChanged(
    List<_ChatMessage> previousServer,
    List<_ChatMessage> nextServer,
  ) {
    if (previousServer.length != nextServer.length) return true;
    for (var i = 0; i < nextServer.length; i++) {
      final a = previousServer[i];
      final b = nextServer[i];
      if (a.serverId != b.serverId ||
          a.text != b.text ||
          a.fromMe != b.fromMe ||
          a.attachmentUrl != b.attachmentUrl) {
        return true;
      }
    }
    return false;
  }

  List<_ChatMessage> _mergeServerMessages(
    List<_ChatMessage> existingServer,
    List<_ChatMessage> latestWindow,
  ) {
    if (existingServer.isEmpty) return latestWindow;
    if (latestWindow.isEmpty) return existingServer;
    int? minLatestId;
    for (final msg in latestWindow) {
      final id = msg.serverId;
      if (id == null) continue;
      if (minLatestId == null || id < minLatestId) minLatestId = id;
    }
    if (minLatestId == null) return latestWindow;
    final olderPrefix = existingServer
        .where((m) => m.serverId != null && m.serverId! < minLatestId!)
        .toList();
    if (olderPrefix.isEmpty) return latestWindow;
    return [...olderPrefix, ...latestWindow];
  }

  Future<void> _loadOlderMessages() async {
    if (_loadingOlder ||
        !_hasMoreOlder ||
        _loading ||
        _conversationId == null) {
      return;
    }
    int? oldestId;
    for (final msg in _messages) {
      if (msg.pending || msg.serverId == null) continue;
      if (oldestId == null || msg.serverId! < oldestId) {
        oldestId = msg.serverId;
      }
    }
    if (oldestId == null) return;

    final contact = _activeContact;
    final conversationId = _conversationId;
    final role = contact == 0 ? 'lecturer' : 'supervisor';
    setState(() => _loadingOlder = true);
    try {
      final response = await widget.api.conversation(role, before: oldestId);
      if (!mounted ||
          _activeContact != contact ||
          _conversationId != conversationId) {
        return;
      }
      final olderRaw = (response['messages'] as List<dynamic>)
          .map(
            (item) => _messageFromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      final hasMore = response['has_more'] == true;
      final existingIds = _messages
          .map((m) => m.serverId)
          .whereType<int>()
          .toSet();
      final uniqueOlder = olderRaw
          .where((m) => m.serverId == null || !existingIds.contains(m.serverId))
          .toList();

      final updatedMessages = [...uniqueOlder, ..._messages];
      _conversationCache[contact] = (
        id: conversationId!,
        partnerName: _partnerName,
        messages: List<_ChatMessage>.from(updatedMessages),
        hasMore: hasMore,
      );
      setState(() {
        _messages = updatedMessages;
        _hasMoreOlder = hasMore;
        _loadingOlder = false;
      });
    } catch (_) {
      if (mounted && _activeContact == contact) {
        setState(() => _loadingOlder = false);
      }
    }
  }

  Future<void> _pollActiveConversation({bool forceJumpToBottom = false}) async {
    if (!mounted ||
        !widget.isActive ||
        !_appVisible ||
        _loading ||
        _polling ||
        _sendingAttachment) {
      return;
    }
    _polling = true;
    final contact = _activeContact;
    final role = contact == 0 ? 'lecturer' : 'supervisor';
    try {
      final conversation = await widget.api.conversation(role);
      if (!mounted || _activeContact != contact) return;
      final id = conversation['conversation_id'] as int;
      final partner = Map<String, dynamic>.from(conversation['partner'] as Map);
      final partnerName = partner['name'] as String? ?? role;
      final serverHasMore = conversation['has_more'] == true;
      final rawServer = (conversation['messages'] as List<dynamic>)
          .map(
            (item) => _messageFromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      final previousServer = _messages.where((m) => !m.pending).toList();
      final mergedServer = id == _conversationId
          ? _mergeServerMessages(previousServer, rawServer)
          : rawServer;
      final nextServer = _preserveLocalBytes(mergedServer, _messages);
      final changed =
          id != _conversationId ||
          _messagesListChanged(previousServer, nextServer);
      final prevIncomingCount = previousServer.where((m) => !m.fromMe).length;
      final nextIncomingCount = nextServer.where((m) => !m.fromMe).length;
      final hasNewIncoming =
          nextIncomingCount > prevIncomingCount || id != _conversationId;
      final nextHasMore =
          id == _conversationId && mergedServer.length > rawServer.length
          ? _hasMoreOlder
          : serverHasMore;

      if (changed) {
        final pendingMsgs = _messages.where((m) => m.pending).toList();
        final merged = [...nextServer, ...pendingMsgs];
        _conversationCache[contact] = (
          id: id,
          partnerName: partnerName,
          messages: List<_ChatMessage>.from(merged),
          hasMore: nextHasMore,
        );
        setState(() {
          _conversationId = id;
          _partnerName = partnerName;
          _messages = merged;
          _hasMoreOlder = nextHasMore;
        });
        if (forceJumpToBottom) {
          _jumpMessagesToBottom();
        } else if (_pinnedToBottom && !_userDragging) {
          _scrollMessagesToBottom();
        }
      } else if (forceJumpToBottom) {
        _jumpMessagesToBottom();
      }

      if (hasNewIncoming) {
        try {
          await widget.api.markMessagesRead(id);
          widget.onMessagesRead?.call();
        } catch (_) {}
      }
    } catch (_) {
      // Background sync retries silently on the next tick.
    } finally {
      _polling = false;
    }
  }

  _ChatMessage _messageFromJson(JsonMap json) {
    final isStudent = (json['sender_type'] as String? ?? '').endsWith(
      r'\Student',
    );
    final createdAtIso = json['created_at_iso'] as String?;
    final createdAtValue = json['created_at'] as String? ?? '';
    final createdAt = _parseMessageTimestamp(
      iso: createdAtIso,
      raw: createdAtValue,
    );
    final time = createdAt == null
        ? createdAtValue.split(' ').last
        : TimeOfDay.fromDateTime(createdAt.toLocal()).format(context);
    final message = json['message'] as String?;
    final rawAttachment = json['attachment'];
    final attachmentMap = rawAttachment is Map
        ? Map<String, dynamic>.from(rawAttachment)
        : null;
    final attachmentUrlRaw = attachmentMap?['url'] as String?;
    final attachmentName = attachmentMap?['name'] as String?;
    final attachmentMime = attachmentMap?['mime'] as String?;
    final attachmentSize = (attachmentMap?['size'] as num?)?.toInt();
    final hasAttachment =
        attachmentUrlRaw != null && attachmentUrlRaw.trim().isNotEmpty;
    final attachmentUrl = hasAttachment
        ? _resolveAttachmentUrl(attachmentUrlRaw.trim())
        : null;
    final msgType = _effectiveAttachmentType(
      rawType: json['type'] as String?,
      hasAttachment: hasAttachment,
      mime: attachmentMime,
      name: attachmentName,
      url: attachmentUrl,
    );

    return _ChatMessage(
      serverId: ((json['id'] ?? json['message_id']) as num?)?.toInt(),
      text: (message == null || message.trim().isEmpty)
          ? (hasAttachment ? '' : 'Message unavailable')
          : message,
      fromMe: isStudent && json['sender_id'] == widget.studentId,
      time: time,
      dateGroup: _messageDateGroup(createdAt),
      createdAt: createdAt,
      attachmentUrl: attachmentUrl,
      attachmentName: attachmentName,
      attachmentMime: attachmentMime,
      attachmentType: msgType,
      attachmentSize: attachmentSize,
    );
  }

  String _resolveAttachmentUrl(String raw) {
    final parsed = Uri.tryParse(raw);
    if (parsed != null && parsed.hasAuthority) return raw;
    return Uri.parse(widget.api.serverUrl).resolve(raw).toString();
  }

  static String? _effectiveAttachmentType({
    required String? rawType,
    required bool hasAttachment,
    required String? mime,
    required String? name,
    required String? url,
  }) {
    if (!hasAttachment) return rawType;
    final mimeLower = (mime ?? '').toLowerCase();
    if (rawType == 'image' ||
        mimeLower.startsWith('image/') ||
        ChatMediaPicker.isImageFilename(name ?? '') ||
        ChatMediaPicker.isImageFilename(url ?? '')) {
      return 'image';
    }
    if (rawType == 'audio' || mimeLower.startsWith('audio/')) {
      return 'audio';
    }
    return 'file';
  }

  static DateTime? _parseMessageTimestamp({String? iso, String? raw}) {
    final isoTrimmed = iso?.trim() ?? '';
    if (isoTrimmed.isNotEmpty) {
      final parsed = DateTime.tryParse(isoTrimmed);
      if (parsed != null) return parsed;
    }
    final rawTrimmed = raw?.trim() ?? '';
    if (rawTrimmed.isEmpty) return null;
    final direct = DateTime.tryParse(rawTrimmed);
    if (direct != null) return direct;

    final match = RegExp(
      r'^(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{1,2}):(\d{2})$',
    ).firstMatch(rawTrimmed);
    if (match == null) return null;
    const months = {
      'jan': 1,
      'feb': 2,
      'mar': 3,
      'apr': 4,
      'may': 5,
      'jun': 6,
      'jul': 7,
      'aug': 8,
      'sep': 9,
      'oct': 10,
      'nov': 11,
      'dec': 12,
    };
    final month = months[match.group(2)!.toLowerCase()];
    if (month == null) return null;
    final day = int.parse(match.group(1)!);
    final year = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    return DateTime.utc(year, month, day, hour, minute);
  }

  String _messageDateGroup(DateTime? date) {
    if (date == null) return 'Recent';
    final local = date.toLocal();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final messageDay = DateTime(local.year, local.month, local.day);
    if (messageDay == today) return 'Today';
    if (messageDay == today.subtract(const Duration(days: 1))) {
      return 'Yesterday';
    }
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${weekdays[local.weekday - 1]}, ${local.day.toString().padLeft(2, '0')} ${months[local.month - 1]}';
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    final conversationId = _conversationId;
    if (text.isEmpty || conversationId == null || _sendingAttachment) {
      return;
    }

    final pending = <String, dynamic>{
      'client_message_id': _generateUuidV4(),
      'message': text,
      'time': TimeOfDay.now().format(context),
      'reply_quote': _replyQuote,
    };
    setState(() {
      _messages = [
        ..._messages,
        _ChatMessage(
          clientId: pending['client_message_id'] as String,
          text: text,
          fromMe: true,
          time: pending['time'] as String,
          pending: true,
          dateGroup: 'Today',
          replyQuote: _replyQuote,
        ),
      ];
      _controller.clear();
      _replyQuote = null;
      _conversationCache[_activeContact] = (
        id: conversationId,
        partnerName: _partnerName,
        messages: List<_ChatMessage>.from(_messages),
        hasMore: _hasMoreOlder,
      );
    });
    _scrollMessagesToBottom();

    try {
      final outbox = await widget.api.pendingMessages(conversationId);
      outbox.add(pending);
      await widget.api.savePendingMessages(conversationId, outbox);
      await _deliverPending(conversationId, pending);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Saved on this device. Will retry shortly.',
        ),
        tone: AppFeedbackTone.warning,
      );
    }
  }

  void _jumpMessagesToBottom() {
    _pinnedToBottom = true;
    _showJumpToLatest.value = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messageScrollController.hasClients) return;
      if (_messageScrollController.offset > 1) {
        _messageScrollController.jumpTo(0.0);
      }
    });
  }

  void _scrollMessagesToBottom() {
    _pinnedToBottom = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_messageScrollController.hasClients) return;
      if (_messageScrollController.offset > 1) {
        _messageScrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _onMessageScroll() {
    if (!_messageScrollController.hasClients) return;
    final pos = _messageScrollController.position;
    if (!_userDragging) {
      _pinnedToBottom = pos.pixels <= 16;
    }
    final show = !_pinnedToBottom && pos.pixels > 90;
    if (show != _showJumpToLatest.value) {
      _showJumpToLatest.value = show;
    }
    if (pos.maxScrollExtent > 0 &&
        pos.pixels > 0 &&
        (pos.maxScrollExtent - pos.pixels) <= 260 &&
        _hasMoreOlder &&
        !_loadingOlder &&
        !_loading) {
      unawaited(_loadOlderMessages());
    }
  }

  void _jumpToLatest({bool animate = true}) {
    if (!_messageScrollController.hasClients) return;
    _pinnedToBottom = true;
    _showJumpToLatest.value = false;
    if (animate) {
      _messageScrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    } else {
      _messageScrollController.jumpTo(0.0);
    }
  }

  void _replyTo(_ChatMessage message) {
    HapticFeedback.selectionClick();
    setState(() => _replyQuote = message.text);
    _messageFocusNode.requestFocus();
  }

  Map<String, List<_ChatRenderItem>> _groupedRenderItems() {
    if (identical(_groupedSource, _messages)) {
      return _cachedGroupedRenderItems;
    }
    final groups = <String, List<_ChatMessage>>{};
    for (final message in _messages) {
      groups.putIfAbsent(message.dateGroup, () => []).add(message);
    }
    final entries = groups.entries.toList();
    final rendered = <String, List<_ChatRenderItem>>{};
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      rendered[entry.key] = _buildRenderItems(
        entry.value,
        isLastDateGroup: i == entries.length - 1,
      );
    }
    _groupedSource = _messages;
    _cachedGroupedRenderItems = rendered;
    return rendered;
  }

  String get _activePartnerName {
    if (_partnerName.trim().isNotEmpty) return _partnerName.trim();
    return _activeContact == 0 ? 'Faculty lecturer' : 'Company supervisor';
  }

  String get _activePartnerRole =>
      _activeContact == 0 ? 'Faculty lecturer' : 'Company supervisor';

  void _openContactInfo() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: _line,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              const SizedBox(height: 18),
              CircleAvatar(
                radius: 28,
                backgroundColor: _activeContact == 0 ? _blue : _green,
                child: Text(
                  _chatInitials(_activePartnerName),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                _activePartnerName,
                style: const TextStyle(
                  fontFamily: 'Jost',
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                _activePartnerRole,
                style: const TextStyle(
                  fontFamily: 'InstrumentSans',
                  color: _mute,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ChatMediaPicker get _mediaPicker => ChatMediaPicker.resolve();

  void _toggleAttachmentTray() {
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _attachmentTrayOpen = !_attachmentTrayOpen);
  }

  Future<void> _openWhatsAppPreview(List<StagedChatMedia> rawItems) async {
    final filtered = ChatMediaPicker.filterMaxSize(rawItems);
    if (filtered.skippedOversized.isNotEmpty && mounted) {
      final firstSkipped = filtered.skippedOversized.first;
      showAppFeedbackSnackBar(
        context,
        message: '$firstSkipped is larger than 10 MB.',
        tone: AppFeedbackTone.warning,
      );
    }
    if (filtered.accepted.isEmpty || !mounted) return;

    final confirmed = await Navigator.of(context, rootNavigator: true)
        .push<List<StagedChatMedia>>(
          MaterialPageRoute<List<StagedChatMedia>>(
            builder: (_) => WhatsAppMediaPreviewScreen(
              initialItems: filtered.accepted,
              recipientName: _activePartnerName,
              picker: _mediaPicker,
            ),
          ),
        );
    if (!mounted || confirmed == null || confirmed.isEmpty) return;
    await _sendStagedMedia(confirmed);
  }

  Future<void> _sendStagedMedia(List<StagedChatMedia> items) async {
    final conversationId = _conversationId;
    if (conversationId == null || items.isEmpty || _sendingAttachment) return;

    final nowLabel = TimeOfDay.now().format(context);
    final staged = items
        .map((item) => (item: item, clientId: _generateUuidV4()))
        .toList();

    setState(() {
      _sendingAttachment = true;
      final nextMessages = List<_ChatMessage>.from(_messages);
      for (final entry in staged) {
        nextMessages.add(
          _ChatMessage(
            clientId: entry.clientId,
            text: entry.item.caption.trim(),
            fromMe: true,
            time: nowLabel,
            pending: true,
            dateGroup: 'Today',
            createdAt: DateTime.now(),
            replyQuote: _replyQuote,
            attachmentName: entry.item.name,
            attachmentType: entry.item.isImage ? 'image' : 'file',
            attachmentSize: entry.item.sizeBytes,
            localImageBytes: entry.item.isImage ? entry.item.bytes : null,
            localFileBytes: entry.item.isImage ? null : entry.item.bytes,
          ),
        );
      }
      _messages = nextMessages;
      _replyQuote = null;
      _conversationCache[_activeContact] = (
        id: conversationId,
        partnerName: _partnerName,
        messages: List<_ChatMessage>.from(_messages),
        hasMore: _hasMoreOlder,
      );
    });
    _scrollMessagesToBottom();

    try {
      for (final entry in staged) {
        try {
          final response = await widget.api.sendMessage(
            conversationId: conversationId,
            message: entry.item.caption.trim(),
            clientMessageId: entry.clientId,
            attachment: MobileUpload(
              name: entry.item.name,
              bytes: entry.item.bytes,
            ),
          );
          if (!mounted) return;
          final rawMsg = Map<String, dynamic>.from(response['message'] as Map);
          final sentMsg = _messageFromJson(rawMsg).copyWith(
            attachmentType: entry.item.isImage ? 'image' : 'file',
            attachmentSize: entry.item.sizeBytes,
            localImageBytes: entry.item.isImage ? entry.item.bytes : null,
            localFileBytes: entry.item.isImage ? null : entry.item.bytes,
          );
          if (entry.item.isImage && (sentMsg.attachmentUrl ?? '').isNotEmpty) {
            unawaited(
              ChatMediaCache.put(sentMsg.attachmentUrl, entry.item.bytes),
            );
          }
          setState(() {
            final nextMessages = List<_ChatMessage>.from(_messages);
            final idx = nextMessages.indexWhere(
              (m) => m.clientId == entry.clientId,
            );
            if (idx >= 0) {
              nextMessages[idx] = sentMsg;
            } else {
              nextMessages.add(sentMsg);
            }
            _messages = nextMessages;
            if (_conversationId == conversationId) {
              _conversationCache[_activeContact] = (
                id: conversationId,
                partnerName: _partnerName,
                messages: List<_ChatMessage>.from(_messages),
                hasMore: _hasMoreOlder,
              );
            }
          });
        } catch (error) {
          if (!mounted) return;
          setState(() {
            _messages = _messages
                .where((m) => m.clientId != entry.clientId)
                .toList();
          });
          showAppFeedbackSnackBar(
            context,
            message: friendlyErrorMessage(
              error,
              fallback: 'Could not send ${entry.item.name}.',
            ),
            tone: AppFeedbackTone.error,
          );
        }
      }
      _scrollMessagesToBottom();
    } finally {
      if (mounted) setState(() => _sendingAttachment = false);
    }
  }

  Future<void> _pickMessagePhotos() async {
    if (_attachmentTrayOpen) setState(() => _attachmentTrayOpen = false);
    try {
      final picked = await _mediaPicker.pickMultiPhotos();
      if (!mounted || picked.isEmpty) return;
      await _openWhatsAppPreview(picked);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not pick photos.',
        ),
        tone: AppFeedbackTone.error,
      );
    }
  }

  Future<void> _captureMessagePhoto() async {
    if (_attachmentTrayOpen) setState(() => _attachmentTrayOpen = false);
    try {
      final captured = await _mediaPicker.capturePhoto();
      if (!mounted || captured == null) return;
      await _openWhatsAppPreview([captured]);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not open camera.',
        ),
        tone: AppFeedbackTone.error,
      );
    }
  }

  Future<void> _pickMessageDocuments() async {
    if (_attachmentTrayOpen) setState(() => _attachmentTrayOpen = false);
    try {
      final picked = await _mediaPicker.pickDocuments();
      if (!mounted || picked.isEmpty) return;
      await _openWhatsAppPreview(picked);
    } catch (error) {
      if (!mounted) return;
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Could not select document.',
        ),
        tone: AppFeedbackTone.error,
      );
    }
  }

  void _openLightbox(List<_ChatMessage> photos, int initialIndex) {
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatPhotoLightbox(
          initialIndex: initialIndex,
          fetchBytes: widget.api.attachmentBytes,
          photos: photos
              .map(
                (m) => (
                  bytes: m.localImageBytes,
                  url: m.attachmentUrl,
                  name: m.attachmentName ?? 'photo.png',
                  caption: m.text,
                  time: m.time,
                  sender: m.fromMe ? 'You' : _activePartnerName,
                ),
              )
              .toList(),
        ),
      ),
    );
  }

  void _openDocument(_ChatMessage message) {
    final hasData =
        message.localFileBytes != null ||
        (message.attachmentUrl ?? '').trim().isNotEmpty;
    if (!hasData) {
      showAppFeedbackSnackBar(
        context,
        message: 'File preview is not ready yet.',
        tone: AppFeedbackTone.info,
      );
      return;
    }
    Navigator.of(context, rootNavigator: true).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatDocumentViewer(
          name: message.attachmentName ?? 'Attachment',
          url: message.attachmentUrl,
          mime: message.attachmentMime,
          initialBytes: message.localFileBytes,
          fetchBytes: widget.api.attachmentBytes,
        ),
      ),
    );
  }

  Future<void> _deliverPending(int conversationId, JsonMap pending) async {
    final clientId = pending['client_message_id'] as String;
    try {
      final response = await widget.api.sendMessage(
        conversationId: conversationId,
        message: pending['message'] as String,
        clientMessageId: clientId,
      );
      final outbox = await widget.api.pendingMessages(conversationId);
      outbox.removeWhere((item) => item['client_message_id'] == clientId);
      await widget.api.savePendingMessages(conversationId, outbox);

      if (!mounted) return;
      final message = Map<String, dynamic>.from(response['message'] as Map);
      final sentMessage = _messageFromJson(
        message,
      ).copyWith(pending: false, replyQuote: pending['reply_quote'] as String?);
      setState(() {
        final nextMessages = List<_ChatMessage>.from(_messages);
        final idx = nextMessages.indexWhere(
          (item) => item.clientId == clientId,
        );
        if (idx >= 0) {
          nextMessages[idx] = sentMessage;
        } else {
          nextMessages.add(sentMessage);
        }
        _messages = nextMessages;
        if (_conversationId == conversationId) {
          _conversationCache[_activeContact] = (
            id: conversationId,
            partnerName: _partnerName,
            messages: List<_ChatMessage>.from(_messages),
            hasMore: _hasMoreOlder,
          );
        }
      });
      _scrollMessagesToBottom();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _messages = _messages
            .map(
              (item) => item.clientId == clientId
                  ? item.copyWith(pending: true)
                  : item,
            )
            .toList();
        if (_conversationId == conversationId) {
          _conversationCache[_activeContact] = (
            id: conversationId,
            partnerName: _partnerName,
            messages: List<_ChatMessage>.from(_messages),
            hasMore: _hasMoreOlder,
          );
        }
      });
      showAppFeedbackSnackBar(
        context,
        message: friendlyErrorMessage(
          error,
          fallback: 'Message saved on this device. Will retry.',
        ),
        tone: AppFeedbackTone.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupedRenderItems = _groupedRenderItems();
    final keyboardOpen =
        widget.headerCollapsed || MediaQuery.viewInsetsOf(context).bottom > 0;
    return Column(
      key: const PageStorageKey('messages'),
      children: [
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _dismissKeyboard,
          child: _MessagesCompactHeader(
            partnerName: _activePartnerName,
            partnerRole: _activePartnerRole,
            initials: _chatInitials(_activePartnerName),
            color: _activeContact == 0 ? _blue : _green,
            collapsed: keyboardOpen,
            profileInitial: widget.profileInitial,
            profilePhotoUrl: widget.profilePhotoUrl,
            api: widget.api,
            unreadCount: widget.unreadCount,
            onToggleContact: () {
              HapticFeedback.selectionClick();
              _loadConversation(_activeContact == 0 ? 1 : 0);
            },
            onInfo: _openContactInfo,
            onNotifications: widget.onNotificationsTap,
            onProfile: widget.onProfileTap,
          ),
        ),
        Expanded(
          child: GestureDetector(
            key: const Key('messages-dismiss-area'),
            behavior: HitTestBehavior.translucent,
            onTap: _dismissKeyboard,
            child: Stack(
              children: [
                  if (_loading)
                    const MessagesSkeletonLoader(
                      key: ValueKey('messages-skeleton'),
                    )
                  else if (_error != null)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5F0FF),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: _blue,
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'Could not load messages',
                              style: TextStyle(
                                fontFamily: 'Jost',
                                color: _ink,
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              friendlyErrorMessage(
                                _error!,
                                fallback: 'Check your connection and try again.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontFamily: 'InstrumentSans',
                                color: _mute,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 14),
                            FilledButton.icon(
                              onPressed: () =>
                                  _loadConversation(_activeContact),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Try again'),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (_messages.isEmpty)
                    const _MessageEmptyState()
                  else
                    NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification is ScrollStartNotification &&
                            notification.dragDetails != null) {
                          _userDragging = true;
                          _pinnedToBottom = false;
                        } else if (notification is ScrollEndNotification) {
                          _userDragging = false;
                          _pinnedToBottom = notification.metrics.pixels <= 16;
                        }
                        return false;
                      },
                      child: CustomScrollView(
                        key: ValueKey('messages-thread-$_activeContact'),
                        controller: _messageScrollController,
                        reverse: true,
                        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        slivers: [
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 6),
                          ),
                          for (final entry
                              in groupedRenderItems.entries.toList().reversed) ...[
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                4,
                                16,
                                4,
                              ),
                              sliver: SliverList.builder(
                                itemCount: entry.value.length,
                                itemBuilder: (context, index) {
                                  final item =
                                      entry.value[entry.value.length - 1 - index];
                                  if (item is _PhotoAlbumRenderItem) {
                                    final first = item.photos.first;
                                    return RepaintBoundary(
                                      key: ValueKey(
                                        'chat-album-${first.serverId ?? first.clientId ?? '${entry.key}-$index'}',
                                      ),
                                      child: _PhotoAlbumBubble(
                                        photos: item.photos,
                                        fetchBytes: widget.api.attachmentBytes,
                                        isFirstInGroup: item.isFirstInGroup,
                                        isLastInGroup: item.isLastInGroup,
                                        showDelivered: item.isLastMine,
                                        onTapPhoto: (photoIdx) => _openLightbox(
                                          item.photos,
                                          photoIdx,
                                        ),
                                      ),
                                    );
                                  }
                                  final single =
                                      item as _SingleMessageRenderItem;
                                  final message = single.message;
                                  return RepaintBoundary(
                                    key: ValueKey(
                                      'chat-message-${message.serverId ?? message.clientId ?? '${entry.key}-$index'}',
                                    ),
                                    child: _SwipeReplyMessageBubble(
                                      message: message,
                                      fetchBytes: widget.api.attachmentBytes,
                                      isFirstInGroup: single.isFirstInGroup,
                                      isLastInGroup: single.isLastInGroup,
                                      showDelivered: single.isLastMine,
                                      onReply: () => _replyTo(message),
                                      onOpenPhoto:
                                          message.attachmentType == 'image'
                                          ? () => _openLightbox([message], 0)
                                          : null,
                                      onOpenDocument:
                                          (message.attachmentType != 'image' &&
                                              ((message.attachmentName ?? '')
                                                      .isNotEmpty ||
                                                  (message.attachmentUrl ?? '')
                                                      .isNotEmpty))
                                          ? () => _openDocument(message)
                                          : null,
                                    ),
                                  );
                                },
                              ),
                            ),
                            SliverToBoxAdapter(
                              key: ValueKey('message-date-${entry.key}'),
                              child: _DateDividerPill(title: entry.key),
                            ),
                          ],
                          if (_loadingOlder)
                            const SliverToBoxAdapter(
                              key: Key('messages-loading-older'),
                              child: Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: Center(
                                  child: SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else if (_hasMoreOlder)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 10,
                                  bottom: 4,
                                ),
                                child: Center(
                                  child: TextButton(
                                    key: const Key('messages-load-older'),
                                    onPressed: _loadOlderMessages,
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 6,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      foregroundColor: _blue,
                                      backgroundColor: Colors.white,
                                      shape: const StadiumBorder(
                                        side: BorderSide(
                                          color: Color(0xFFE5E5EA),
                                        ),
                                      ),
                                    ),
                                    child: const Text(
                                      'Load earlier messages',
                                      style: TextStyle(
                                        fontFamily: 'InstrumentSans',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (!_loading && _error == null && _messages.isNotEmpty)
                    Positioned(
                      right: 16,
                      bottom: 8,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: _showJumpToLatest,
                        builder: (context, showJump, child) => AnimatedSlide(
                          offset: showJump
                              ? Offset.zero
                              : const Offset(0, 0.25),
                          duration: const Duration(milliseconds: 220),
                          child: AnimatedOpacity(
                            opacity: showJump ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: IgnorePointer(
                              ignoring: !showJump,
                              child: child,
                            ),
                          ),
                        ),
                        child: Material(
                          color: Colors.white.withValues(alpha: 0.96),
                          elevation: 3,
                          shadowColor: _ink.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          child: InkWell(
                            key: const Key('messages-jump-latest'),
                            onTap: _jumpToLatest,
                            borderRadius: BorderRadius.circular(999),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: _line.withValues(alpha: 0.7),
                                ),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 18,
                                    color: _blue,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Latest',
                                    style: TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      color: _blue,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_replyQuote != null)
                _ReplyComposerPreview(
                  quote: _replyQuote!,
                  onDismiss: () => setState(() => _replyQuote = null),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                decoration: ShapeDecoration(
                  color: Colors.white.withValues(alpha: 0.96),
                  shape: StadiumBorder(
                    side: BorderSide(color: _line.withValues(alpha: 0.8)),
                  ),
                  shadows: [
                    BoxShadow(
                      color: const Color(0xFF0B1C30).withValues(alpha: 0.1),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    IconButton(
                      key: const Key('message-attachments'),
                      tooltip: 'Attachments',
                      onPressed: _sendingAttachment
                          ? null
                          : _toggleAttachmentTray,
                      style: IconButton.styleFrom(
                        backgroundColor: _attachmentTrayOpen
                            ? _blue.withValues(alpha: 0.12)
                            : const Color(0xFFF7F7FA),
                        foregroundColor: _attachmentTrayOpen ? _blue : _mute,
                        fixedSize: const Size(38, 38),
                      ),
                      icon: Icon(
                        _attachmentTrayOpen
                            ? Icons.close_rounded
                            : Icons.add_rounded,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: TextField(
                        key: const Key('message-input'),
                        controller: _controller,
                        focusNode: _messageFocusNode,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        style: const TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: _ink,
                          fontSize: 14,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Message $_activePartnerName...',
                          hintStyle: const TextStyle(
                            fontFamily: 'InstrumentSans',
                            color: _mute,
                            fontSize: 14,
                          ),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 10,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('message-quick-camera'),
                      tooltip: 'Camera',
                      onPressed: _sendingAttachment
                          ? null
                          : _captureMessagePhoto,
                      icon: const Icon(
                        Icons.photo_camera_outlined,
                        color: _mute,
                        size: 21,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 2),
                    IconButton.filled(
                      key: const Key('send-message'),
                      tooltip: 'Send message',
                      onPressed: _send,
                      icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                      style: IconButton.styleFrom(
                        backgroundColor: _blue,
                        foregroundColor: Colors.white,
                        fixedSize: const Size(40, 40),
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                child: _attachmentTrayOpen
                    ? Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: _WhatsAppAttachmentTray(
                          onPhotos: _pickMessagePhotos,
                          onCamera: _captureMessagePhoto,
                          onDocument: _pickMessageDocuments,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DateDividerPill extends StatelessWidget {
  const _DateDividerPill({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: ShapeDecoration(
            color: Colors.white.withValues(alpha: 0.96),
            shape: StadiumBorder(
              side: BorderSide(color: _line.withValues(alpha: 0.55)),
            ),
            shadows: const [
              BoxShadow(
                color: Color(0x0A000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            title,
            style: const TextStyle(
              fontFamily: 'InstrumentSans',
              color: _mute,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ReplyComposerPreview extends StatelessWidget {
  const _ReplyComposerPreview({required this.quote, required this.onDismiss});

  final String quote;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('messages-reply-preview'),
      margin: const EdgeInsets.only(bottom: 7),
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(14),
        border: const Border(left: BorderSide(color: _blue, width: 3)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140B1C30),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Replying to message',
                  style: TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: _blue,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              quote,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: 'InstrumentSans',
                color: _mute,
                fontSize: 12,
              ),
            ),
          ),
          IconButton(
            key: const Key('dismiss-message-reply'),
            onPressed: onDismiss,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: _mute,
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

class _SwipeReplyMessageBubble extends StatefulWidget {
  const _SwipeReplyMessageBubble({
    required this.message,
    required this.fetchBytes,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.showDelivered,
    required this.onReply,
    this.onOpenPhoto,
    this.onOpenDocument,
  });

  final _ChatMessage message;
  final Future<Uint8List> Function(String url) fetchBytes;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool showDelivered;
  final VoidCallback onReply;
  final VoidCallback? onOpenPhoto;
  final VoidCallback? onOpenDocument;

  @override
  State<_SwipeReplyMessageBubble> createState() =>
      _SwipeReplyMessageBubbleState();
}

class _SwipeReplyMessageBubbleState extends State<_SwipeReplyMessageBubble>
    with SingleTickerProviderStateMixin {
  static const double _replyThreshold = 42;
  static const double _rubberbandDim = 64.0;
  static final SpringDescription _returnSpring = appleSpring(
    response: 0.28,
    dampingRatio: 1.0,
  );

  final ValueNotifier<double> _dragOffset = ValueNotifier<double>(0.0);
  late final AnimationController _returnController;
  double _rawDrag = 0.0;
  bool _thresholdReached = false;

  @override
  void initState() {
    super.initState();
    _returnController = AnimationController.unbounded(vsync: this)
      ..addListener(_syncDragOffset);
  }

  void _syncDragOffset() {
    _dragOffset.value = _returnController.value.clamp(0.0, 80.0);
  }

  @override
  void dispose() {
    _returnController.dispose();
    _dragOffset.dispose();
    super.dispose();
  }

  void _springBack({required double velocity, required bool reducedMotion}) {
    _rawDrag = 0.0;
    _thresholdReached = false;
    final current = _dragOffset.value;
    if (reducedMotion || current <= 0.1) {
      _returnController.stop();
      _dragOffset.value = 0.0;
      return;
    }
    _returnController.value = current;
    _returnController.animateWith(
      SpringSimulation(
        _returnSpring,
        current,
        0.0,
        velocity.clamp(-1400.0, 600.0),
        tolerance: appleSpringTolerance,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final showMeta =
        widget.isLastInGroup || message.pending || widget.showDelivered;
    final topRadiusLeft = message.fromMe
        ? const Radius.circular(18)
        : Radius.circular(widget.isFirstInGroup ? 18 : 6);
    final topRadiusRight = message.fromMe
        ? Radius.circular(widget.isFirstInGroup ? 18 : 6)
        : const Radius.circular(18);
    final bottomRadiusLeft = message.fromMe
        ? const Radius.circular(18)
        : Radius.circular(widget.isLastInGroup ? 5 : 6);
    final bottomRadiusRight = message.fromMe
        ? Radius.circular(widget.isLastInGroup ? 5 : 6)
        : const Radius.circular(18);

    final isImageEdgeToEdge =
        message.attachmentType == 'image' &&
        (message.localImageBytes != null ||
            (message.attachmentUrl ?? '').isNotEmpty) &&
        (message.replyQuote == null || message.replyQuote!.isEmpty);
    final bubbleChild = RepaintBoundary(
      child: Column(
        crossAxisAlignment: message.fromMe
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.78,
            ),
            padding: isImageEdgeToEdge
                ? const EdgeInsets.all(4)
                : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: message.fromMe ? _blue : Colors.white,
              borderRadius: BorderRadius.only(
                topLeft: topRadiusLeft,
                topRight: topRadiusRight,
                bottomLeft: bottomRadiusLeft,
                bottomRight: bottomRadiusRight,
              ),
              border: message.fromMe
                  ? null
                  : Border.all(color: _line.withValues(alpha: 0.6)),
              boxShadow: message.fromMe
                  ? null
                  : [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.04),
                        blurRadius: 7,
                        offset: const Offset(0, 2),
                      ),
                    ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.replyQuote != null &&
                    message.replyQuote!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: message.fromMe
                          ? Colors.white.withValues(alpha: 0.16)
                          : const Color(0xFFF7F7FA),
                      borderRadius: BorderRadius.circular(8),
                      border: Border(
                        left: BorderSide(
                          color: message.fromMe ? Colors.white70 : _blue,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Text(
                      message.replyQuote!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'InstrumentSans',
                        color: message.fromMe
                            ? Colors.white.withValues(alpha: 0.9)
                            : _mute,
                        fontSize: 11,
                      ),
                    ),
                  ),
                if (message.attachmentType == 'image' &&
                    (message.localImageBytes != null ||
                        (message.attachmentUrl ?? '').isNotEmpty))
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: message.text.isNotEmpty ? 8 : 0,
                    ),
                    child: GestureDetector(
                      onTap: widget.onOpenPhoto,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                maxHeight: 240,
                                minWidth: 150,
                              ),
                              child: _ChatPhotoImage(
                                message: message,
                                fetchBytes: widget.fetchBytes,
                              ),
                            ),
                            if (message.text.isEmpty && message.time.isNotEmpty)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.52),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    message.time,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  )
                else if ((message.attachmentName ?? '').isNotEmpty ||
                    (message.attachmentUrl ?? '').isNotEmpty)
                  _ChatDocumentCard(
                    message: message,
                    onTap: widget.onOpenDocument,
                    bottomSpacing: message.text.isNotEmpty ? 8 : 0,
                  ),
                if (message.text.isNotEmpty)
                  Padding(
                    padding: isImageEdgeToEdge
                        ? const EdgeInsets.fromLTRB(8, 2, 8, 5)
                        : EdgeInsets.zero,
                    child: Text(
                      message.text,
                      style: TextStyle(
                        color: message.fromMe ? Colors.white : _ink,
                        fontFamily: 'InstrumentSans',
                        fontSize: 14,
                        height: 1.38,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (showMeta &&
              (widget.showDelivered ||
                  message.time.isNotEmpty ||
                  message.pending))
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 4),
              child: Text(
                message.pending
                    ? 'Pending · ${message.time}'
                    : message.time.isNotEmpty
                    ? '${widget.showDelivered ? 'Delivered · ' : ''}${message.time}'
                    : '',
                style: const TextStyle(
                  fontFamily: 'InstrumentSans',
                  color: _mute,
                  fontSize: 10,
                ),
              ),
            ),
        ],
      ),
    );

    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: <Type, GestureRecognizerFactory>{
        _ReplySwipeGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<_ReplySwipeGestureRecognizer>(
              () => _ReplySwipeGestureRecognizer(),
              (_ReplySwipeGestureRecognizer instance) {
                instance
                  ..onStart = () {
                    _returnController.stop();
                    final current = _dragOffset.value;
                    _rawDrag = current <= _replyThreshold
                        ? current
                        : _replyThreshold +
                              appleRubberbandInverse(
                                current - _replyThreshold,
                                _rubberbandDim,
                              );
                    _thresholdReached = current >= _replyThreshold;
                  }
                  ..onUpdate = (dx) {
                    if (dx <= 0 && _rawDrag == 0) return;
                    _rawDrag = (_rawDrag + dx).clamp(0.0, 180.0);
                    final next = _rawDrag <= _replyThreshold
                        ? _rawDrag
                        : _replyThreshold +
                              appleRubberband(
                                _rawDrag - _replyThreshold,
                                _rubberbandDim,
                              );
                    if (next >= _replyThreshold && !_thresholdReached) {
                      HapticFeedback.mediumImpact();
                      _thresholdReached = true;
                    } else if (next < _replyThreshold) {
                      _thresholdReached = false;
                    }
                    _dragOffset.value = next;
                  }
                  ..onEnd = (vx) {
                    final shouldReply = _dragOffset.value >= _replyThreshold;
                    _springBack(velocity: vx, reducedMotion: reducedMotion);
                    if (shouldReply) widget.onReply();
                  }
                  ..onCancel = () =>
                      _springBack(velocity: 0.0, reducedMotion: reducedMotion);
              },
            ),
      },
      child: Padding(
        padding: EdgeInsets.only(
          top: widget.isFirstInGroup ? 6 : 1.5,
          bottom: widget.isLastInGroup ? 4 : 1.5,
        ),
        child: ValueListenableBuilder<double>(
          valueListenable: _dragOffset,
          child: bubbleChild,
          builder: (context, offset, child) {
            final ready = offset >= _replyThreshold;
            final progress = (offset / _replyThreshold).clamp(0.0, 1.0);
            return Stack(
              alignment: message.fromMe
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              children: [
                if (offset > 2)
                  Positioned(
                    left: 4,
                    child: Opacity(
                      opacity: progress,
                      child: AnimatedScale(
                        scale: ready ? 1.12 : 0.55 + 0.45 * progress,
                        duration: Duration(
                          milliseconds: reducedMotion ? 0 : 120,
                        ),
                        curve: Curves.easeOutBack,
                        child: AnimatedContainer(
                          duration: Duration(
                            milliseconds: reducedMotion ? 0 : 140,
                          ),
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: ready ? _blue : Colors.white,
                            shape: BoxShape.circle,
                            border: ready
                                ? null
                                : Border.all(
                                    color: _line.withValues(alpha: 0.7),
                                  ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Icon(
                            Icons.reply_rounded,
                            size: 17,
                            color: ready ? Colors.white : _blue,
                          ),
                        ),
                      ),
                    ),
                  ),
                Transform.translate(offset: Offset(offset, 0), child: child),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReplySwipeGestureRecognizer extends OneSequenceGestureRecognizer {
  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;
  ValueChanged<double>? onEnd;
  VoidCallback? onCancel;

  int? _activePointer;
  Offset _origin = Offset.zero;
  Offset _lastPos = Offset.zero;
  Duration _lastTimestamp = Duration.zero;
  double _velocityX = 0.0;
  double _initialDelta = 0.0;
  bool _acceptedByUs = false;
  bool _wonArena = false;
  bool _rejected = false;

  void _resetState() {
    _activePointer = null;
    _origin = Offset.zero;
    _lastPos = Offset.zero;
    _lastTimestamp = Duration.zero;
    _velocityX = 0.0;
    _initialDelta = 0.0;
    _acceptedByUs = false;
    _wonArena = false;
    _rejected = false;
  }

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (_activePointer != null) {
      resolvePointer(event.pointer, GestureDisposition.rejected);
      return;
    }
    _activePointer = event.pointer;
    _origin = event.position;
    _lastPos = event.position;
    _lastTimestamp = event.timeStamp;
    _velocityX = 0.0;
    _initialDelta = 0.0;
    _acceptedByUs = false;
    _wonArena = false;
    _rejected = false;
    startTrackingPointer(event.pointer, event.transform);
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event.pointer != _activePointer) return;
    if (event is PointerMoveEvent) {
      if (_rejected) return;
      final dxStep = event.position.dx - _lastPos.dx;
      final dtUs = (event.timeStamp - _lastTimestamp).inMicroseconds;
      if (dtUs > 0) {
        final instVx = (dxStep / dtUs) * 1e6;
        _velocityX = _velocityX * 0.4 + instVx * 0.6;
      }
      _lastPos = event.position;
      _lastTimestamp = event.timeStamp;

      if (!_acceptedByUs) {
        final totalDx = event.position.dx - _origin.dx;
        final totalDy = (event.position.dy - _origin.dy).abs();
        if ((totalDy > 8.0 && totalDx <= totalDy * 2.0) || totalDx < -8.0) {
          _rejected = true;
          stopTrackingPointer(event.pointer);
          _activePointer = null;
          resolve(GestureDisposition.rejected);
          return;
        }
        if (totalDx >= 18.0 && totalDx > totalDy * 2.2) {
          _acceptedByUs = true;
          _initialDelta = (totalDx - 10.0).clamp(0.0, 180.0);
          resolve(GestureDisposition.accepted);
        }
      } else if (_wonArena && dxStep != 0) {
        onUpdate?.call(dxStep);
      }
    } else if (event is PointerUpEvent) {
      final won = _wonArena;
      final vx = _velocityX;
      final alreadyResolved = _acceptedByUs || _rejected;
      stopTrackingPointer(event.pointer);
      _resetState();
      if (!alreadyResolved) {
        resolve(GestureDisposition.rejected);
      }
      if (won) onEnd?.call(vx);
    } else if (event is PointerCancelEvent) {
      final won = _wonArena;
      final alreadyResolved = _acceptedByUs || _rejected;
      stopTrackingPointer(event.pointer);
      _resetState();
      if (!alreadyResolved) {
        resolve(GestureDisposition.rejected);
      }
      if (won) onCancel?.call();
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (pointer != _activePointer && !_acceptedByUs) return;
    _wonArena = true;
    onStart?.call();
    if (_initialDelta > 0) {
      final firstDelta = _initialDelta;
      _initialDelta = 0.0;
      onUpdate?.call(firstDelta);
    }
  }

  @override
  void rejectGesture(int pointer) {
    final hadWon = _wonArena;
    if (_activePointer == pointer) {
      stopTrackingPointer(pointer);
    }
    _resetState();
    if (hadWon) onCancel?.call();
  }

  @override
  String get debugDescription => 'replySwipe';

  @override
  void didStopTrackingLastPointer(int pointer) {}
}

class _ChatDocumentCard extends StatelessWidget {
  const _ChatDocumentCard({
    required this.message,
    required this.onTap,
    this.bottomSpacing = 0,
  });

  final _ChatMessage message;
  final VoidCallback? onTap;
  final double bottomSpacing;

  static String _formatSize(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(0)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static ({String label, Color bg, Color fg}) _badgeFor(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) {
      return (
        label: 'PDF',
        bg: const Color(0xFFFFE5E5),
        fg: const Color(0xFFB3261E),
      );
    }
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) {
      return (
        label: 'DOC',
        bg: const Color(0xFFE5F0FF),
        fg: const Color(0xFF0058BC),
      );
    }
    if (lower.endsWith('.xls') ||
        lower.endsWith('.xlsx') ||
        lower.endsWith('.csv')) {
      return (
        label: 'XLS',
        bg: const Color(0xFFE0F5E6),
        fg: const Color(0xFF006E28),
      );
    }
    if (lower.endsWith('.ppt') || lower.endsWith('.pptx')) {
      return (
        label: 'PPT',
        bg: const Color(0xFFFFEDE0),
        fg: const Color(0xFFB45309),
      );
    }
    final ext = name.contains('.')
        ? name.split('.').last.toUpperCase()
        : 'FILE';
    return (
      label: ext.length > 4 ? ext.substring(0, 4) : ext,
      bg: const Color(0xFFEBEBF0),
      fg: const Color(0xFF3A3A3C),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = message.attachmentName ?? 'Attachment';
    final badge = _badgeFor(name);
    final sizeText = _formatSize(message.attachmentSize);
    final meta = sizeText.isNotEmpty
        ? '${badge.label} · $sizeText · Tap to open'
        : '${badge.label} · Tap to open';

    return Padding(
      padding: EdgeInsets.only(bottom: bottomSpacing),
      child: Material(
        color: message.fromMe
            ? Colors.white.withValues(alpha: 0.16)
            : const Color(0xFFF2F2F7),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('chat-document-card'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 40,
                  decoration: BoxDecoration(
                    color: badge.bg,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: message.attachmentType == 'audio'
                      ? Icon(
                          Icons.graphic_eq_rounded,
                          color: badge.fg,
                          size: 18,
                        )
                      : Text(
                          badge.label,
                          style: TextStyle(
                            color: badge.fg,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: message.fromMe ? Colors.white : _ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'InstrumentSans',
                          color: message.fromMe
                              ? Colors.white.withValues(alpha: 0.8)
                              : _mute,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.open_in_new_rounded,
                  size: 16,
                  color: message.fromMe
                      ? Colors.white.withValues(alpha: 0.85)
                      : _blue,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ChatMessage {
  const _ChatMessage({
    this.serverId,
    this.clientId,
    required this.text,
    required this.fromMe,
    required this.time,
    this.pending = false,
    this.dateGroup = 'Recent',
    this.createdAt,
    this.replyQuote,
    this.attachmentUrl,
    this.attachmentName,
    this.attachmentMime,
    this.attachmentType,
    this.attachmentSize,
    this.localImageBytes,
    this.localFileBytes,
  });

  final int? serverId;
  final String? clientId;
  final String text;
  final bool fromMe;
  final String time;
  final bool pending;
  final String dateGroup;
  final DateTime? createdAt;
  final String? replyQuote;
  final String? attachmentUrl;
  final String? attachmentName;
  final String? attachmentMime;
  final String? attachmentType;
  final int? attachmentSize;
  final Uint8List? localImageBytes;
  final Uint8List? localFileBytes;

  _ChatMessage copyWith({
    bool? pending,
    String? replyQuote,
    String? attachmentType,
    int? attachmentSize,
    Uint8List? localImageBytes,
    Uint8List? localFileBytes,
  }) => _ChatMessage(
    serverId: serverId,
    clientId: clientId,
    text: text,
    fromMe: fromMe,
    time: time,
    pending: pending ?? this.pending,
    dateGroup: dateGroup,
    createdAt: createdAt,
    replyQuote: replyQuote ?? this.replyQuote,
    attachmentUrl: attachmentUrl,
    attachmentName: attachmentName,
    attachmentMime: attachmentMime,
    attachmentType: attachmentType ?? this.attachmentType,
    attachmentSize: attachmentSize ?? this.attachmentSize,
    localImageBytes: localImageBytes ?? this.localImageBytes,
    localFileBytes: localFileBytes ?? this.localFileBytes,
  );
}

sealed class _ChatRenderItem {
  const _ChatRenderItem();
}

class _SingleMessageRenderItem extends _ChatRenderItem {
  const _SingleMessageRenderItem({
    required this.message,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.isLastMine,
  });

  final _ChatMessage message;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool isLastMine;
}

class _PhotoAlbumRenderItem extends _ChatRenderItem {
  const _PhotoAlbumRenderItem({
    required this.photos,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.isLastMine,
  });

  final List<_ChatMessage> photos;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool isLastMine;
}

List<_ChatRenderItem> _buildRenderItems(
  List<_ChatMessage> messages, {
  required bool isLastDateGroup,
}) {
  final items = <_ChatRenderItem>[];
  var i = 0;
  while (i < messages.length) {
    final current = messages[i];
    final prev = i > 0 ? messages[i - 1] : null;
    final canStartAlbum =
        current.attachmentType == 'image' &&
        (current.localImageBytes != null ||
            (current.attachmentUrl ?? '').isNotEmpty) &&
        (current.replyQuote == null || current.replyQuote!.isEmpty);

    if (canStartAlbum && current.text.isEmpty) {
      final run = <_ChatMessage>[current];
      var j = i + 1;
      while (j < messages.length) {
        final next = messages[j];
        final isAlbumCandidate =
            next.attachmentType == 'image' &&
            next.fromMe == current.fromMe &&
            (next.localImageBytes != null ||
                (next.attachmentUrl ?? '').isNotEmpty) &&
            (next.replyQuote == null || next.replyQuote!.isEmpty);
        if (!isAlbumCandidate) break;
        run.add(next);
        j++;
        if (next.text.isNotEmpty) break;
      }
      if (run.length >= 2) {
        final nextAfter = j < messages.length ? messages[j] : null;
        items.add(
          _PhotoAlbumRenderItem(
            photos: run,
            isFirstInGroup: prev == null || prev.fromMe != current.fromMe,
            isLastInGroup:
                nextAfter == null || nextAfter.fromMe != current.fromMe,
            isLastMine:
                current.fromMe && isLastDateGroup && j == messages.length,
          ),
        );
        i = j;
        continue;
      }
    }

    final next = i < messages.length - 1 ? messages[i + 1] : null;
    items.add(
      _SingleMessageRenderItem(
        message: current,
        isFirstInGroup: prev == null || prev.fromMe != current.fromMe,
        isLastInGroup: next == null || next.fromMe != current.fromMe,
        isLastMine:
            current.fromMe && isLastDateGroup && i == messages.length - 1,
      ),
    );
    i++;
  }
  return items;
}

class _ChatPhotoImage extends StatefulWidget {
  const _ChatPhotoImage({required this.message, required this.fetchBytes});

  final _ChatMessage message;
  final Future<Uint8List> Function(String url) fetchBytes;

  @override
  State<_ChatPhotoImage> createState() => _ChatPhotoImageState();
}

class _ChatPhotoImageState extends State<_ChatPhotoImage> {
  Uint8List? _bytes;
  bool _failed = false;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _resolveBytes();
  }

  @override
  void didUpdateWidget(covariant _ChatPhotoImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message.attachmentUrl != widget.message.attachmentUrl ||
        oldWidget.message.localImageBytes != widget.message.localImageBytes) {
      _resolveBytes();
    }
  }

  void _resolveBytes() {
    final msg = widget.message;
    if (msg.localImageBytes != null) {
      _bytes = msg.localImageBytes;
      _failed = false;
      return;
    }
    final url = (msg.attachmentUrl ?? '').trim();
    if (url.isEmpty) {
      _bytes = null;
      _failed = true;
      return;
    }
    final cached = ChatMediaCache.peek(url);
    if (cached != null) {
      _bytes = cached;
      _failed = false;
      return;
    }
    _bytes = null;
    _failed = false;
    final token = ++_loadToken;
    ChatMediaCache.getOrFetch(url, widget.fetchBytes).then((data) {
      if (!mounted || token != _loadToken) return;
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
    final message = widget.message;
    if (_bytes != null) {
      final decodeWidth = (MediaQuery.devicePixelRatioOf(context) * 280)
          .round()
          .clamp(256, 900);
      return Image.memory(
        _bytes!,
        fit: BoxFit.cover,
        cacheWidth: decodeWidth,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackTile(message),
      );
    }
    if (_failed) return _fallbackTile(message);
    return Container(
      height: 156,
      color: message.fromMe
          ? Colors.white.withValues(alpha: 0.14)
          : const Color(0xFFEBEBF0),
      alignment: Alignment.center,
      child: Icon(
        Icons.image_outlined,
        size: 28,
        color: message.fromMe
            ? Colors.white.withValues(alpha: 0.65)
            : _mute.withValues(alpha: 0.55),
      ),
    );
  }

  Widget _fallbackTile(_ChatMessage message) => Container(
    color: message.fromMe ? _blue : const Color(0xFFF2F2F7),
    padding: const EdgeInsets.all(12),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.image_outlined,
          size: 18,
          color: message.fromMe ? Colors.white : _blue,
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            message.attachmentName ?? 'Image',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: message.fromMe ? Colors.white : _ink,
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PhotoAlbumBubble extends StatelessWidget {
  const _PhotoAlbumBubble({
    required this.photos,
    required this.fetchBytes,
    required this.isFirstInGroup,
    required this.isLastInGroup,
    required this.showDelivered,
    required this.onTapPhoto,
  });

  final List<_ChatMessage> photos;
  final Future<Uint8List> Function(String url) fetchBytes;
  final bool isFirstInGroup;
  final bool isLastInGroup;
  final bool showDelivered;
  final ValueChanged<int> onTapPhoto;

  Widget _tile(
    int index, {
    double? height,
    String? overflowLabel,
    bool showTimeBadge = false,
  }) {
    final msg = photos[index];
    return GestureDetector(
      key: Key('chat-album-tile-$index'),
      onTap: () => onTapPhoto(index),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: SizedBox(
          height: height,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _ChatPhotoImage(message: msg, fetchBytes: fetchBytes),
              if (overflowLabel != null)
                Container(
                  color: Colors.black.withValues(alpha: 0.52),
                  alignment: Alignment.center,
                  child: Text(
                    overflowLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (showTimeBadge && msg.time.isNotEmpty)
                Positioned(
                  right: 6,
                  bottom: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      msg.time,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = photos.first;
    final last = photos.last;
    final fromMe = first.fromMe;
    final caption = last.text.trim();
    final anyPending = photos.any((p) => p.pending);
    final bubbleWidth = math.min(
      MediaQuery.sizeOf(context).width * 0.72,
      268.0,
    );

    Widget grid;
    if (photos.length == 2) {
      grid = Row(
        children: [
          Expanded(child: _tile(0, height: 136)),
          const SizedBox(width: 3),
          Expanded(
            child: _tile(1, height: 136, showTimeBadge: caption.isEmpty),
          ),
        ],
      );
    } else if (photos.length == 3) {
      grid = Column(
        children: [
          SizedBox(width: double.infinity, child: _tile(0, height: 132)),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(child: _tile(1, height: 106)),
              const SizedBox(width: 3),
              Expanded(
                child: _tile(2, height: 106, showTimeBadge: caption.isEmpty),
              ),
            ],
          ),
        ],
      );
    } else {
      final extra = photos.length - 4;
      grid = Column(
        children: [
          Row(
            children: [
              Expanded(child: _tile(0, height: 112)),
              const SizedBox(width: 3),
              Expanded(child: _tile(1, height: 112)),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Expanded(child: _tile(2, height: 112)),
              const SizedBox(width: 3),
              Expanded(
                child: _tile(
                  3,
                  height: 112,
                  overflowLabel: extra > 0 ? '+$extra' : null,
                  showTimeBadge: caption.isEmpty && extra == 0,
                ),
              ),
            ],
          ),
        ],
      );
    }

    return Padding(
      padding: EdgeInsets.only(
        top: isFirstInGroup ? 6 : 1.5,
        bottom: isLastInGroup ? 4 : 1.5,
      ),
      child: Align(
        alignment: fromMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Column(
          crossAxisAlignment: fromMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            Container(
              key: const Key('chat-photo-album'),
              width: bubbleWidth,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: fromMe ? _blue : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: fromMe
                    ? null
                    : Border.all(color: _line.withValues(alpha: 0.6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  grid,
                  if (caption.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 7, 8, 5),
                      child: Text(
                        caption,
                        style: TextStyle(
                          color: fromMe ? Colors.white : _ink,
                          fontFamily: 'InstrumentSans',
                          fontSize: 13.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (isLastInGroup && (showDelivered || anyPending))
              Padding(
                padding: const EdgeInsets.only(top: 3, right: 4),
                child: Text(
                  anyPending
                      ? 'Sending photos · ${last.time}'
                      : 'Delivered · ${last.time}',
                  style: const TextStyle(
                    fontFamily: 'InstrumentSans',
                    color: _mute,
                    fontSize: 10,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WhatsAppAttachmentTray extends StatelessWidget {
  const _WhatsAppAttachmentTray({
    required this.onPhotos,
    required this.onCamera,
    required this.onDocument,
  });

  final VoidCallback onPhotos;
  final VoidCallback onCamera;
  final VoidCallback onDocument;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('messages-attachment-sheet'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _line.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B1C30).withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _TrayOptionButton(
                key: const Key('message-attach-gallery'),
                label: 'Photos',
                icon: Icons.photo_library_rounded,
                color: _blue,
                onTap: onPhotos,
              ),
              _TrayOptionButton(
                key: const Key('message-attach-camera'),
                label: 'Camera',
                icon: Icons.photo_camera_rounded,
                color: const Color(0xFF3A3A3C),
                onTap: onCamera,
              ),
              _TrayOptionButton(
                key: const Key('message-attach-file'),
                label: 'Document',
                icon: Icons.description_rounded,
                color: const Color(0xFF007C91),
                onTap: onDocument,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrayOptionButton extends StatelessWidget {
  const _TrayOptionButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: color, size: 26),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: const TextStyle(
                fontFamily: 'InstrumentSans',
                color: _ink,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _MessagesCompactHeader extends StatelessWidget {
  const _MessagesCompactHeader({
    required this.partnerName,
    required this.partnerRole,
    required this.initials,
    required this.color,
    required this.collapsed,
    required this.profileInitial,
    required this.unreadCount,
    required this.onToggleContact,
    required this.onInfo,
    this.profilePhotoUrl,
    this.api,
    this.onNotifications,
    this.onProfile,
  });

  final String partnerName;
  final String partnerRole;
  final String initials;
  final Color color;
  final bool collapsed;
  final String profileInitial;
  final String? profilePhotoUrl;
  final MobileApi? api;
  final int unreadCount;
  final VoidCallback onToggleContact;
  final VoidCallback onInfo;
  final VoidCallback? onNotifications;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.only(top: topPad + (collapsed ? 8 : 16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(collapsed ? 16 : 24),
        ),
        border: Border(bottom: BorderSide(color: _line.withValues(alpha: 0.6))),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0B1C30),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!collapsed)
            Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Text(
                                      'Messages',
                                      style: TextStyle(
                                        fontFamily: 'Jost',
                                        color: _ink,
                                        fontSize: 24,
                                        fontWeight: FontWeight.w600,
                                        height: 1.2,
                                        letterSpacing: -0.2,
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    '2 contacts · Tap person to switch',
                                    key: Key('messages-header-subtitle'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      color: _mute,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Material(
                                  color: const Color(0xFFF7F7FA),
                                  shape: CircleBorder(
                                    side: BorderSide(
                                      color: _line.withValues(alpha: 0.8),
                                    ),
                                  ),
                                  child: InkWell(
                                    onTap: onNotifications,
                                    customBorder: const CircleBorder(),
                                    child: const SizedBox(
                                      width: 36,
                                      height: 36,
                                      child: Icon(
                                        Icons.notifications_outlined,
                                        size: 19,
                                        color: _ink,
                                      ),
                                    ),
                                  ),
                                ),
                                if (unreadCount > 0)
                                  Positioned(
                                    top: -3,
                                    right: -3,
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        minWidth: 16,
                                        minHeight: 16,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                      ),
                                      decoration: const BoxDecoration(
                                        color: _red,
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        unreadCount > 99
                                            ? '99+'
                                            : '$unreadCount',
                                        style: const TextStyle(
                                          fontFamily: 'InstrumentSans',
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 6),
                            InkWell(
                              onTap: onProfile,
                              customBorder: const CircleBorder(),
                              child: StudentAvatar(
                                initial: profileInitial,
                                photoUrl: profilePhotoUrl,
                                api: api,
                                size: 36,
                                backgroundColor: _blue,
                                textColor: Colors.white,
                                fontSize: 14,
                                fontFamily: 'InstrumentSans',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: _line.withValues(alpha: 0.45),
                        ),
                      ],
                    ),
                  ),
          Padding(
            padding: EdgeInsets.fromLTRB(14, collapsed ? 2 : 6, 20, 10),
            child: Row(
              children: [
                Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      key: const Key('messages-contact-toggle'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: onToggleContact,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                CircleAvatar(
                                  radius: 19,
                                  backgroundColor: color,
                                  foregroundColor: Colors.white,
                                  child: Text(
                                    initials,
                                    style: const TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Positioned(
                                  right: -1,
                                  bottom: -1,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: _green,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          partnerName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'Jost',
                                            color: _ink,
                                            fontSize: 16,
                                            fontWeight: FontWeight.w600,
                                            height: 1.2,
                                            letterSpacing: -0.1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.unfold_more_rounded,
                                        size: 16,
                                        color: _mute,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    partnerRole,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'InstrumentSans',
                                      color: _mute,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _ConversationActionButton(
                  key: const Key('messages-contact-info'),
                  tooltip: 'Contact information',
                  icon: Icons.info_outline_rounded,
                  color: _mute,
                  onPressed: onInfo,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConversationActionButton extends StatelessWidget {
  const _ConversationActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: const Color(0xFFF7F7FA),
      foregroundColor: color,
      fixedSize: const Size(34, 34),
      padding: EdgeInsets.zero,
    ),
    icon: Icon(icon, size: 18),
  );
}

class _MessageEmptyState extends StatelessWidget {
  const _MessageEmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFE5F0FF),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                color: _blue,
                size: 25,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'No messages yet',
              style: TextStyle(
                fontFamily: 'Jost',
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Send a message to start the conversation.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'InstrumentSans',
                color: _mute,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _chatInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  final initials = parts.take(2).map((part) => part[0].toUpperCase()).join();
  return initials.isEmpty ? '?' : initials;
}

class DayOffSheet extends StatefulWidget {
  const DayOffSheet({
    required this.api,
    this.initialDate,
    this.initialType,
    super.key,
  });

  final MobileApi api;
  final DateTime? initialDate;
  final String? initialType;

  @override
  State<DayOffSheet> createState() => _DayOffSheetState();
}

class _DayOffSheetState extends State<DayOffSheet> {
  final _noteController = TextEditingController();
  late DateTime _date = widget.initialDate ?? DateTime.now();
  late String _type = widget.initialType ?? 'Leave';
  XFile? _mcFile;
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(
        today.year,
        today.month,
        today.day,
      ).subtract(const Duration(days: 30)),
      lastDate: DateTime(
        today.year,
        today.month,
        today.day,
      ).add(const Duration(days: 60)),
    );
    if (selected != null && mounted) setState(() => _date = selected);
  }

  Future<void> _pickMc() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
      );
      if (picked == null || !mounted) return;
      final size = await picked.length();
      if (!mounted) return;
      if (size != null && size > 2 * 1024 * 1024) {
        setState(() => _error = 'Choose a file smaller than 2 MB.');
        return;
      }
      final xfile = picked.xFile;
      setState(() {
        _mcFile = xfile;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          error,
          fallback: 'Could not select the MC file.',
        ),
      );
    }
  }

  Future<void> _save() async {
    if (_type != 'MC' && _noteController.text.trim().isEmpty) {
      setState(() => _error = 'Please write a short reason.');
      return;
    }
    if (_type == 'MC' && _mcFile == null) {
      setState(() => _error = 'Please upload your MC (photo or PDF).');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final response = await widget.api.saveDayOff(
        type: _type,
        date:
            '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}',
        note: _noteController.text,
        mcFile: _type == 'MC' ? _mcFile : null,
      );
      if (mounted) Navigator.of(context).pop(response);
    } on MobileApiException catch (error) {
      if (!mounted) return;
      final msg = sanitizeErrorText(error.message);
      setState(() {
        _saving = false;
        _error = msg;
      });
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Could not save day off',
          message: msg,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(
        error,
        fallback: 'Could not save this day off. Please try again.',
      );
      setState(() {
        _saving = false;
        _error = msg;
      });
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Could not save day off',
          message: msg,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        '${_date.day.toString().padLeft(2, '0')}/${_date.month.toString().padLeft(2, '0')}/${_date.year}';
    final isMc = _type == 'MC';
    final isHoliday = _type == 'Public holiday';
    final badgeBg = isMc
        ? const Color(0xFFFFDAD6)
        : isHoliday
        ? const Color(0xFFDDFBE5)
        : const Color(0xFFEDEDF2);
    final badgeFg = isMc
        ? const Color(0xFF93000A)
        : isHoliday
        ? _green
        : _blue;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Container(
          key: const Key('day-off-card'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: _line.withValues(alpha: 0.65)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x220B1C30),
                blurRadius: 34,
                spreadRadius: -4,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.event_busy_rounded,
                        size: 18,
                        color: badgeFg,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Mark a day off',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: _ink,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close day off form',
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        foregroundColor: _mute,
                        fixedSize: const Size(32, 32),
                        padding: EdgeInsets.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 19),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _DayOffTypePill(
                      label: 'MC',
                      selected: _type == 'MC',
                      activeColor: _red,
                      onTap: () => setState(() {
                        _type = 'MC';
                        _error = null;
                      }),
                    ),
                    _DayOffTypePill(
                      label: 'Leave',
                      selected: _type == 'Leave',
                      activeColor: _blue,
                      onTap: () => setState(() {
                        _type = 'Leave';
                        _error = null;
                      }),
                    ),
                    _DayOffTypePill(
                      label: 'Public holiday',
                      selected: _type == 'Public holiday',
                      activeColor: _green,
                      onTap: () => setState(() {
                        _type = 'Public holiday';
                        _error = null;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text(
                  'Date',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                InkWell(
                  onTap: _saving ? null : _selectDate,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: _blue, width: 1.25),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            dateLabel,
                            style: const TextStyle(
                              color: _ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                          color: _mute,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  isMc ? 'Reason (optional)' : 'Reason',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 5),
                TextField(
                  controller: _noteController,
                  maxLength: 255,
                  maxLines: 1,
                  decoration: InputDecoration(
                    hintText: 'e.g. fever, family matter, Hari Raya',
                    hintStyle: TextStyle(
                      color: _mute.withValues(alpha: 0.8),
                      fontSize: 14,
                    ),
                    counterText: '',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    filled: true,
                    fillColor: _card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: _line.withValues(alpha: 0.85),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: _line.withValues(alpha: 0.85),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _blue, width: 1.4),
                    ),
                  ),
                ),
                if (isMc) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Attach your MC certificate',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  CustomPaint(
                    painter: _DashedRRectPainter(
                      color: _blue.withValues(alpha: 0.48),
                      radius: 14,
                    ),
                    child: InkWell(
                      onTap: _saving ? null : _pickMc,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F7FA).withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: _card,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: _line.withValues(alpha: 0.65),
                                ),
                              ),
                              child: const Icon(
                                Icons.attach_file_rounded,
                                size: 18,
                                color: _blue,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _mcFile?.name ?? 'Choose a photo or PDF',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    _mcFile != null
                                        ? 'Attached · tap to replace'
                                        : 'Up to 2 MB',
                                    style: const TextStyle(
                                      color: _mute,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(
                              Icons.upload_rounded,
                              size: 18,
                              color: _blue,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Only you, your lecturer, your company supervisor and the administrator can open it.',
                    style: TextStyle(color: _mute, fontSize: 11, height: 1.35),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(
                      color: _red,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _ink,
                        backgroundColor: _card,
                        side: BorderSide(color: _line.withValues(alpha: 0.85)),
                        minimumSize: const Size(0, 42),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: const StadiumBorder(),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      child: const Text('Close'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: _blue,
                          foregroundColor: Colors.white,
                          minimumSize: const Size.fromHeight(42),
                          elevation: 0,
                          shape: const StadiumBorder(),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        child: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DayOffTypePill extends StatelessWidget {
  const _DayOffTypePill({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? activeColor : _card,
      borderRadius: BorderRadius.circular(999),
      elevation: selected ? 1 : 0,
      shadowColor: const Color(0x22000000),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: selected
                ? null
                : Border.all(color: _line.withValues(alpha: 0.75)),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _ink,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedRRectPainter extends CustomPainter {
  const _DashedRRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.1
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _DraftAttachment {
  const _DraftAttachment({
    required this.name,
    this.upload,
    this.fromCalendar = false,
    this.previewUrl,
    this.sourceCalendarDate,
    this.sourceCalendarImageId,
    this.sourceCalendarUrl,
  });

  final String name;
  final MobileUpload? upload;
  final bool fromCalendar;
  final String? previewUrl;
  final String? sourceCalendarDate;
  final int? sourceCalendarImageId;
  final String? sourceCalendarUrl;

  bool get isLoading => upload == null && previewUrl != null;
}

class NewEntrySheet extends StatefulWidget {
  const NewEntrySheet({
    required this.api,
    required this.plan,
    this.initialDate,
    this.initialWeek,
    this.entry,
    this.initialAiFocus = false,
    this.initialRole = '',
    super.key,
  });

  final MobileApi api;
  final LogbookPlan plan;
  final DateTime? initialDate;
  final int? initialWeek;
  final LogbookEntry? entry;
  final bool initialAiFocus;
  final String initialRole;

  @override
  State<NewEntrySheet> createState() => _NewEntrySheetState();
}

class _NewEntrySheetState extends State<NewEntrySheet> {
  final _controller = TextEditingController();
  final _roleController = TextEditingController();
  final _bgController = TextEditingController();
  final _descriptionFocusNode = FocusNode();
  final List<_DraftAttachment> _attachments = [];
  late List<LogbookAttachment> _existingAttachments;
  late DateTime _selectedDate;
  late int _manualWeek;
  bool _aiConsent = false;
  bool _highlightConsentWarning = false;
  String? _feedbackMessage;
  String _feedbackTone = 'info';
  bool _saving = false;
  bool _requestingAi = false;
  bool _mergingCalendar = false;

  static const _surfaceLow = Color(0xFFF7F7FA);
  static const _surfaceContainer = Color(0xFFEDEDF2);
  static const _amber = Color(0xFF9E4700);
  static const _amberContainer = Color(0xFFFFE5CC);
  static const _onAmberContainer = Color(0xFF331500);

  @override
  void initState() {
    super.initState();
    _selectedDate = widget.entry?.date ?? widget.initialDate ?? DateTime.now();
    _controller.text = widget.entry?.description ?? '';
    _roleController.text = widget.initialRole.trim();
    _manualWeek = (widget.entry?.week ?? widget.initialWeek ?? 1)
        .clamp(1, 52)
        .toInt();
    _existingAttachments = List<LogbookAttachment>.from(
      widget.entry?.attachments ?? const [],
    );
    _aiConsent = widget.initialAiFocus;
  }

  @override
  void dispose() {
    _controller.dispose();
    _roleController.dispose();
    _bgController.dispose();
    _descriptionFocusNode.dispose();
    super.dispose();
  }

  int get _totalAttachmentCount =>
      _existingAttachments.length + _attachments.length;

  void _setFeedback(String message, {String tone = 'info'}) {
    setState(() {
      _feedbackMessage = message;
      _feedbackTone = tone;
    });
  }

  void _clearFeedback() {
    if (_feedbackMessage == null && !_highlightConsentWarning) return;
    setState(() {
      _feedbackMessage = null;
      _highlightConsentWarning = false;
    });
  }

  String _formatSlashDate(DateTime date) {
    final dd = date.day.toString().padLeft(2, '0');
    final mm = date.month.toString().padLeft(2, '0');
    return '$dd/$mm/${date.year}';
  }

  Future<void> _pickAttachments() async {
    if (_totalAttachmentCount >= 5 || _saving) return;
    await _showAttachmentSourceSheet();
  }

  Future<void> _showAttachmentSourceSheet() async {
    final source = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Add attachment',
                style: TextStyle(
                  fontFamily: 'Jost',
                  color: _ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Up to ${5 - _totalAttachmentCount} more ${5 - _totalAttachmentCount == 1 ? 'file' : 'files'} · max 10 MB each',
                style: const TextStyle(color: _mute, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _EntryAttachSourceTile(
                      key: const Key('entry-attach-photos'),
                      icon: Icons.photo_library_rounded,
                      label: 'Photos',
                      color: _blue,
                      onTap: () => Navigator.pop(sheetCtx, 'photos'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _EntryAttachSourceTile(
                      key: const Key('entry-attach-camera'),
                      icon: Icons.camera_alt_rounded,
                      label: 'Camera',
                      color: const Color(0xFFD93025),
                      onTap: () => Navigator.pop(sheetCtx, 'camera'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _EntryAttachSourceTile(
                      key: const Key('entry-attach-files'),
                      icon: Icons.description_rounded,
                      label: 'Files',
                      color: _purple,
                      onTap: () => Navigator.pop(sheetCtx, 'files'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || source == null) return;

    final picker = ChatMediaPicker.resolve();
    try {
      final List<StagedChatMedia> picked;
      if (source == 'photos') {
        picked = await picker.pickMultiPhotos();
      } else if (source == 'camera') {
        final photo = await picker.capturePhoto();
        picked = photo == null ? const [] : [photo];
      } else {
        picked = await picker.pickDocuments();
      }
      if (!mounted || picked.isEmpty) return;
      _appendPickedMedia(picked);
    } catch (error) {
      if (mounted) {
        _setFeedback(
          friendlyErrorMessage(
            error,
            fallback: 'Could not select attachments.',
          ),
          tone: 'warning',
        );
      }
    }
  }

  void _appendPickedMedia(List<StagedChatMedia> picked) {
    final filtered = ChatMediaPicker.filterMaxSize(picked);
    if (filtered.skippedOversized.isNotEmpty) {
      _setFeedback(
        '${filtered.skippedOversized.first} is larger than 10 MB.',
        tone: 'warning',
      );
    }
    if (filtered.accepted.isEmpty) return;

    final remaining = 5 - _totalAttachmentCount;
    if (remaining <= 0) {
      _setFeedback('You can attach up to 5 files total.', tone: 'warning');
      return;
    }

    var added = 0;
    for (final item in filtered.accepted.take(remaining)) {
      if (item.bytes.isEmpty) {
        _setFeedback('Could not read ${item.name}.', tone: 'warning');
        continue;
      }
      _attachments.add(
        _DraftAttachment(
          name: item.name,
          upload: MobileUpload(name: item.name, bytes: item.bytes),
        ),
      );
      added++;
    }

    if (filtered.accepted.length > remaining) {
      _setFeedback('You can attach up to 5 files total.', tone: 'warning');
    } else if (added > 0 && filtered.skippedOversized.isEmpty) {
      _clearFeedback();
    }
    if (mounted) setState(() {});
  }

  Future<void> _removeExistingAttachment(LogbookAttachment att) async {
    final entryId = widget.entry?.id;
    if (entryId == null) return;
    final idx = _existingAttachments.indexWhere((a) => a.id == att.id);
    if (idx == -1) return;
    setState(() => _existingAttachments.removeAt(idx));
    try {
      await widget.api.deleteLogbookAttachment(
        entryId: entryId,
        attachmentId: att.id,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _existingAttachments.insert(idx, att));
      _setFeedback(
        friendlyErrorMessage(
          error,
          fallback: 'Could not remove ${att.name}.',
        ),
        tone: 'warning',
      );
    }
  }

  Future<void> _pickDate() async {
    if (widget.entry != null) return;
    final today = DateTime.now();
    final firstDate = widget.plan.startDate ?? DateTime(2000);
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isAfter(today) ? today : _selectedDate,
      firstDate: firstDate.isAfter(today) ? today : firstDate,
      lastDate: today,
    );
    if (selected != null && mounted) {
      setState(() => _selectedDate = selected);
    }
  }

  int _weekForDate(DateTime date) {
    final start = widget.plan.startDate;
    if (start == null) return _manualWeek;
    final monday = date.subtract(Duration(days: date.weekday - 1));
    final startMonday = start.subtract(Duration(days: start.weekday - 1));
    final week = monday.difference(startMonday).inDays ~/ 7 + 1;
    return week < 1 ? 1 : week;
  }

  Future<void> _openGuidedEntry() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _GuidedEntrySheet(
        confirmReplace: _controller.text.trim().isNotEmpty,
      ),
    );
    if (!mounted || result == null || result.trim().isEmpty) return;
    _controller.text = result.trim();
    _descriptionFocusNode.requestFocus();
    _clearFeedback();
  }

  Future<void> _requestAiHelp() async {
    if (!_aiConsent) {
      setState(() {
        _highlightConsentWarning = true;
        _feedbackTone = 'warning';
        _feedbackMessage =
            'Tick the AI permission checkbox above before using AI Help.';
      });
      return;
    }

    if (_controller.text.trim().isEmpty &&
        _attachments.isEmpty &&
        _existingAttachments.isEmpty) {
      _setFeedback(
        'Add notes or attach a file before requesting AI Help.',
        tone: 'warning',
      );
      return;
    }

    setState(() {
      _requestingAi = true;
      _highlightConsentWarning = false;
    });
    try {
      final uploads = <MobileUpload>[
        for (final item in _attachments) ?item.upload,
      ];
      for (final existing in _existingAttachments) {
        if (uploads.length >= 5) break;
        if (existing.url.trim().isEmpty) continue;
        try {
          final bytes = await widget.api.attachmentBytes(existing.url);
          if (bytes.isNotEmpty) {
            uploads.add(MobileUpload(name: existing.name, bytes: bytes));
          }
        } catch (_) {}
      }
      final result = await widget.api.aiHelp(
        description: _controller.text.trim(),
        activityDate: _dateKey(_selectedDate),
        weekNo: _weekForDate(_selectedDate),
        role: _roleController.text.trim(),
        background: _bgController.text.trim(),
        useFile: true,
        attachments: uploads.take(5).toList(),
      );
      final suggestion = result['text'];
      if (suggestion is String && mounted) {
        _controller.text = suggestion;
        _clearFeedback();
      }
    } catch (error) {
      if (mounted) {
        unawaited(
          showAppStatusDialog(
            context,
            tone: AppStatusTone.error,
            title: 'AI Help Unavailable',
            message: friendlyErrorMessage(
              error,
              fallback: 'Could not generate a draft right now. Please try again.',
            ),
            onRetry: _requestAiHelp,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _requestingAi = false);
    }
  }

  Future<void> _mergeFromCalendar() async {
    if (_mergingCalendar || _saving) return;
    setState(() => _mergingCalendar = true);

    try {
      final dayEntry = await widget.api.calendarDay(_selectedDate);
      if (!mounted) return;

      final itemsToMerge = <String>[];
      final seenText = <String>{};
      void pushText(String? raw) {
        final clean = (raw ?? '').trim();
        if (clean.isEmpty) return;
        final norm = clean.toLowerCase();
        if (seenText.add(norm)) itemsToMerge.add(clean);
      }

      final rawNote = dayEntry['note'];
      if (rawNote is String) {
        pushText(rawNote);
      } else if (rawNote is Map) {
        pushText(rawNote['body'] as String? ?? rawNote['text'] as String?);
      }

      for (final rawTask in dayEntry['tasks'] as List<dynamic>? ?? const []) {
        if (rawTask is! Map) continue;
        pushText(rawTask['title'] as String? ?? rawTask['text'] as String?);
      }

      for (final rawItem
          in dayEntry['timeline'] as List<dynamic>? ?? const []) {
        if (rawItem is! Map) continue;
        final title = (rawItem['title'] as String? ?? '').trim();
        final body = (rawItem['body'] as String? ?? '').trim();
        if (title.isNotEmpty && body.isNotEmpty) {
          pushText('$title: $body');
        } else {
          pushText(title.isNotEmpty ? title : body);
        }
      }

      final calImages = <({String name, String url, int? id})>[];
      final seenImgNames = <String>{};
      void pushImage(dynamic rawImg) {
        if (rawImg is! Map) return;
        final url = (rawImg['url'] as String? ?? '').trim();
        if (url.isEmpty) return;
        final name = (rawImg['name'] as String? ?? 'calendar-attachment.png')
            .trim();
        final rawId = rawImg['id'];
        final id = rawId is num ? rawId.toInt() : null;
        if (seenImgNames.add(name.toLowerCase())) {
          calImages.add((name: name, url: url, id: id));
        }
      }

      for (final rawImg in dayEntry['images'] as List<dynamic>? ?? const []) {
        pushImage(rawImg);
      }
      for (final rawItem
          in dayEntry['timeline'] as List<dynamic>? ?? const []) {
        if (rawItem is Map && rawItem['image'] != null) {
          pushImage(rawItem['image']);
        }
      }

      final calendarDate =
          '${_selectedDate.year}-${_selectedDate.month.toString().padLeft(2, '0')}-${_selectedDate.day.toString().padLeft(2, '0')}';
      final calendarImageIds = {
        for (final image in calImages)
          if (image.id != null) image.id!,
      };
      final calendarImageUrls = {for (final image in calImages) image.url};
      final calendarImageNames = {
        for (final image in calImages) image.name.toLowerCase(),
      };
      _attachments.removeWhere((attachment) {
        if (!attachment.fromCalendar) return false;
        if (attachment.sourceCalendarDate == null) {
          return !calendarImageNames.contains(attachment.name.toLowerCase());
        }
        if (attachment.sourceCalendarDate != calendarDate) return false;
        final sourceId = attachment.sourceCalendarImageId;
        return sourceId != null
            ? !calendarImageIds.contains(sourceId)
            : !calendarImageUrls.contains(attachment.sourceCalendarUrl);
      });

      if (itemsToMerge.isEmpty && calImages.isEmpty) {
        _setFeedback(
          'No calendar notes, tasks, or attachments found for this day.',
          tone: 'warning',
        );
        return;
      }

      final existingLines = _controller.text
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final existingNorm = existingLines
          .map((l) => l.replaceFirst(RegExp(r'^\d+\.\s*'), '').toLowerCase())
          .toSet();

      var addedTextCount = 0;
      for (final item in itemsToMerge) {
        if (existingNorm.add(item.toLowerCase())) {
          existingLines.add('${existingLines.length + 1}. $item');
          addedTextCount++;
        }
      }
      if (addedTextCount > 0) {
        _controller.text = existingLines.join('\n');
      }

      final currentNames = <String>{
        for (final a in _existingAttachments) a.name.toLowerCase(),
        for (final a in _attachments) a.name.toLowerCase(),
      };
      final availableSlots = (5 - _totalAttachmentCount).clamp(0, 5);
      final imagesToLoad = calImages
          .where((image) => !currentNames.contains(image.name.toLowerCase()))
          .take(availableSlots)
          .toList();
      final pendingImages =
          <({
            ({String name, String url, int? id}) image,
            _DraftAttachment draft,
          })>[];
      setState(() {
        for (final image in imagesToLoad) {
          final draft = _DraftAttachment(
            name: image.name,
            fromCalendar: true,
            previewUrl: image.url,
            sourceCalendarDate: calendarDate,
            sourceCalendarImageId: image.id,
            sourceCalendarUrl: image.url,
          );
          _attachments.add(draft);
          pendingImages.add((image: image, draft: draft));
        }
      });

      var failedAttachmentCount = 0;
      var addedAttCount = 0;
      await Future.wait(
        pendingImages.map((pending) async {
          try {
            final bytes = await widget.api.attachmentBytes(pending.image.url);
            if (!mounted) return;
            setState(() {
              final index = _attachments.indexOf(pending.draft);
              if (index < 0) return;
              if (bytes.isEmpty) {
                _attachments.removeAt(index);
                failedAttachmentCount++;
                return;
              }
              _attachments[index] = _DraftAttachment(
                name: pending.image.name,
                upload: MobileUpload(name: pending.image.name, bytes: bytes),
                fromCalendar: true,
                sourceCalendarDate: calendarDate,
                sourceCalendarImageId: pending.image.id,
                sourceCalendarUrl: pending.image.url,
              );
              addedAttCount++;
            });
          } catch (_) {
            failedAttachmentCount++;
            if (!mounted) return;
            setState(() => _attachments.remove(pending.draft));
          }
        }),
      );
      if (!mounted) return;

      final dateLabel =
          '${_selectedDate.day.toString().padLeft(2, '0')} ${_shortMonthName(_selectedDate.month)}';
      if (addedTextCount == 0 && addedAttCount == 0) {
        _setFeedback(
          failedAttachmentCount > 0
              ? 'Calendar text was already merged, but $failedAttachmentCount attachment${failedAttachmentCount == 1 ? '' : 's'} could not be loaded.'
              : 'Calendar notes, tasks, and attachments for $dateLabel are already merged.',
          tone: failedAttachmentCount > 0 ? 'warning' : 'info',
        );
      } else {
        final parts = <String>[
          if (addedTextCount > 0)
            '$addedTextCount ${addedTextCount == 1 ? 'note/task' : 'notes & tasks'}',
          if (addedAttCount > 0)
            '$addedAttCount ${addedAttCount == 1 ? 'attachment' : 'attachments'}',
        ];
        final attachmentWarning = failedAttachmentCount > 0
            ? ' $failedAttachmentCount attachment${failedAttachmentCount == 1 ? '' : 's'} could not be loaded.'
            : '';
        _setFeedback(
          'Merged ${parts.join(' and ')} from Calendar ($dateLabel).$attachmentWarning',
          tone: failedAttachmentCount > 0 ? 'warning' : 'success',
        );
      }
    } catch (error) {
      if (mounted) {
        unawaited(
          showAppStatusDialog(
            context,
            tone: AppStatusTone.error,
            title: 'Could not load Calendar',
            message: friendlyErrorMessage(
              error,
              fallback: 'Could not load Calendar.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _mergingCalendar = false);
    }
  }

  Future<void> _save() async {
    final text = _controller.text.trim();
    if (text.length < 10) {
      unawaited(
        showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'More detail needed',
          message: 'Write at least 10 characters before saving.',
        ),
      );
      return;
    }

    final weekNo = _weekForDate(_selectedDate);
    final uploads = <MobileUpload>[
      for (final item in _attachments) ?item.upload,
    ];
    setState(() => _saving = true);
    try {
      final JsonMap response;
      if (widget.entry?.id case final int id) {
        response = await widget.api.updateLogbook(
          id: id,
          date: _dateKey(_selectedDate),
          weekNo: weekNo,
          description: text,
          attachments: uploads,
        );
      } else {
        response = await widget.api.createLogbook(
          date: _dateKey(_selectedDate),
          weekNo: weekNo,
          description: text,
          attachments: uploads,
        );
      }
      if (!mounted) return;
      final data = response['data'];
      final savedEntry = data is Map
          ? LogbookEntry.fromJson(Map<String, dynamic>.from(data))
          : LogbookEntry(
              id: widget.entry?.id,
              date: _selectedDate,
              week: weekNo,
              description: text,
              status: EntryStatus.waiting,
              editable: true,
              attachments: [
                ..._existingAttachments,
                for (var i = 0; i < uploads.length; i++)
                  LogbookAttachment(
                    id: -(i + 1),
                    name: uploads[i].name,
                    url: '',
                    kind: _inferAttachmentKind(uploads[i].name),
                  ),
              ],
              feedback: widget.entry?.feedback ?? const [],
            );
      Navigator.of(context).pop(savedEntry);
    } catch (error) {
      if (mounted) {
        setState(() => _saving = false);
        await showAppStatusDialog(
          context,
          tone: AppStatusTone.error,
          title: 'Could not save entry',
          message: friendlyErrorMessage(
            error,
            fallback: 'Please check your connection and try again.',
          ),
          onRetry: _save,
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final topInset = MediaQuery.paddingOf(context).top;
    final weekNo = _weekForDate(_selectedDate);

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: GestureDetector(
        key: const Key('entry-sheet-dismiss-area'),
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height - topInset - 12,
          ),
          decoration: const BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    margin: const EdgeInsets.only(top: 2),
                    decoration: BoxDecoration(
                      color: _surfaceContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.edit_note_rounded,
                      color: _blue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.entry == null
                              ? 'New logbook entry'
                              : 'Edit logbook entry',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const Text(
                          'One entry per working day. Pick the day, write your work, and attach files.',
                          style: TextStyle(
                            color: _mute,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: _surfaceLow,
                      foregroundColor: _mute,
                      fixedSize: const Size(36, 36),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Date of Training',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        InkWell(
                          key: const Key('entry-date-picker'),
                          onTap: _saving ? null : _pickDate,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 40),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: _surfaceLow,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _line.withValues(alpha: 0.8),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _formatSlashDate(_selectedDate),
                                    style: const TextStyle(
                                      color: _ink,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 16,
                                  color: _mute,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Week',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: _surfaceLow,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _line.withValues(alpha: 0.4),
                            ),
                          ),
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Belongs to Week $weekNo',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _mute,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatLongDate(_selectedDate)} · Week $weekNo',
                key: const Key('logbook-entry-date-label'),
                style: const TextStyle(color: _mute, fontSize: 11),
              ),
              if (widget.plan.startDate == null) ...[
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _manualWeek.clamp(1, 52).toInt(),
                  decoration: const InputDecoration(
                    labelText: 'Internship week',
                  ),
                  items: [
                    for (var week = 1; week <= 52; week++)
                      DropdownMenuItem(value: week, child: Text('Week $week')),
                  ],
                  onChanged: widget.entry == null
                      ? (week) {
                          if (week != null) setState(() => _manualWeek = week);
                        }
                      : null,
                ),
              ],
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(
                  text: 'Your role at the company ',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    TextSpan(
                      text: '(for AI Help wording)',
                      style: TextStyle(
                        color: _mute,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const Key('entry-role-field'),
                controller: _roleController,
                decoration: _sheetFieldDecoration(hintText: 'e.g. Developer'),
              ),
              const SizedBox(height: 14),
              Text.rich(
                TextSpan(
                  text: 'Other background ',
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  children: [
                    TextSpan(
                      text: '(optional team or project)',
                      style: TextStyle(
                        color: _mute,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              TextField(
                key: const Key('entry-bg-field'),
                controller: _bgController,
                decoration: _sheetFieldDecoration(
                  hintText: 'e.g. IT department, Software Engineering',
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'Activity Description ',
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        children: const [
                          TextSpan(
                            text: '*',
                            style: TextStyle(color: _red),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Text(
                    'Up to 10 tasks',
                    style: TextStyle(
                      color: _mute,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              InkWell(
                key: const Key('ai-consent-card'),
                onTap: () => setState(() {
                  _aiConsent = !_aiConsent;
                  if (_aiConsent) {
                    _highlightConsentWarning = false;
                    if (_feedbackTone == 'warning' &&
                        (_feedbackMessage ?? '').contains('AI permission')) {
                      _feedbackMessage = null;
                    }
                  }
                }),
                borderRadius: BorderRadius.circular(12),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _highlightConsentWarning
                        ? _amberContainer.withValues(alpha: 0.4)
                        : _surfaceLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _highlightConsentWarning
                          ? _amber
                          : _line.withValues(alpha: 0.8),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: Checkbox(
                          key: const Key('ai-consent-checkbox'),
                          value: _aiConsent,
                          activeColor: _blue,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                          onChanged: (val) => setState(() {
                            _aiConsent = val ?? false;
                            if (_aiConsent) {
                              _highlightConsentWarning = false;
                              if (_feedbackTone == 'warning' &&
                                  (_feedbackMessage ?? '').contains(
                                    'AI permission',
                                  )) {
                                _feedbackMessage = null;
                              }
                            }
                          }),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Allow AI Help to read my role & attachment to draft this entry.',
                          style: TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _SheetActionChip(
                    key: const Key('entry-ai-help-btn'),
                    icon: Icons.auto_awesome_rounded,
                    label: _requestingAi ? 'Drafting…' : 'AI Help',
                    backgroundColor: _surfaceContainer,
                    foregroundColor: _aiConsent
                        ? _blue
                        : _mute.withValues(alpha: 0.65),
                    onTap: _requestingAi || _mergingCalendar || _saving
                        ? null
                        : _requestAiHelp,
                  ),
                  _SheetActionChip(
                    key: const Key('entry-guided-btn'),
                    icon: Icons.format_list_bulleted_rounded,
                    label: 'Guided entry',
                    backgroundColor: _surfaceLow,
                    foregroundColor: _ink,
                    borderColor: _line.withValues(alpha: 0.8),
                    onTap: _saving ? null : _openGuidedEntry,
                  ),
                  _SheetActionChip(
                    key: const Key('entry-merge-calendar-btn'),
                    icon: Icons.event_note_rounded,
                    label: _mergingCalendar ? 'Merging…' : 'Merge Calendar',
                    backgroundColor: _purple.withValues(alpha: 0.1),
                    foregroundColor: _purple,
                    borderColor: _purple.withValues(alpha: 0.25),
                    onTap: _mergingCalendar || _saving
                        ? null
                        : _mergeFromCalendar,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('description-field'),
                controller: _controller,
                focusNode: _descriptionFocusNode,
                autofocus: widget.initialAiFocus,
                minLines: 4,
                maxLines: 7,
                maxLength: 3000,
                textCapitalization: TextCapitalization.sentences,
                decoration: _sheetFieldDecoration(
                  hintText: widget.initialAiFocus
                      ? 'Jot quick notes or attach evidence, then tap AI Help…'
                      : 'Detail tasks performed...',
                ),
              ),
              if (_feedbackMessage != null) ...[
                const SizedBox(height: 8),
                Container(
                  key: const Key('entry-check-feedback'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: switch (_feedbackTone) {
                      'success' => _green.withValues(alpha: 0.12),
                      'warning' => _amberContainer,
                      _ => _surfaceContainer,
                    },
                    borderRadius: BorderRadius.circular(12),
                    border: switch (_feedbackTone) {
                      'success' => Border.all(
                        color: _green.withValues(alpha: 0.25),
                      ),
                      _ => null,
                    },
                  ),
                  child: Text(
                    _feedbackMessage!,
                    style: TextStyle(
                      color: switch (_feedbackTone) {
                        'success' => _green,
                        'warning' => _onAmberContainer,
                        _ => _mute,
                      },
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              const Text(
                'Numbered or bulleted tasks are checked separately. Optional format: “I [action] [task]. I used [tool]. The result is [status].”',
                style: TextStyle(color: _mute, fontSize: 11, height: 1.35),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Bottom attachments ($_totalAttachmentCount)',
                          style: const TextStyle(
                            color: _ink,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Text(
                          'Up to 5 files total, max 10 MB each',
                          style: TextStyle(
                            color: _mute,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    key: const Key('sheet-add-file-btn'),
                    onPressed: _totalAttachmentCount >= 5 || _saving
                        ? null
                        : _pickAttachments,
                    icon: const Icon(Icons.attach_file_rounded, size: 16),
                    label: Text(
                      _totalAttachmentCount > 0 ? 'Add More' : 'Choose Files',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _surfaceContainer,
                      foregroundColor: _blue,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              if (_totalAttachmentCount > 0) ...[
                const SizedBox(height: 8),
                GridView.count(
                  padding: EdgeInsets.zero,
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 1.05,
                  children: [
                    for (final att in _existingAttachments)
                      _DraftAttachmentTile(
                        name: att.name,
                        kind: att.kind,
                        badgeLabel: null,
                        badgeColor: _blue,
                        onRemove: _saving
                            ? null
                            : () => _removeExistingAttachment(att),
                      ),
                    for (final item in _attachments)
                      _DraftAttachmentTile(
                        key: ValueKey('calendar-attachment-${item.name}'),
                        name: item.name,
                        kind: _inferAttachmentKind(item.name),
                        bytes: item.upload?.bytes,
                        previewUrl: item.previewUrl == null
                            ? null
                            : widget.api
                                  .resolveAttachmentUri(item.previewUrl!)
                                  .toString(),
                        previewHeaders: item.previewUrl == null
                            ? null
                            : widget.api.attachmentHeadersFor(item.previewUrl!),
                        isLoading: item.isLoading,
                        badgeLabel: item.isLoading
                            ? 'Loading…'
                            : item.fromCalendar
                            ? 'Calendar'
                            : 'Pending',
                        badgeColor: item.fromCalendar ? _purple : _blue,
                        onRemove: _saving || item.isLoading
                            ? null
                            : () => setState(() => _attachments.remove(item)),
                      ),
                    if (_totalAttachmentCount < 5 && !_saving)
                      Material(
                        color: _surfaceLow,
                        borderRadius: BorderRadius.circular(12),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const Key('sheet-add-more-tile'),
                          onTap: _pickAttachments,
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _blue.withValues(alpha: 0.35),
                              ),
                            ),
                            child: const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.add_photo_alternate_outlined,
                                  color: _blue,
                                  size: 22,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Add more',
                                  style: TextStyle(
                                    color: _blue,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('save-entry'),
                onPressed: _saving || _mergingCalendar ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(
                  _saving
                      ? 'Saving…'
                      : (widget.entry == null
                            ? 'Submit Entry'
                            : 'Update Entry'),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  InputDecoration _sheetFieldDecoration({
    required String hintText,
  }) => InputDecoration(
    hintText: hintText,
    hintStyle: TextStyle(color: _mute.withValues(alpha: 0.75), fontSize: 13),
    filled: true,
    fillColor: _surfaceLow,
    isDense: true,
    counterStyle: const TextStyle(color: _mute, fontSize: 10),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: _line.withValues(alpha: 0.8)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: _line.withValues(alpha: 0.8)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _blue, width: 1.5),
    ),
  );

  static String _shortMonthName(int month) => const [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ][month - 1];

  static String _inferAttachmentKind(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.pdf')) return 'pdf';
    if (lower.endsWith('.doc') || lower.endsWith('.docx')) return 'doc';
    return 'image';
  }
}

class _SheetActionChip extends StatelessWidget {
  const _SheetActionChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: borderColor == null
                ? null
                : Border.all(color: borderColor!),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: foregroundColor),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  color: foregroundColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftAttachmentTile extends StatelessWidget {
  const _DraftAttachmentTile({
    super.key,
    required this.name,
    required this.kind,
    required this.badgeLabel,
    required this.badgeColor,
    required this.onRemove,
    this.bytes,
    this.previewUrl,
    this.previewHeaders,
    this.isLoading = false,
  });

  final String name;
  final String kind;
  final String? badgeLabel;
  final Color badgeColor;
  final VoidCallback? onRemove;
  final Uint8List? bytes;
  final String? previewUrl;
  final Map<String, String>? previewHeaders;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final isPdf = kind == 'pdf';
    final isDoc = kind == 'doc';
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF7F7FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _line.withValues(alpha: 0.8)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (bytes != null && !isPdf && !isDoc)
            Image.memory(
              bytes!,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              errorBuilder: (_, _, _) => _fallbackBody(isPdf, isDoc),
            )
          else if (previewUrl != null && !isPdf && !isDoc)
            Image.network(
              previewUrl!,
              headers: previewHeaders,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
              loadingBuilder: (context, child, progress) =>
                  progress == null ? child : _fallbackBody(isPdf, isDoc),
              errorBuilder: (_, _, _) => _fallbackBody(isPdf, isDoc),
            )
          else
            _fallbackBody(isPdf, isDoc),
          if (isLoading)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.18),
                child: const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  ),
                ),
              ),
            ),
          if (badgeLabel != null)
            Positioned(
              top: 4,
              left: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  badgeLabel!,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 1,
                child: InkWell(
                  onTap: onRemove,
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 20,
                    height: 20,
                    child: Icon(Icons.close_rounded, size: 13, color: _ink),
                  ),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              color: _ink.withValues(alpha: 0.8),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fallbackBody(bool isPdf, bool isDoc) {
    return Container(
      color: isPdf
          ? const Color(0xFFFDE8E6)
          : isDoc
          ? const Color(0xFFE3EFFD)
          : const Color(0xFFECE9FC),
      alignment: Alignment.center,
      padding: const EdgeInsets.only(bottom: 18),
      child: Icon(
        isPdf
            ? Icons.picture_as_pdf_rounded
            : isDoc
            ? Icons.description_rounded
            : Icons.image_rounded,
        size: 24,
        color: isPdf
            ? const Color(0xFFB3231A)
            : isDoc
            ? const Color(0xFF0058B8)
            : const Color(0xFF4F3FB0),
      ),
    );
  }
}

class _EntryAttachSourceTile extends StatelessWidget {
  const _EntryAttachSourceTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F7FA),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(height: 8),
              Text(
                label,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _dateKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class _GuidedEntrySheet extends StatefulWidget {
  const _GuidedEntrySheet({required this.confirmReplace});

  final bool confirmReplace;

  @override
  State<_GuidedEntrySheet> createState() => _GuidedEntrySheetState();
}

class _GuidedEntrySheetState extends State<_GuidedEntrySheet> {
  static const _tools = [
    'Java',
    'PHP',
    'Laravel',
    'MySQL',
    'Figma',
    'Canva',
    'Excel',
  ];
  static const _surfaceLow = Color(0xFFF7F7FA);

  final TextEditingController _taskController = TextEditingController();
  final TextEditingController _otherToolController = TextEditingController();
  final TextEditingController _learningController = TextEditingController();
  final Set<String> _selectedTools = <String>{};
  String? _status;

  @override
  void dispose() {
    _taskController.dispose();
    _otherToolController.dispose();
    _learningController.dispose();
    super.dispose();
  }

  String _sentence(String value) {
    final cleaned = value.replaceAll(RegExp(r'[.!?]+$'), '').trim();
    return cleaned.isEmpty ? '' : '$cleaned.';
  }

  List<String> _allTools() {
    final tools = _selectedTools.toList();
    final other = _otherToolController.text.trim();
    if (other.isNotEmpty &&
        !tools.any((t) => t.toLowerCase() == other.toLowerCase())) {
      tools.add(other);
    }
    return tools;
  }

  String _cleanLesson() {
    return _learningController.text
        .trim()
        .replaceFirst(
          RegExp(r'^(?:(?:i|we)\s+)?(?:have\s+)?learned(?:\s+|$)', caseSensitive: false),
          '',
        )
        .trim();
  }

  String _buildPreviewText() {
    final lines = <String>[];
    final task = _taskController.text.trim();
    if (task.isNotEmpty) {
      lines.add('Worked on ${_sentence(task)}');
    }
    final tools = _allTools();
    if (tools.isNotEmpty) {
      lines.add('Used ${tools.join(', ')}.');
    }
    if (_status != null) {
      lines.add(switch (_status) {
        'finished' => 'Finished and verified it works.',
        'in_progress' => 'Still in progress.',
        _ => 'Currently stuck and need help with it.',
      });
    }
    final lesson = _cleanLesson();
    if (lesson.isNotEmpty) {
      lines.add('Learned ${_sentence(lesson)}');
    }
    return lines.join(' ');
  }

  Future<void> _useEntry() async {
    final draft = _buildPreviewText();
    if (draft.isEmpty || _taskController.text.trim().isEmpty || _status == null) {
      return;
    }
    if (widget.confirmReplace) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace description?'),
          content: const Text(
            'Replace the current description with this guided entry?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    Navigator.of(context).pop(draft);
  }

  InputDecoration _inputDeco(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: _mute.withValues(alpha: 0.7), fontSize: 13),
    filled: true,
    fillColor: _surfaceLow,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: _line.withValues(alpha: 0.7)),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: _line.withValues(alpha: 0.7)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _blue, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final topInset = MediaQuery.paddingOf(context).top;
    final taskDone = _taskController.text.trim().isNotEmpty;
    final toolsDone = _allTools().isNotEmpty;
    final statusDone = _status != null;
    final learningDone = _cleanLesson().isNotEmpty;
    final draft = _buildPreviewText();
    final canUse = taskDone && statusDone;

    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: GestureDetector(
        key: const Key('guided-entry-dismiss-area'),
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Container(
          key: const Key('guided-entry-sheet'),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height - topInset - 12,
          ),
          decoration: const BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Build your entry step by step',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Your choices make the draft. Nothing is guessed by a model.',
                            style: TextStyle(color: _mute, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('guided-entry-close'),
                      tooltip: 'Close guided entry',
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: _surfaceLow,
                        foregroundColor: _mute,
                        fixedSize: const Size(34, 34),
                        padding: EdgeInsets.zero,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  '1. What did you work on today?',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Name the page, feature, or task.',
                  style: TextStyle(color: _mute, fontSize: 11.5),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('guided-entry-task'),
                  controller: _taskController,
                  maxLength: 250,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDeco(
                    'Login page for the company website',
                  ).copyWith(counterText: ''),
                ),
                const SizedBox(height: 14),
                const Text(
                  '2. Which tools did you use?',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tool in _tools)
                      ChoiceChip(
                        key: Key('guided-tool-$tool'),
                        label: Text(tool),
                        selected: _selectedTools.contains(tool),
                        showCheckmark: false,
                        selectedColor: const Color(0xFFE5F0FF),
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: _selectedTools.contains(tool) ? _blue : _ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(
                          color: _selectedTools.contains(tool)
                              ? _blue
                              : _line.withValues(alpha: 0.8),
                        ),
                        onSelected: (selected) => setState(() {
                          if (selected) {
                            _selectedTools.add(tool);
                          } else {
                            _selectedTools.remove(tool);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('guided-entry-other-tool'),
                  controller: _otherToolController,
                  maxLength: 100,
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDeco(
                    'Other tool (optional)',
                  ).copyWith(counterText: ''),
                ),
                const SizedBox(height: 14),
                const Text(
                  '3. How did it go?',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final option in const [
                      ('finished', 'Finished and works'),
                      ('in_progress', 'Still in progress'),
                      ('stuck', 'Stuck, need help'),
                    ])
                      ChoiceChip(
                        key: Key('guided-status-${option.$1}'),
                        label: Text(option.$2),
                        selected: _status == option.$1,
                        showCheckmark: false,
                        selectedColor: const Color(0xFFE7F6EE),
                        backgroundColor: Colors.white,
                        labelStyle: TextStyle(
                          color: _status == option.$1 ? _green : _ink,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                        side: BorderSide(
                          color: _status == option.$1
                              ? _green
                              : _line.withValues(alpha: 0.8),
                        ),
                        onSelected: (_) =>
                            setState(() => _status = option.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text.rich(
                  TextSpan(
                    text: '4. What did you learn? ',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text: 'Optional',
                        style: TextStyle(
                          color: _mute,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const Key('guided-entry-learning'),
                  controller: _learningController,
                  maxLength: 250,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                  decoration: _inputDeco(
                    'I learned that validation also needs to happen on the server.',
                  ).copyWith(counterText: ''),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _surfaceLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _line.withValues(alpha: 0.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Your entry, written for you',
                        style: TextStyle(
                          color: _mute,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        draft.isEmpty
                            ? 'Fill in the questions to build your entry.'
                            : draft,
                        key: const Key('guided-entry-preview'),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('guided-entry-use'),
                        onPressed: canUse ? _useEntry : null,
                        icon: const Icon(Icons.check_rounded, size: 17),
                        label: const Text('Use this entry'),
                        style: FilledButton.styleFrom(
                          backgroundColor: _blue,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: Colors.white,
                          disabledForegroundColor: _mute.withValues(alpha: 0.6),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _line.withValues(alpha: 0.6)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'What your supervisor will see',
                        style: TextStyle(
                          color: _mute,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final item in [
                            ('Task', taskDone),
                            ('Tools', toolsDone),
                            ('Result', statusDone),
                            ('Learning', learningDone),
                          ])
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: item.$2
                                    ? const Color(0xFFD1FAE5)
                                    : _surfaceLow,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${item.$2 ? '✓' : '○'} ${item.$1}',
                                style: TextStyle(
                                  color: item.$2
                                      ? const Color(0xFF065F46)
                                      : _mute,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _formatLongDate(DateTime date) {
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${weekdays[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

final _uuidRegex = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

String _generateUuidV4() {
  final rng = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int start, int end) => [
    for (var i = start; i < end; i++)
      bytes[i].toRadixString(16).padLeft(2, '0'),
  ].join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
