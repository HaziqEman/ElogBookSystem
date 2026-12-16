import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Directory? _cachedDir;
bool _dirLookupFailed = false;

Future<Directory?> _cacheDirectory() async {
  if (_dirLookupFailed) return null;
  if (_cachedDir != null) return _cachedDir;
  try {
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}${Platform.pathSeparator}chat_media_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    _cachedDir = dir;
    return dir;
  } catch (_) {
    _dirLookupFailed = true;
    return null;
  }
}

Future<Uint8List?> readCachedChatMediaBytes(String key) async {
  try {
    final dir = await _cacheDirectory();
    if (dir == null) return null;
    final file = File('${dir.path}${Platform.pathSeparator}$key.bin');
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    return bytes.isEmpty ? null : bytes;
  } catch (_) {
    return null;
  }
}

Future<void> writeCachedChatMediaBytes(String key, Uint8List bytes) async {
  if (bytes.isEmpty) return;
  try {
    final dir = await _cacheDirectory();
    if (dir == null) return;
    final file = File('${dir.path}${Platform.pathSeparator}$key.bin');
    await file.writeAsBytes(bytes, flush: false);
  } catch (_) {
    // Disk caching is best-effort; memory cache remains active.
  }
}

Future<void> clearCachedChatMediaDisk() async {
  try {
    final dir = await _cacheDirectory();
    if (dir != null && await dir.exists()) {
      await dir.delete(recursive: true);
      _cachedDir = null;
    }
  } catch (_) {}
}
