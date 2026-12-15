import 'dart:async';

import 'package:geolocator/geolocator.dart';

/// Location payload captured once during an on-site clock-in attempt.
class ClockInLocation {
  const ClockInLocation({
    required this.status,
    this.latitude,
    this.longitude,
    this.accuracy,
  });

  final String status;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
}

typedef ClockInLocationDetector = Future<ClockInLocation> Function();

/// Captures the student's current high-accuracy position for on-site clock-in.
///
/// Mirrors the web app's behavior: returns `denied` when permission is refused,
/// `unavailable` when location services or GPS fail, and never blocks clock-in.
Future<ClockInLocation> detectClockInLocation({
  Duration timeout = const Duration(seconds: 12),
}) async {
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return const ClockInLocation(status: 'unavailable');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return const ClockInLocation(status: 'denied');
    }

    final position = await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: timeout,
      ),
    );
    return ClockInLocation(
      status: 'shared',
      latitude: position.latitude,
      longitude: position.longitude,
      accuracy: position.accuracy,
    );
  } on PermissionDeniedException {
    return const ClockInLocation(status: 'denied');
  } catch (_) {
    return const ClockInLocation(status: 'unavailable');
  }
}

/// Formats today's attendance location status for Dashboard and Attendance UI.
String describeAttendanceLocation(
  Map<String, dynamic>? attendance, {
  required String workMode,
  required bool clockedIn,
}) {
  final effectiveMode =
      clockedIn && (attendance?['work_mode'] as String? ?? '').trim().isNotEmpty
      ? (attendance!['work_mode'] as String).trim()
      : workMode.trim();
  final isHome =
      effectiveMode.toLowerCase() == 'home' ||
      effectiveMode.toLowerCase() == 'wfh';

  if (!clockedIn) {
    return isHome
        ? 'Remote · WFH'
        : 'On-site · detects location on clock-in';
  }

  if (isHome) {
    return 'Work from home · location not collected';
  }

  final locationStatus =
      (attendance?['location_status'] as String? ?? '').trim();
  if (locationStatus == 'detecting') {
    return 'Detecting your location…';
  }

  final locationName = (attendance?['location_name'] as String? ?? '').trim();
  if (locationName.isNotEmpty) {
    return locationName;
  }

  final latitude = attendance?['latitude'];
  final longitude = attendance?['longitude'];
  if (latitude is num && longitude is num) {
    return '${latitude.toStringAsFixed(4)}, ${longitude.toStringAsFixed(4)}';
  }

  if (locationStatus == 'denied') {
    return 'Location not shared (permission denied)';
  }
  if (locationStatus == 'unavailable') {
    return 'Location unavailable';
  }
  return 'On-site · Workplace';
}

/// Computes elapsed live shift duration from ISO timestamp or local HH:mm text.
Duration computeShiftElapsed({
  String? checkInIso,
  String? checkInRaw,
  Duration currentElapsed = Duration.zero,
}) {
  final now = DateTime.now();
  if (checkInIso != null && checkInIso.trim().isNotEmpty) {
    final parsedIso = DateTime.tryParse(checkInIso.trim());
    if (parsedIso != null) {
      final diff = now.difference(parsedIso.toLocal());
      return diff.isNegative ? Duration.zero : diff;
    }
  }
  if (checkInRaw == null || checkInRaw.trim().isEmpty) {
    return currentElapsed + const Duration(seconds: 1);
  }
  final parsedFull = DateTime.tryParse(checkInRaw.trim());
  if (parsedFull != null) {
    final diff = now.difference(parsedFull.toLocal());
    return diff.isNegative ? Duration.zero : diff;
  }

  final match = RegExp(
    r'^(\d{1,2}):(\d{2})(?::(\d{2}))?',
  ).firstMatch(checkInRaw.trim());
  if (match != null) {
    final hour = int.tryParse(match.group(1) ?? '') ?? 0;
    final minute = int.tryParse(match.group(2) ?? '') ?? 0;
    final second = int.tryParse(match.group(3) ?? '') ?? 0;
    var start = DateTime(now.year, now.month, now.day, hour, minute, second);
    var diff = now.difference(start);
    if (diff.inHours <= -12) {
      start = start.subtract(const Duration(days: 1));
      diff = now.difference(start);
    }
    return diff.isNegative ? Duration.zero : diff;
  }

  return currentElapsed + const Duration(seconds: 1);
}
