import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dio/dio.dart';

import '../data/telemetry_models.dart';
import '../data/telemetry_repository.dart';

part 'telemetry_event.dart';
part 'telemetry_state.dart';

class TelemetryBloc extends Bloc<TelemetryEvent, TelemetryState> {
  final TelemetryRepository _repo;

  TelemetryBloc({TelemetryRepository? repository})
      : _repo = repository ?? TelemetryRepository(),
        super(TelemetryInitial()) {
    on<LoadTelemetry>(_onLoad);
    on<ChangeTelemetryMetric>(_onChangeMetric);
    on<ChangeTelemetryLap>(_onChangeLap);
    on<LoadComparison>(_onLoadComparison);
    on<ChangeComparisonMetric>(_onChangeComparisonMetric);
    on<_TelemetryRefreshed>(_onRefreshed);
    on<_SummaryLoaded>(_onSummaryLoaded);
    on<_ComparisonSummaryLoaded>(_onComparisonSummaryLoaded);
  }

  Future<void> _onLoad(LoadTelemetry event, Emitter<TelemetryState> emit) async {
    final current = state;
    if (current is TelemetryLoaded &&
        current.year == event.year &&
        current.round == event.round &&
        current.session == event.session &&
        current.driver == event.driver) {
      emit(current.copyWith(isRefreshing: true));
    } else {
      emit(TelemetryLoading());
    }

    try {
      final data = await _repo.getTelemetry(
        year: event.year,
        round: event.round,
        session: event.session,
        driver: event.driver,
        metric: event.metric,
        lapNumber: event.lapNumber,
        onRefresh: (fresh) {
          if (!isClosed) {
            add(_TelemetryRefreshed(data: fresh));
          }
        },
      );
      if (data.data.isEmpty) {
        emit(TelemetryEmpty());
        return;
      }
      emit(TelemetryLoaded(
        data: data,
        year: event.year,
        round: event.round,
        session: event.session,
        driver: event.driver,
      ));

      // Fetch full AI summary asynchronously so graph plotting is never blocked
      _fetchSummaryAsync(
        year: event.year,
        round: event.round,
        session: event.session,
        driver: event.driver,
        metric: event.metric,
        lapNumber: event.lapNumber,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        emit(TelemetryEmpty());
      } else {
        emit(TelemetryError(message: e.message ?? 'Unable to load data. Tap to retry'));
      }
    } catch (e) {
      emit(TelemetryError(message: 'Unable to load data. Tap to retry'));
    }
  }

  void _fetchSummaryAsync({
    required int year,
    required int round,
    required String session,
    required String driver,
    required String metric,
    required int lapNumber,
  }) {
    _repo
        .fetchSummary(
          year: year,
          round: round,
          session: session,
          driver: driver,
          metric: metric,
          lapNumber: lapNumber,
        )
        .then((summary) {
      if (!isClosed && summary != null && summary.isNotEmpty) {
        add(_SummaryLoaded(
          driver: driver,
          metric: metric,
          lapNumber: lapNumber,
          summary: summary,
        ));
      }
    });
  }

  void _onRefreshed(
    _TelemetryRefreshed event,
    Emitter<TelemetryState> emit,
  ) {
    final current = state;
    if (current is TelemetryLoaded &&
        current.driver == event.data.driver &&
        current.data.metric == event.data.metric) {
      emit(current.copyWith(data: event.data, isRefreshing: false));
    }
  }

  void _fetchComparisonSummaryAsync({
    required int year,
    required int round,
    required String session,
    required String driver1,
    required String driver2,
    required String metric,
    required int lapNumber,
  }) {
    _repo
        .fetchComparisonSummary(
          year: year,
          round: round,
          session: session,
          driver1: driver1,
          driver2: driver2,
          metric: metric,
          lapNumber: lapNumber,
        )
        .then((summary) {
      if (!isClosed && summary != null && summary.isNotEmpty) {
        add(_ComparisonSummaryLoaded(
          driver1: driver1,
          driver2: driver2,
          metric: metric,
          summary: summary,
        ));
      }
    });
  }

  void _onComparisonSummaryLoaded(
    _ComparisonSummaryLoaded event,
    Emitter<TelemetryState> emit,
  ) {
    final current = state;
    if (current is ComparisonLoaded &&
        current.data.driver1.driver == event.driver1 &&
        current.data.driver2.driver == event.driver2 &&
        current.data.metric == event.metric) {
      emit(current.copyWith(
        data: current.data.copyWith(summary: event.summary),
      ));
    }
  }

  void _onSummaryLoaded(
    _SummaryLoaded event,
    Emitter<TelemetryState> emit,
  ) {
    final current = state;
    if (current is TelemetryLoaded &&
        current.driver == event.driver &&
        current.data.metric == event.metric) {
      emit(current.copyWith(
        data: current.data.copyWith(summary: event.summary),
      ));
    }
  }

  Future<void> _onChangeMetric(
    ChangeTelemetryMetric event,
    Emitter<TelemetryState> emit,
  ) async {
    final current = state;
    if (current is! TelemetryLoaded) return;
    add(LoadTelemetry(
      year: current.year,
      round: current.round,
      session: current.session,
      driver: current.driver,
      metric: event.metric,
      lapNumber: 0, // reset to fastest when changing metric
    ));
  }

  Future<void> _onChangeLap(
    ChangeTelemetryLap event,
    Emitter<TelemetryState> emit,
  ) async {
    final current = state;
    if (current is! TelemetryLoaded) return;
    add(LoadTelemetry(
      year: current.year,
      round: current.round,
      session: current.session,
      driver: current.driver,
      metric: current.data.metric,
      lapNumber: event.lapNumber,
    ));
  }

  Future<void> _onLoadComparison(
    LoadComparison event,
    Emitter<TelemetryState> emit,
  ) async {
    emit(TelemetryLoading());
    try {
      final data = await _repo.getComparison(
        year: event.year,
        round: event.round,
        session: event.session,
        driver1: event.driver1,
        driver2: event.driver2,
        metric: event.metric,
        lapNumber: event.lapNumber,
      );
      emit(ComparisonLoaded(
        data: data,
        year: event.year,
        round: event.round,
        session: event.session,
      ));
      _fetchComparisonSummaryAsync(
        year: event.year,
        round: event.round,
        session: event.session,
        driver1: event.driver1,
        driver2: event.driver2,
        metric: event.metric,
        lapNumber: event.lapNumber,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        emit(TelemetryEmpty());
      } else {
        emit(TelemetryError(message: e.message ?? 'Unable to load data. Tap to retry'));
      }
    } catch (e) {
      emit(TelemetryError(message: 'Unable to load data. Tap to retry'));
    }
  }

  Future<void> _onChangeComparisonMetric(
    ChangeComparisonMetric event,
    Emitter<TelemetryState> emit,
  ) async {
    final current = state;
    if (current is! ComparisonLoaded) return;
    add(LoadComparison(
      year: current.year,
      round: current.round,
      session: current.session,
      driver1: current.data.driver1.driver,
      driver2: current.data.driver2.driver,
      metric: event.metric,
    ));
  }
}
