import 'dart:async';

import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/cache/local_cache.dart';
import 'telemetry_models.dart';

class TelemetryRepository {
  final Dio _dio;

  // Shared in-memory cache + in-flight deduplication across PreloadService & screens
  static final Map<String, TelemetryData> _memCache = {};
  static final Map<String, Future<TelemetryData>> _inFlight = {};
  static final Map<String, Future<TelemetryData>> _channelLoads = {};
  static int _activeUserFetches = 0;

  static const _channelMetrics = ['throttle', 'brake', 'speed'];
  static const _metricMeta = {
    'throttle': ['Throttle', '%'],
    'brake': ['Brake', '%'],
    'speed': ['Speed', 'km/h'],
    'lap_time': ['Lap Time', 's'],
    'top_speed': ['Top Speed', 'km/h'],
  };

  static bool get isUserFetching => _activeUserFetches > 0;

  TelemetryRepository({Dio? dio}) : _dio = dio ?? DioClient().dio;

  String _key(int year, int round, String session, String driver,
          String metric, int lap) =>
      'tel_${year}_${round}_${session}_${driver}_${metric}_$lap';

  String _channelGroup(int year, int round, String session, String driver, int lap) =>
      'ch_${year}_${round}_${session}_${driver}_$lap';

  /// Series already in memory. Safe to call before the first frame of a screen.
  TelemetryData? peek({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    int lapNumber = 0,
  }) {
    final hit = _memCache[_key(year, round, session, driver, metric, lapNumber)];
    if (hit == null || hit.data.isEmpty) return null;
    return hit;
  }

  ComparisonData? peekComparison({
    required int year,
    required int round,
    required String session,
    required String driver1,
    required String driver2,
    required String metric,
    int lapNumber = 0,
  }) {
    return _comparisonFromMemory(
      year: year,
      round: round,
      session: session,
      driver1: driver1,
      driver2: driver2,
      metric: metric,
      lapNumber: lapNumber,
    );
  }

  /// Stale-while-revalidate telemetry fetch with shared in-memory + local cache.
  Future<TelemetryData> getTelemetry({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    int lapNumber = 0,
    void Function(TelemetryData)? onRefresh,
    bool isPreload = false,
  }) async {
    final key = _key(year, round, session, driver, metric, lapNumber);

    final memHit = _memCache[key];
    if (memHit != null) {
      return memHit;
    }

    final cached = await LocalCache.get(key);
    if (cached != null) {
      final data = TelemetryData.fromJson(cached as Map<String, dynamic>);
      _memCache[key] = data;
      _absorbChannels(cached, data, lapNumber);
      if (!await LocalCache.isValid(key)) {
        unawaited(_backgroundRefresh(
          year: year,
          round: round,
          session: session,
          driver: driver,
          metric: metric,
          lapNumber: lapNumber,
          key: key,
          onRefresh: onRefresh,
        ));
      }
      return _memCache[key] ?? data;
    }

    // Throttle, brake and speed are one server extract. Wait for the sibling
    // request already in flight instead of starting a second one.
    final isChannel = _channelMetrics.contains(metric);
    final group = _channelGroup(year, round, session, driver, lapNumber);
    if (isChannel) {
      final pending = _channelLoads[group];
      if (pending != null) {
        TelemetryData? joined;
        try {
          joined = await pending;
        } catch (_) {}
        final hit = _memCache[key];
        if (hit != null) return hit;
        if (joined != null && joined.metric == metric) return joined;
      }
    }

    // Register before the request awaits so a metric switch joins this call.
    final owner = Completer<TelemetryData>();
    if (isChannel) {
      _channelLoads[group] = owner.future;
      owner.future.then<void>((_) {}, onError: (_) {});
    }
    if (!isPreload) _activeUserFetches++;
    try {
      final future = _inFlight.putIfAbsent(
        key,
        () => _fetch(
          year: year,
          round: round,
          session: session,
          driver: driver,
          metric: metric,
          lapNumber: lapNumber,
          key: key,
        ).whenComplete(() => _inFlight.remove(key)),
      );
      final data = await future;
      if (!owner.isCompleted) owner.complete(data);
      return data;
    } catch (e) {
      if (!owner.isCompleted) owner.completeError(e);
      rethrow;
    } finally {
      if (isChannel && identical(_channelLoads[group], owner.future)) {
        _channelLoads.remove(group);
      }
      if (!isPreload && _activeUserFetches > 0) _activeUserFetches--;
    }
  }

  /// Start loading the FastF1 session while the user is still picking a driver.
  void warmSession({
    required int year,
    required int round,
    required String session,
  }) {
    unawaited(
      _dio.post('/telemetry/warm', data: {
        'year': year,
        'round': round,
        'session': session,
      }).then<void>((_) {}, onError: (_) {}),
    );
  }

  /// Prefetch the series a metric tap can ask for. Throttle also fills brake and speed.
  void prefetchDriver({
    required int year,
    required int round,
    required String session,
    required String driver,
  }) {
    for (final metric in ['throttle', 'lap_time', 'top_speed']) {
      prefetch(
        year: year,
        round: round,
        session: session,
        driver: driver,
        metric: metric,
      );
    }
  }

  /// Speculatively prefetch telemetry into shared cache & _inFlight.
  void prefetch({
    required int year,
    required int round,
    required String session,
    required String driver,
    String metric = 'throttle',
  }) {
    unawaited(
      getTelemetry(
        year: year,
        round: round,
        session: session,
        driver: driver,
        metric: metric,
      ).then<void>((_) {}, onError: (_) {}),
    );
  }

  Future<TelemetryData> _fetch({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    required int lapNumber,
    required String key,
  }) async {
    final response = await _dio.post('/telemetry/', data: {
      'year': year,
      'round': round,
      'session': session,
      'driver': driver,
      'metric': metric,
      'lap_number': lapNumber,
    });
    final raw = response.data as Map<String, dynamic>;
    final data = TelemetryData.fromJson(raw);
    _memCache[key] = data;
    _absorbChannels(raw, data, lapNumber);
    unawaited(LocalCache.set(key, raw, ttl: LocalCache.telemetryTTL));
    return data;
  }

  /// Higher-resolution slice of one lap. Does not replace the full-lap cache.
  Future<List<DataPoint>> getWindowPoints({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    int lapNumber = 0,
    required double start,
    required double end,
  }) async {
    final key =
        '${_key(year, round, session, driver, metric, lapNumber)}_w${start.round()}_${end.round()}';
    final memHit = _memCache[key];
    if (memHit != null && memHit.data.length >= 2) return memHit.data;

    final response = await _dio.post('/telemetry/', data: {
      'year': year,
      'round': round,
      'session': session,
      'driver': driver,
      'metric': metric,
      'lap_number': lapNumber,
      'window_start': start,
      'window_end': end,
    });
    final raw = response.data as Map<String, dynamic>;
    final data = TelemetryData.fromJson(raw);
    if (data.data.length >= 2) {
      final xs = data.data.map((p) => p.x);
      final span = end - start;
      final covered = xs.reduce((a, b) => a > b ? a : b) -
          xs.reduce((a, b) => a < b ? a : b);
      if (covered > span * 1.35) {
        throw StateError('Server returned the full lap');
      }
    }
    _memCache[key] = data;
    return data.data;
  }

  /// Keep sibling channels from the same response so a metric switch is local.
  void _absorbChannels(Map<String, dynamic> raw, TelemetryData primary, int lapNumber) {
    final channels = raw['channels'];
    if (channels is! Map) return;
    channels.forEach((metricKey, points) {
      final metric = metricKey.toString();
      if (points is! List || points.isEmpty) return;
      final meta = _metricMeta[metric];
      if (meta == null) return;
      final series = points
          .map((d) => DataPoint.fromJson(Map<String, dynamic>.from(d as Map)))
          .toList();
      final sibling = primary.withSeries(
        metric: metric,
        metricLabel: meta[0],
        metricUnit: meta[1],
        data: series,
      );
      final sKey = _key(
        primary.year,
        primary.round,
        primary.session,
        primary.driver,
        metric,
        lapNumber,
      );
      _memCache[sKey] = sibling;
      final stored = Map<String, dynamic>.from(raw);
      stored['metric'] = metric;
      stored['metric_label'] = meta[0];
      stored['metric_unit'] = meta[1];
      stored['data'] = points;
      unawaited(LocalCache.set(sKey, stored, ttl: LocalCache.telemetryTTL));
    });
  }

  Future<void> _backgroundRefresh({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    required int lapNumber,
    required String key,
    void Function(TelemetryData)? onRefresh,
  }) async {
    if (isUserFetching) return;
    try {
      final data = await _fetch(
        year: year,
        round: round,
        session: session,
        driver: driver,
        metric: metric,
        lapNumber: lapNumber,
        key: key,
      );
      onRefresh?.call(data);
    } catch (_) {}
  }

  Future<String?> fetchSummary({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    int lapNumber = 0,
  }) async {
    try {
      final response = await _dio.post('/telemetry/summary', data: {
        'year': year,
        'round': round,
        'session': session,
        'driver': driver,
        'metric': metric,
        'lap_number': lapNumber,
      });
      final summary = response.data['summary'] as String?;
      if (summary != null && summary.isNotEmpty) {
        final key = _key(year, round, session, driver, metric, lapNumber);
        final existing = _memCache[key];
        if (existing != null) {
          _memCache[key] = existing.copyWith(summary: summary);
        }
      }
      return summary;
    } catch (_) {
      return null;
    }
  }

  Future<String?> fetchComparisonSummary({
    required int year,
    required int round,
    required String session,
    required String driver1,
    required String driver2,
    required String metric,
    int lapNumber = 0,
  }) async {
    try {
      final response = await _dio.post('/telemetry/compare/summary', data: {
        'year': year,
        'round': round,
        'session': session,
        'driver1': driver1,
        'driver2': driver2,
        'metric': metric,
        'lap_number': lapNumber,
      });
      return response.data['summary'] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<ComparisonData> getComparison({
    required int year,
    required int round,
    required String session,
    required String driver1,
    required String driver2,
    required String metric,
    int lapNumber = 0,
  }) async {
    final local = _comparisonFromMemory(
      year: year,
      round: round,
      session: session,
      driver1: driver1,
      driver2: driver2,
      metric: metric,
      lapNumber: lapNumber,
    );
    if (local != null) return local;

    final response = await _dio.post('/telemetry/compare', data: {
      'year': year,
      'round': round,
      'session': session,
      'driver1': driver1,
      'driver2': driver2,
      'metric': metric,
      'lap_number': lapNumber,
    });
    return ComparisonData.fromJson(response.data as Map<String, dynamic>);
  }

  ComparisonData? _comparisonFromMemory({
    required int year,
    required int round,
    required String session,
    required String driver1,
    required String driver2,
    required String metric,
    required int lapNumber,
  }) {
    final d1 = _memCache[_key(year, round, session, driver1, metric, lapNumber)];
    final d2 = _memCache[_key(year, round, session, driver2, metric, lapNumber)];
    if (d1 == null || d2 == null || d1.data.isEmpty || d2.data.isEmpty) {
      return null;
    }
    return ComparisonData(
      year: year,
      round: round,
      session: session,
      metric: metric,
      metricLabel: d1.metricLabel,
      metricUnit: d1.metricUnit,
      driver1: ComparisonDriver(
        driver: d1.driver,
        driverFullName: d1.driverFullName,
        team: d1.team,
        data: d1.data,
        fastestLap: d1.fastestLap,
        selectedLap: d1.selectedLap,
      ),
      driver2: ComparisonDriver(
        driver: d2.driver,
        driverFullName: d2.driverFullName,
        team: d2.team,
        data: d2.data,
        fastestLap: d2.fastestLap,
        selectedLap: d2.selectedLap,
      ),
      summary: '${d1.driver} and ${d2.driver} are on the same chart.',
    );
  }
}
