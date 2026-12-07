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
  final bool isRefreshing;

  TelemetryLoaded({
    required this.data,
    required this.year,
    required this.round,
    required this.session,
    required this.driver,
    this.isRefreshing = false,
  });

  TelemetryLoaded copyWith({
    TelemetryData? data,
    bool? isRefreshing,
  }) =>
      TelemetryLoaded(
        data: data ?? this.data,
        year: year,
        round: round,
        session: session,
        driver: driver,
        isRefreshing: isRefreshing ?? this.isRefreshing,
      );
}

class ComparisonLoaded extends TelemetryState {
  final ComparisonData data;
  final int year;
  final int round;
  final String session;

  ComparisonLoaded({
    required this.data,
    required this.year,
    required this.round,
    required this.session,
  });

  ComparisonLoaded copyWith({ComparisonData? data}) => ComparisonLoaded(
        data: data ?? this.data,
        year: year,
        round: round,
        session: session,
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
