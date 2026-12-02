import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:uuid/uuid.dart';
import '../../core/util.dart';
import '../../data/app_auth.dart';
import '../../data/app_settings.dart';
import '../../data/store.dart';
import 'package:flutter/material.dart';
import '../../core/permissions.dart';

/// Records an employee's position WHILE THEY ARE ON DUTY. "On duty" means the admin has marked
/// them present and has not checked them out yet, so tracking starts and stops by itself.
/// Android shows a notification and iPhone the blue indicator while tracking.
class LocationService {
  static StreamSubscription<Position>? _sub;
  static Timer? _beat;
  static DateTime? _lastSaved;

  /// Is the phone recording positions right now?
  static final ValueNotifier<bool> isTracking = ValueNotifier<bool>(false);

  /// Has the admin put this person on duty (attendance marked, not yet checked out)?
  static final ValueNotifier<bool> onDuty = ValueNotifier<bool>(false);

  /// Most recent captured GPS position
  static final ValueNotifier<Position?> latestPosition =
      ValueNotifier<Position?>(null);

  /// When the last position was saved on this phone.
  static final ValueNotifier<DateTime?> lastPingAt = ValueNotifier<DateTime?>(
    null,
  );

  /// Only CHECKS. It never shows a system prompt: prompts go through Permissions.ask(), so the
  /// user always reads an explanation first.
  static Future<bool> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    final p = await Geolocator.checkPermission();
    return p == LocationPermission.always || p == LocationPermission.whileInUse;
  }

  /// Explains and asks for the permission (the phone then shows its own dialog), and if the
  /// phone's GPS switch is off, offers to open the settings. True when location is ready.
  static Future<bool> ensureReady(BuildContext context) async {
    if (await Permissions.state(AppPermission.location) != PermState.granted) {
      final r = await Permissions.ask(context, AppPermission.location);
      return r == AskResult.granted &&
          await Geolocator.isLocationServiceEnabled();
    }
    if (await Geolocator.isLocationServiceEnabled()) return true;
    if (!context.mounted) return false;
    final open = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        title: const Text('Turn on location (GPS)'),
        content: const Text(
          'The app is allowed to use your location, but the location switch on your phone is off. Turn it on so your position can be shown.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc, false),
            child: const Text('Later'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dc, true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    if (open == true) await Geolocator.openLocationSettings();
    return false;
  }

  /// A fresh position, or (if the GPS is slow, e.g. indoors) a recent known one.
  static Future<Position?> current() async {
    try {
      if (!await ensurePermission()) return null;
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      ).timeout(const Duration(seconds: 15));
      latestPosition.value = pos;
      return pos;
    } catch (_) {
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null &&
            DateTime.now().difference(last.timestamp) <
                const Duration(minutes: 10)) {
          latestPosition.value = last;
          return last;
        }
      } catch (_) {}
      return null;
    }
  }

  /// Start GPS tracking.
  static Future<bool> start() async {
    if (_sub != null) {
      isTracking.value = true;
      return true;
    }
    if (!await ensurePermission()) {
      isTracking.value = false;
      return false;
    }
    try {
      _sub = Geolocator.getPositionStream(
        locationSettings: _settings(),
      ).listen(_onPosition);
      isTracking.value = true;
      // Save a position right away, then one every few minutes even if the phone is not moving.
      unawaited(pingNow());
      _beat?.cancel();
      _beat = Timer.periodic(
        Duration(minutes: AppSettings.locationMinutes),
        (_) => pingNow(),
      );
      return true;
    } catch (e) {
      debugPrint('Location tracking start error: $e');
      isTracking.value = false;
      return false;
    }
  }

  /// Android: foreground service with a visible notification.
  /// iPhone: background location updates with the blue status-bar indicator.
  static LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.medium,
        activityType: ActivityType.other,
        distanceFilter: 30,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return AndroidSettings(
      accuracy: LocationAccuracy.medium,
      distanceFilter: 30,
      intervalDuration: Duration(minutes: AppSettings.locationMinutes),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'LEDiHA - on duty',
        notificationText:
            'Your location is shared with the office while you are on duty',
        enableWakeLock: true,
      ),
    );
  }

  static Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _beat?.cancel();
    _beat = null;
    isTracking.value = false;
  }

  /// Manual switch (used by the admin to test the map with their own phone).
  static Future<bool> toggleTracking() async {
    if (isTracking.value) {
      await stop();
      return false;
    }
    return start();
  }

  static void _onPosition(Position p) {
    latestPosition.value = p;
    final minGap = Duration(
      minutes: AppSettings.locationMinutes > 1
          ? AppSettings.locationMinutes - 1
          : 0,
    );
    final now = DateTime.now();
    if (_lastSaved != null && now.difference(_lastSaved!) < minGap) return;
    _lastSaved = now;
    savePing(p);
  }

  /// Take a position now and save it (used by the "Locate now" request and the heartbeat).
  static Future<bool> pingNow() async {
    final p = await current();
    if (p == null) return false;
    await savePing(p);
    return true;
  }

  static Future<void> savePing(Position p) async {
    final uid = AppAuth.instance.uid;
    if (uid == null) return;
    latestPosition.value = p;
    lastPingAt.value = DateTime.now();
    _lastSaved = DateTime.now();
    try {
      await Store.put('location_pings', {
        'id': const Uuid().v4(),
        'user_id': uid,
        'lat': p.latitude,
        'lng': p.longitude,
        'accuracy': p.accuracy,
        'recorded_at': nowIso(),
      }, cache: false);
    } catch (e) {
      debugPrint('Could not save location ping: $e');
    }
  }

  // ---------- duty ----------

  /// The open attendance row (admin marked present, not yet checked out), or null.
  static Future<Map<String, dynamic>?> openDuty() async {
    final row = await currentAttendance();
    if (row == null) return null;
    final status = row['status'] ?? 'present';
    if (status == 'absent' || status == 'leave') return null;
    if (row['check_in_at'] == null || row['check_out_at'] != null) return null;
    return row;
  }

  static Future<bool> isOnDuty() async => await openDuty() != null;

  /// Employee phones: tracking follows the attendance the admin marks. Safe to call often.
  static Future<void> syncWithDuty() async {
    if (AppAuth.instance.uid == null || AppAuth.instance.isAdmin) return;
    final on = await isOnDuty();
    onDuty.value = on;
    if (on && !isTracking.value) await start();
    if (!on && isTracking.value) await stop();
  }

  /// The admin tapped "Locate now" for this person.
  static Future<void> respondToRequest() async {
    if (await isOnDuty()) await pingNow();
  }
}

/// Today's attendance record - or last night's, if the person was put on duty less than 16 hours
/// ago and has not been checked out yet (night shifts that end after midnight).
Future<Map<String, dynamic>?> currentAttendance() async {
  final uid = AppAuth.instance.uid;
  if (uid == null) return null;
  final now = DateTime.now();
  final today = await Store.byId('attendance', attendanceId(uid, dateKey(now)));
  if (today != null) return today;
  final yesterday = await Store.byId(
    'attendance',
    attendanceId(uid, dateKey(now.subtract(const Duration(days: 1)))),
  );
  final cin = parseDt(yesterday?['check_in_at']);
  if (yesterday != null &&
      cin != null &&
      yesterday['check_out_at'] == null &&
      now.difference(cin) < const Duration(hours: 16)) {
    return yesterday;
  }
  return null;
}

/// One attendance row per person per day; the same id on every device avoids duplicates.
String attendanceId(String uid, String day) =>
    const Uuid().v5(Namespace.url.value, 'lediha-attendance|$uid|$day');
