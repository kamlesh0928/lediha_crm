import 'package:flutter/foundation.dart';
import '../core/constants.dart';
import 'store.dart';

/// Work rules the admin can change in the app (More > Work settings).
/// Stored in the database (table app_settings, row "work") and synced to every phone.
/// Until the first sync, the defaults from constants.dart are used.
class AppSettings {
  static int shiftHour = shiftStartHour;
  static int shiftMinute = shiftStartMinute;
  static int graceMinutes = lateGraceMinutes;
  static int locationMinutes = locationIntervalMinutes;
  static bool _loading = false;

  static Future<void> init() async {
    await load();
    Store.version.addListener(load);
  }

  static Future<void> load() async {
    if (_loading) return;
    _loading = true;
    try {
      final row = await Store.byId('app_settings', 'work');
      if (row != null) apply(row['value']);
    } finally {
      _loading = false;
    }
  }

  /// Takes the JSON stored in the database. Missing or out-of-range numbers keep their old value.
  @visibleForTesting
  static void apply(dynamic value) {
    if (value is! Map) return;
    int pick(String key, int fallback, int min, int max) {
      final v = value[key];
      final n = v is num ? v.toInt() : int.tryParse('$v');
      return (n == null || n < min || n > max) ? fallback : n;
    }

    shiftHour = pick('shift_start_hour', shiftHour, 0, 23);
    shiftMinute = pick('shift_start_minute', shiftMinute, 0, 59);
    graceMinutes = pick('late_grace_minutes', graceMinutes, 0, 120);
    locationMinutes = pick('location_interval_minutes', locationMinutes, 1, 60);
  }
}
