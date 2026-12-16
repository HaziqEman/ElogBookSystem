import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'chat_media_cache_stub.dart'
    if (dart.library.io) 'chat_media_cache_io.dart'
    as disk;

/// Two-tier (L1 in-memory LRU + L2 app-support disk) cache for chat photos so
/// sent and received images stay rendered instantly like WhatsApp without
/// re-downloading across tab switches or list rebuilds.
class ChatMediaCache {
  ChatMediaCache._();

  static const int _maxMemoryEntries = 64;
  static const int _maxMemoryBytes = 40 * 1024 * 1024;

  static final LinkedHashMap<String, Uint8List> _memory =
      LinkedHashMap<String, Uint8List>();
  static int _memoryBytes = 0;
  static final Map<String, Future<Uint8List?>> _inFlight = {};

  /// Computes a JS-safe 16-hex filename key for [url] using dual 32-bit FNV-1a.
  static String _diskKey(String url) {
    var h1 = 0x811c9dc5;
    var h2 = 0x811c9dc5 ^ 0x9e3779b9;
    for (final unit in url.codeUnits) {
      h1 = _fnv32Step(h1 ^ unit);
      h2 = _fnv32Step(h2 ^ (unit + 0x51));
    }
    return '${h1.toRadixString(16).padLeft(8, '0')}'
        '${h2.toRadixString(16).padLeft(8, '0')}';
  }

  static int _fnv32Step(int value) {
    final v = value & 0xFFFFFFFF;
    final low = (v & 0xFFFF) * 0x01000193;
    final high = ((v >> 16) & 0xFFFF) * 0x01000193;
    return (low + ((high & 0xFFFF) << 16)) & 0xFFFFFFFF;
  }

  /// Synchronously returns cached bytes from L1 memory if available.
  static Uint8List? peek(String? url) {
    final key = (url ?? '').trim();
    if (key.isEmpty) return null;
    final existing = _memory.remove(key);
    if (existing == null) return null;
    _memory[key] = existing;
    return existing;
  }

  /// Stores [bytes] in L1 memory and persists asynchronously to L2 disk.
  static Future<void> put(String? url, Uint8List bytes) async {
    final key = (url ?? '').trim();
    if (key.isEmpty || bytes.isEmpty) return;
    _putMemory(key, bytes);
    if (!disableDiskForTest) {
      await disk.writeCachedChatMediaBytes(_diskKey(key), bytes);
    }
  }

  /// Returns bytes from L1 memory, L2 disk, or deduplicated [fetcher] call.
  static Future<Uint8List?> getOrFetch(
    String? url,
    Future<Uint8List> Function(String url) fetcher,
  ) {
    final key = (url ?? '').trim();
    if (key.isEmpty) return Future.value(null);

    final mem = peek(key);
    if (mem != null) return Future.value(mem);

    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = () async {
      try {
        final diskKey = _diskKey(key);
        if (!disableDiskForTest) {
          final cached = await disk.readCachedChatMediaBytes(diskKey);
          if (cached != null && cached.isNotEmpty) {
            _putMemory(key, cached);
            return cached;
          }
        }
        final fetched = await fetcher(key);
        if (fetched.isEmpty) return null;
        _putMemory(key, fetched);
        if (!disableDiskForTest) {
          await disk.writeCachedChatMediaBytes(diskKey, fetched);
        }
        return fetched;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(key);
      }
    }();

    _inFlight[key] = future;
    return future;
  }

  static void _putMemory(String key, Uint8List bytes) {
    final removed = _memory.remove(key);
    if (removed != null) _memoryBytes -= removed.length;

    _memory[key] = bytes;
    _memoryBytes += bytes.length;

    while (_memory.length > _maxMemoryEntries ||
        (_memoryBytes > _maxMemoryBytes && _memory.length > 1)) {
      final oldestKey = _memory.keys.first;
      final oldestBytes = _memory.remove(oldestKey);
      if (oldestBytes != null) _memoryBytes -= oldestBytes.length;
    }
  }

  @visibleForTesting
  static bool disableDiskForTest = false;

  @visibleForTesting
  static int get memoryEntryCount => _memory.length;

  @visibleForTesting
  static void clearMemory() {
    _memory.clear();
    _memoryBytes = 0;
    _inFlight.clear();
  }
}
