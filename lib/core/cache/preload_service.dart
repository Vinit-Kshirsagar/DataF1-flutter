import 'dart:async';

import 'package:dio/dio.dart';

import '../../features/home/data/home_models.dart';
import '../../features/home/data/home_repository.dart';
import '../../features/telemetry/data/telemetry_repository.dart';

/// Background preloader launched on app startup.
/// Pre-warms sessions, drivers, and priority telemetry for the last 3
/// completed races from the current date so navigation and graph plotting feel instant.
class PreloadService {
  PreloadService._();
  static final PreloadService instance = PreloadService._();

  static const int _recentRaceCount = 3;
  static const List<String> _priorityDrivers = [
    'VER',
    'NOR',
    'LEC',
    'HAM',
    'PIA',
    'RUS',
  ];

  bool _started = false;
  Timer? _startTimer;

  void start({
    HomeRepository? homeRepo,
    TelemetryRepository? telemetryRepo,
  }) {
    if (_started) return;
    _started = true;
    // Delay briefly so initial HomeScreen / user navigation runs without contention
    _startTimer = Timer(const Duration(seconds: 2), () {
      unawaited(_run(
        homeRepo ?? HomeRepository(),
        telemetryRepo ?? TelemetryRepository(),
      ));
    });
  }

  void cancel() {
    _startTimer?.cancel();
    _startTimer = null;
    _started = false;
  }

  Future<void> _run(
    HomeRepository homeRepo,
    TelemetryRepository telemetryRepo,
  ) async {
    try {

      final now = DateTime.now();
      final todayMidnight = DateTime(now.year, now.month, now.day);
      final year = now.year;
      final races = await homeRepo.getRaces(year);
      if (races.isEmpty) return;

      final completed = races.where((r) {
        final dt = DateTime.tryParse(r.date);
        return dt != null && dt.isBefore(todayMidnight);
      }).toList();

      final targetRaces =
          completed.isNotEmpty ? completed : races.take(1).toList();
      final lastThree = targetRaces.length > _recentRaceCount
          ? targetRaces.sublist(targetRaces.length - _recentRaceCount)
          : targetRaces;

      // Most recent completed race first
      final recentFirst = lastThree.reversed.toList();

      // 1. Preload sessions & drivers (R + Q) for the last 3 completed races
      final Map<int, List<DriverModel>> raceDrivers = {};
      for (final race in recentFirst) {
        try {
          final sessions = await homeRepo.getSessions(year, race.round);
          final sessionKeys = sessions.map((s) => s.key).toSet();
          for (final key in ['R', 'Q']) {
            if (!sessionKeys.contains(key)) continue;
            try {
              final drivers = await homeRepo.getDrivers(year, race.round, key);
              if (key == 'R') {
                raceDrivers[race.round] = drivers;
              }
            } catch (_) {}
          }
        } catch (_) {}
      }

      // 2. Preload primary telemetry (throttle, which also warms speed/brake on backend)
      for (final race in recentFirst) {
        final drivers = raceDrivers[race.round] ?? const [];
        final codes = drivers.map((d) => d.code).toSet();
        final targets = _priorityDrivers
            .where((code) => codes.isEmpty || codes.contains(code))
            .take(3)
            .toList();

        bool sessionUnavailable = false;
        for (final driver in targets) {
          if (sessionUnavailable) break;
          while (TelemetryRepository.isUserFetching) {
            await Future.delayed(const Duration(milliseconds: 500));
          }
          try {
            await telemetryRepo.getTelemetry(
              year: year,
              round: race.round,
              session: 'R',
              driver: driver,
              metric: 'throttle',
              isPreload: true,
            );
          } on DioException catch (e) {
            if (e.response?.statusCode == 404 ||
                e.response?.statusCode == 503) {
              sessionUnavailable = true;
              break;
            }
            continue;
          } catch (_) {
            continue;
          }
          if (TelemetryRepository.isUserFetching) continue;
          try {
            await telemetryRepo.getTelemetry(
              year: year,
              round: race.round,
              session: 'R',
              driver: driver,
              metric: 'lap_time',
              isPreload: true,
            );
            if (TelemetryRepository.isUserFetching) continue;
            await telemetryRepo.getTelemetry(
              year: year,
              round: race.round,
              session: 'R',
              driver: driver,
              metric: 'top_speed',
              isPreload: true,
            );
          } catch (_) {}
        }
      }
    } catch (_) {
      // Silent best-effort preloading — never disrupt active user flows
    }
  }
}
