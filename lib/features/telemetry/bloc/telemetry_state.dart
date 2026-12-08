part of 'telemetry_bloc.dart';

abstract class TelemetryState {}

class TelemetryInitial extends TelemetryState {}
class TelemetryLoading extends TelemetryState {}

class TelemetryLoaded extends TelemetryState {
  final TelemetryData data;
  final int year;
  final int round;
  final String session;
  final String driver;
  final int requestedLap;
  final bool isRefreshing;
  final bool insightPending;

  TelemetryLoaded({
    required this.data,
    required this.year,
    required this.round,
    required this.session,
    required this.driver,
    this.requestedLap = 0,
    this.isRefreshing = false,
    this.insightPending = false,
  });

  TelemetryLoaded copyWith({
    TelemetryData? data,
    bool? isRefreshing,
    bool? insightPending,
  }) =>
      TelemetryLoaded(
        data: data ?? this.data,
        year: year,
        round: round,
        session: session,
        driver: driver,
        requestedLap: requestedLap,
        isRefreshing: isRefreshing ?? this.isRefreshing,
        insightPending: insightPending ?? this.insightPending,
      );
}

class ComparisonLoaded extends TelemetryState {
  final ComparisonData data;
  final int year;
  final int round;
  final String session;
  final int requestedLap;
  final bool insightPending;

  ComparisonLoaded({
    required this.data,
    required this.year,
    required this.round,
    required this.session,
    this.requestedLap = 0,
    this.insightPending = false,
  });

  ComparisonLoaded copyWith({ComparisonData? data, bool? insightPending}) =>
      ComparisonLoaded(
        data: data ?? this.data,
        year: year,
        round: round,
        session: session,
        requestedLap: requestedLap,
        insightPending: insightPending ?? this.insightPending,
      );
}

class TelemetryEmpty extends TelemetryState {
  final String message;
  TelemetryEmpty({this.message = 'Data not available for selected parameters'});
}

class TelemetryError extends TelemetryState {
  final String message;
  TelemetryError({required this.message});
}
