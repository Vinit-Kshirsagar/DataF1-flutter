import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// Local on-device cache with TTL support.
/// Race calendar and driver lists are cached for 24h.
/// Telemetry is cached for 5 minutes (stale-while-revalidate).
class LocalCache {
  static const _prefix = 'dataf1_v1_';
  static const _tsPrefix = 'dataf1_ts_v1_';

  // Different TTLs for different data types
  static const calendarTTL = Duration(hours: 24);
  static const driversTTL  = Duration(hours: 24);
  static const telemetryTTL = Duration(hours: 12);

  static Future<void> set(
    String key,
    dynamic data, {
    Duration ttl = const Duration(hours: 24),
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(data);
    await prefs.setString('$_prefix$key', encoded);
    await prefs.setInt(
      '$_tsPrefix${key}_ttl',
      ttl.inMilliseconds,
    );
    await prefs.setInt(
      '$_tsPrefix$key',
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  static Future<dynamic> get(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$key');
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isValid(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final ts = prefs.getInt('$_tsPrefix$key');
    final ttl = prefs.getInt('$_tsPrefix${key}_ttl');
    if (ts == null || ttl == null) return false;
    final age = DateTime.now().millisecondsSinceEpoch - ts;
    return age < ttl;
  }

  static Future<bool> hasData(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey('$_prefix$key');
  }

  static Future<void> clear(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$key');
    await prefs.remove('$_tsPrefix$key');
    await prefs.remove('$_tsPrefix${key}_ttl');
  }
}
