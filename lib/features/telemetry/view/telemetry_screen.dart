import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../bloc/telemetry_bloc.dart';
import '../data/telemetry_models.dart';
import '../../home/data/home_models.dart';
import 'widgets/telemetry_chart.dart';

class TelemetryScreen extends StatefulWidget {
  final Map<String, dynamic>? params;
  const TelemetryScreen({super.key, this.params});

  @override
  State<TelemetryScreen> createState() => _TelemetryScreenState();
}

class _TelemetryScreenState extends State<TelemetryScreen> {
  late final TelemetryBloc _bloc;
  String? _activeMetric;

  @override
  void initState() {
    super.initState();
    _bloc = TelemetryBloc();
    final p = widget.params;
    if (p != null) {
      final race = p['race'] as RaceModel?;
      final session = p['session'] as SessionModel?;
      final driver = p['driver'] as DriverModel?;
      final metric = p['metric'] as MetricModel?;
      final year = p['year'] as int? ?? DateTime.now().year;
      if (race != null && session != null && driver != null && metric != null) {
        _activeMetric = metric.key;
        _bloc.add(LoadTelemetry(
          year: year,
          round: race.round,
          session: session.key,
          driver: driver.code,
          metric: metric.key,
        ));
      }
    }
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final driver = widget.params?['driver'] as DriverModel?;
    final race = widget.params?['race'] as RaceModel?;
    final session = widget.params?['session'] as SessionModel?;

    return BlocProvider.value(
      value: _bloc,
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: _buildAppBar(driver, race, session),
        body: BlocBuilder<TelemetryBloc, TelemetryState>(
          builder: (context, state) {
            return Column(
              children: [
                _MetricChipRow(
                  activeMetric: _activeMetric,
                  onSelected: (key) {
                    setState(() => _activeMetric = key);
                    _bloc.add(ChangeTelemetryMetric(metric: key));
                  },
                ),
                const Divider(height: 1, color: AppColors.primaryBorder),
                Expanded(child: _buildBody(context, state)),
              ],
            );
          },
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(
      DriverModel? driver, RaceModel? race, SessionModel? session) {
    return AppBar(
      backgroundColor: AppColors.background,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_ios,
            color: AppColors.textSecondary, size: 18),
        onPressed: () => context.go(AppRoutes.home),
      ),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (driver != null)
            Text(driver.fullName,
                style: GoogleFonts.barlowCondensed(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    fontStyle: FontStyle.italic,
                    color: Colors.white)),
          if (race != null && session != null)
            Text('${race.name} · ${session.name}',
                style: GoogleFonts.barlow(
                    fontSize: 11, color: AppColors.textSecondary)),
        ],
      ),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: AppColors.primaryBorder),
      ),
    );
  }

  Widget _buildBody(BuildContext context, TelemetryState state) {
    if (state is TelemetryLoading) return const GraphLoadingSkeleton();
    if (state is TelemetryEmpty) return _EmptyState(message: state.message);
    if (state is TelemetryError) {
      return _ErrorState(
        message: state.message,
        onRetry: () {
          final p = widget.params;
          if (p != null) {
            final race = p['race'] as RaceModel?;
            final session = p['session'] as SessionModel?;
            final driver = p['driver'] as DriverModel?;
            final year = p['year'] as int? ?? DateTime.now().year;
            if (race != null && session != null && driver != null) {
              _bloc.add(LoadTelemetry(
                year: year,
                round: race.round,
                session: session.key,
                driver: driver.code,
                metric: _activeMetric ?? 'throttle',
              ));
            }
          }
        },
      );
    }
    if (state is TelemetryLoaded) {
      return Column(
        children: [
          if (state.isRefreshing)
            const LinearProgressIndicator(
              minHeight: 2,
              backgroundColor: Colors.transparent,
              color: AppColors.primary,
            ),
          Expanded(
            child: _TelemetryContent(
              data: state.data,
              onLapChanged: (lap) =>
                  _bloc.add(ChangeTelemetryLap(lapNumber: lap)),
            ),
          ),
        ],
      );
    }
    return const SizedBox.shrink();
  }
}

// ── Metric chip selector ──────────────────────────────────────────────────────

class _MetricChipRow extends StatelessWidget {
  final String? activeMetric;
  final void Function(String key) onSelected;

  static const _metrics = [
    {'key': 'throttle', 'label': 'Throttle'},
    {'key': 'brake', 'label': 'Brake'},
    {'key': 'speed', 'label': 'Speed'},
    {'key': 'lap_time', 'label': 'Lap Time'},
    {'key': 'top_speed', 'label': 'Top Speed'},
  ];

  const _MetricChipRow({required this.activeMetric, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: _metrics.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final m = _metrics[i];
          final isActive = activeMetric == m['key'];
          return GestureDetector(
            onTap: () => onSelected(m['key']!),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: isActive ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: isActive ? AppColors.primary : AppColors.cardBorder),
              ),
              child: Text(m['label']!,
                  style: GoogleFonts.barlow(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isActive ? Colors.white : AppColors.textSecondary)),
            ),
          );
        },
      ),
    );
  }
}

// ── Main telemetry content ────────────────────────────────────────────────────

class _TelemetryContent extends StatelessWidget {
  final TelemetryData data;
  final void Function(int lapNumber) onLapChanged;

  const _TelemetryContent({required this.data, required this.onLapChanged});

  bool get _isLapBased =>
      data.metric == 'lap_time' || data.metric == 'top_speed';

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _StatsRow(data: data, onLapTap: _isLapBased ? null : () => _showLapPicker(context)),
          const SizedBox(height: 16),
          TelemetryChart(
            series: [
              TelemetrySeries(
                label: data.driver,
                color: AppColors.teamColor(data.team),
                points: data.data,
              ),
            ],
            metric: data.metric,
            metricUnit: data.metricUnit,
            height: 260.0,
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.swipe, size: 12, color: AppColors.textMuted),
              const SizedBox(width: 4),
              Text('SWIPE TO EXPLORE',
                  style: GoogleFonts.barlow(
                      fontSize: 9, color: AppColors.textMuted, letterSpacing: 1.2)),
            ],
          ),
          const SizedBox(height: 16),
          // AI Summary — ALWAYS present, NEVER remove
          _InsightSummaryCard(summary: data.summary, partial: data.partial),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  void _showLapPicker(BuildContext context) {
    if (data.laps.isEmpty) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _LapPickerSheet(
        laps: data.laps,
        selectedLap: data.selectedLap,
        onLapSelected: (lap) {
          Navigator.pop(context);
          onLapChanged(lap);
        },
      ),
    );
  }
}

// ── Lap picker bottom sheet ───────────────────────────────────────────────────

class _LapPickerSheet extends StatelessWidget {
  final List<LapInfo> laps;
  final int selectedLap;
  final void Function(int) onLapSelected;

  const _LapPickerSheet({
    required this.laps,
    required this.selectedLap,
    required this.onLapSelected,
  });

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.55,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 8),
            child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: AppColors.textMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
            child: Row(
              children: [
                Text('SELECT LAP',
                    style: GoogleFonts.barlow(
                        fontSize: 11, fontWeight: FontWeight.w700,
                        letterSpacing: 1.5, color: AppColors.textSecondary)),
                const Spacer(),
                GestureDetector(
                  onTap: () => onLapSelected(0),
                  child: Text('FASTEST',
                      style: GoogleFonts.barlow(
                          fontSize: 11, fontWeight: FontWeight.w700,
                          letterSpacing: 1.2, color: AppColors.primary)),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AppColors.primaryBorder),
          Expanded(
            child: ListView.builder(
              itemCount: laps.length,
              itemBuilder: (context, i) {
                final lap = laps[i];
                final isSelected = selectedLap == lap.lapNumber ||
                    (selectedLap == 0 && lap.isFastest);
                return GestureDetector(
                  onTap: () => onLapSelected(lap.lapNumber),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primaryDim
                          : Colors.transparent,
                      border: const Border(
                        bottom: BorderSide(
                            color: AppColors.cardBorder, width: 0.5),
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 56,
                          child: Text('LAP ${lap.lapNumber}',
                              style: GoogleFonts.barlowCondensed(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: isSelected
                                      ? AppColors.primary
                                      : AppColors.textPrimary)),
                        ),
                        const SizedBox(width: 16),
                        Text(lap.formattedTime,
                            style: GoogleFonts.barlow(
                                fontSize: 14,
                                color: lap.isFastest
                                    ? AppColors.success
                                    : AppColors.textSecondary,
                                fontWeight: lap.isFastest
                                    ? FontWeight.w600
                                    : FontWeight.w400)),
                        const Spacer(),
                        if (lap.isFastest)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text('FASTEST',
                                style: GoogleFonts.barlow(
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.2,
                                    color: AppColors.success)),
                          ),
                        if (isSelected && !lap.isFastest)
                          const Icon(Icons.check,
                              size: 16, color: AppColors.primary),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: bottomPad + 8),
        ],
      ),
    );
  }
}


// ── Stats row ─────────────────────────────────────────────────────────────────

class _StatsRow extends StatelessWidget {
  final TelemetryData data;
  final VoidCallback? onLapTap;

  const _StatsRow({required this.data, this.onLapTap});

  @override
  Widget build(BuildContext context) {
    final teamColor = AppColors.teamColor(data.team);
    final lapLabel = data.selectedLap == 0
        ? 'FASTEST LAP'
        : 'LAP ${data.selectedLap}';

    return Row(
      children: [
        Container(
          width: 3,
          height: 36,
          decoration: BoxDecoration(
            color: teamColor,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(data.team,
                  style: GoogleFonts.barlow(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      fontWeight: FontWeight.w500)),
              Text('${data.metricLabel} · ${data.session} · ${data.year}',
                  style: GoogleFonts.barlow(
                      fontSize: 12, color: AppColors.textMuted)),
            ],
          ),
        ),
        if (data.fastestLap != null)
          GestureDetector(
            onTap: onLapTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: onLapTap != null
                  ? BoxDecoration(
                      border: Border.all(color: AppColors.primaryBorder),
                      borderRadius: BorderRadius.circular(8),
                    )
                  : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(lapLabel,
                          style: GoogleFonts.barlow(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: AppColors.textSecondary)),
                      if (onLapTap != null) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.keyboard_arrow_down,
                            size: 14, color: AppColors.textSecondary),
                      ],
                    ],
                  ),
                  Text(
                    _formatLapTime(data.fastestLap!),
                    style: GoogleFonts.barlowCondensed(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.success),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _formatLapTime(double seconds) {
    final mins = (seconds ~/ 60);
    final secs = seconds % 60;
    if (mins > 0) return '$mins:${secs.toStringAsFixed(3).padLeft(6, '0')}';
    return secs.toStringAsFixed(3);
  }
}

// ── AI Insight Summary Card ───────────────────────────────────────────────────

class _InsightSummaryCard extends StatelessWidget {
  final String summary;
  final bool partial;

  const _InsightSummaryCard({required this.summary, required this.partial});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primaryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                    color: AppColors.primary, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text('AI INSIGHT',
                  style: GoogleFonts.barlow(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: AppColors.primary)),
              if (partial) ...[
                const Spacer(),
                Text('PARTIAL DATA',
                    style: GoogleFonts.barlow(
                        fontSize: 9,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        color: AppColors.warning)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(summary,
              style: GoogleFonts.barlow(
                  fontSize: 14, color: AppColors.textPrimary, height: 1.5)),
        ],
      ),
    );
  }
}

// ── Empty / Error states ──────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String message;
  const _EmptyState({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.bar_chart_outlined,
              color: AppColors.textMuted, size: 48),
          const SizedBox(height: 20),
          Text(message,
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(
                  color: AppColors.textSecondary, fontSize: 15)),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.wifi_off_outlined,
              color: AppColors.textMuted, size: 48),
          const SizedBox(height: 20),
          Text(message,
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(
                  color: AppColors.textSecondary, fontSize: 15)),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: onRetry,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.primaryBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('TAP TO RETRY',
                  style: GoogleFonts.barlow(
                      color: AppColors.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2)),
            ),
          ),
        ],
      ),
    );
  }
}
