import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/cache/local_cache.dart';
import 'home_models.dart';

class HomeRepository {
  final Dio _dio;

  HomeRepository({Dio? dio}) : _dio = dio ?? DioClient().dio;

  /// Race calendar — cached 24h on device.
  /// Returns instantly from cache, refreshes in background when stale.
  Future<List<RaceModel>> getRaces(int year) async {
    final key = 'races_$year';
    final cached = await LocalCache.get(key);

    if (cached != null) {
      // Refresh in background if stale
      if (!await LocalCache.isValid(key)) {
        _refreshRaces(year, key);
      }
      final list = cached['races'] as List;
      return list
          .map((r) => RaceModel.fromJson(r as Map<String, dynamic>))
          .toList();
    }

    // No cache — fetch and wait
    final response = await _dio.get('/races/$year');
    final data = response.data as Map<String, dynamic>;
    await LocalCache.set(key, data, ttl: LocalCache.calendarTTL);
    final list = data['races'] as List;
    return list
        .map((r) => RaceModel.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  void _refreshRaces(int year, String key) async {
    try {
      final response = await _dio.get('/races/$year');
      await LocalCache.set(
        key,
        response.data,
        ttl: LocalCache.calendarTTL,
      );
    } catch (_) {}
  }

  /// Sessions — cached 24h (doesn't change during season).
  Future<List<SessionModel>> getSessions(int year, int round) async {
    final key = 'sessions_${year}_$round';
    final cached = await LocalCache.get(key);

    if (cached != null && await LocalCache.isValid(key)) {
      final list = cached['sessions'] as List;
      return list
          .map((s) => SessionModel.fromJson(s as Map<String, dynamic>))
          .toList();
    }

    final response = await _dio.get('/races/$year/$round/sessions');
    final data = response.data as Map<String, dynamic>;
    await LocalCache.set(key, data, ttl: LocalCache.driversTTL);
    final list = data['sessions'] as List;
    return list
        .map((s) => SessionModel.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  /// Drivers — cached 24h (grid doesn't change mid-season except injuries).
  Future<List<DriverModel>> getDrivers(
      int year, int round, String sessionKey) async {
    final key = 'drivers_${year}_${round}_$sessionKey';
    final cached = await LocalCache.get(key);

    if (cached != null && await LocalCache.isValid(key)) {
      final list = cached['drivers'] as List;
      return list
          .map((d) => DriverModel.fromJson(d as Map<String, dynamic>))
          .toList();
    }

    final response =
        await _dio.get('/races/$year/$round/sessions/$sessionKey/drivers');
    final data = response.data as Map<String, dynamic>;
    await LocalCache.set(key, data, ttl: LocalCache.driversTTL);
    final list = data['drivers'] as List;
    return list
        .map((d) => DriverModel.fromJson(d as Map<String, dynamic>))
        .toList();
  }

  /// Metrics — static list, hardcoded to avoid any network call.
  Future<List<MetricModel>> getMetrics() async {
    // Metrics never change — hardcode to avoid network round trip
    return [
      MetricModel(key: 'throttle', label: 'Throttle', unit: '%'),
      MetricModel(key: 'brake', label: 'Brake', unit: '%'),
      MetricModel(key: 'speed', label: 'Speed', unit: 'km/h'),
      MetricModel(key: 'lap_time', label: 'Lap Time', unit: 's'),
      MetricModel(key: 'top_speed', label: 'Top Speed', unit: 'km/h'),
    ];
  }
}
