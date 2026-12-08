import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../home/bloc/home_bloc.dart';
import '../../home/data/home_models.dart';
import '../bloc/telemetry_bloc.dart';
import '../data/telemetry_models.dart';
import '../data/telemetry_repository.dart';
import '../data/track_repository.dart';
import 'widgets/focused_graph.dart';
import 'widgets/telemetry_chart.dart';
import 'widgets/track_map.dart';

/// The Telemetry tab — full explorer with driver comparison.
/// Users pick race → session → driver → metric, then optionally add a second driver.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  late final HomeBloc _homeBloc;
  late final TelemetryBloc _telemetryBloc;

  // Selections
  RaceModel? _race;
  SessionModel? _session;
  DriverModel? _driver1;
  DriverModel? _driver2;
  String _metric = 'throttle';
  TrackMapData? _track;
  String? _trackKey;
  int? _cornerIndex;
  int _cornerToken = 0;

  // Available drivers from session (for second driver picker)
  List<DriverModel> _availableDrivers = [];

  @override
  void initState() {
    super.initState();
    _homeBloc = HomeBloc();
    _telemetryBloc = TelemetryBloc();
    _homeBloc.add(LoadRaces(year: DateTime.now().year));
  }

  @override
  void dispose() {
    _homeBloc.close();
    _telemetryBloc.close();
    super.dispose();
  }

  void _loadTrack(int round, String session) {
    final key = '$round:$session';
    if (_trackKey == key) return;
    _trackKey = key;
    _track = null;
    _cornerIndex = null;
    TrackRepository()
        .getTrack(year: DateTime.now().year, round: round, session: session)
        .then((track) {
      if (!mounted || _trackKey != key) return;
      setState(() => _track = track);
    }).catchError((_) {});
  }

  List<TurnMark> _turnMarks() {
    final map = _track;
    if (map == null ||
        map.corners.isEmpty ||
        _metric == 'lap_time' ||
        _metric == 'top_speed') {
      return const [];
    }
    final known = map.corners.where((c) => c.distance != null).length;
    if (known == map.corners.length) {
      return [
        for (final corner in map.corners)
          TurnMark(distance: corner.distance!, label: 'T${corner.label}'),
      ];
    }
    return [
      for (var i = 0; i < map.corners.length; i++)
        TurnMark(
          distance: map.corners[i].distance ??
              (5000 * (i + 0.5) / map.corners.length),
          label: 'T${map.corners[i].label}',
        ),
    ];
  }

  (double, double)? _cornerRange() {
    final map = _track;
    final index = _cornerIndex;
    if (_metric == 'lap_time' || _metric == 'top_speed') return null;
    if (map == null || index == null || index >= map.corners.length) return null;
    return cornerWindow(map.corners, index);
  }

  void _onCorner(int index) {
    setState(() {
      _cornerIndex = _cornerIndex == index ? null : index;
      _cornerToken++;
    });
  }

  void _loadTelemetry() {
    if (_race == null || _session == null || _driver1 == null) return;
    setState(() { _driver2 = null; });
    _telemetryBloc.add(LoadTelemetry(
      year: DateTime.now().year,
      round: _race!.round,
      session: _session!.key,
      driver: _driver1!.code,
      metric: _metric,
    ));
  }

  void _loadComparison() {
    if (_race == null || _session == null || _driver1 == null || _driver2 == null) return;
    _telemetryBloc.add(LoadComparison(
      year: DateTime.now().year,
      round: _race!.round,
      session: _session!.key,
      driver1: _driver1!.code,
      driver2: _driver2!.code,
      metric: _metric,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider.value(value: _homeBloc),
        BlocProvider.value(value: _telemetryBloc),
      ],
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: RichText(
            text: TextSpan(children: [
              TextSpan(
                text: 'TELEMETRY',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                ),
              ),
              TextSpan(
                text: ' EXPLORER',
                style: GoogleFonts.barlowCondensed(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: AppColors.primary,
                ),
              ),
            ]),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AppColors.primaryBorder),
          ),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Selection controls ──────────────────────────────────────
              _SelectionCard(
                homeBloc: _homeBloc,
                selectedRace: _race,
                selectedSession: _session,
                selectedDriver: _driver1,
                selectedMetric: _metric,
                onRaceSelected: (race) {
                  setState(() {
                    _race = race;
                    _session = null;
                    _driver1 = null;
                    _driver2 = null;
                    _availableDrivers = [];
                  });
                  _homeBloc.add(RaceSelected(race: race, year: DateTime.now().year));
                },
                onSessionSelected: (session) {
                  setState(() {
                    _session = session;
                    _driver1 = null;
                    _driver2 = null;
                    _availableDrivers = [];
                  });
                  if (_race != null) {
                    TelemetryRepository().warmSession(
                      year: DateTime.now().year,
                      round: _race!.round,
                      session: session.key,
                    );
                    _loadTrack(_race!.round, session.key);
                  }
                  _homeBloc.add(SessionSelected(session: session));
                },
                onDriverSelected: (driver, allDrivers) {
                  setState(() {
                    _driver1 = driver;
                    _driver2 = null;
                    _availableDrivers = allDrivers;
                  });
                  if (_race != null && _session != null) {
                    TelemetryRepository().prefetchDriver(
                      year: DateTime.now().year,
                      round: _race!.round,
                      session: _session!.key,
                      driver: driver.code,
                    );
                  }
                  _loadTelemetry();
                },
                onMetricSelected: (metric) {
                  if (metric == _metric) return;
                  setState(() => _metric = metric);
                  if (_driver1 != null) _loadTelemetry();
                },
              ),

              const SizedBox(height: 16),

              // ── Graph area ────────────────────────────────────────────────
              BlocBuilder<TelemetryBloc, TelemetryState>(
                builder: (context, state) {
                  if (state is TelemetryLoading) {
                    return const GraphLoadingSkeleton();
                  }
                  if (state is TelemetryEmpty) {
                    return _EmptyPlaceholder(message: state.message);
                  }
                  if (state is TelemetryError) {
                    return _EmptyPlaceholder(message: state.message);
                  }
                  if (state is TelemetryLoaded) {
                    return Column(
                      children: [
                        if (state.isRefreshing)
                          const Padding(
                            padding: EdgeInsets.only(bottom: 8),
                            child: LinearProgressIndicator(
                              minHeight: 2,
                              backgroundColor: Colors.transparent,
                              color: AppColors.primary,
                            ),
                          ),
                        if (_track != null &&
                            (_track!.outline.isNotEmpty || _track!.corners.isNotEmpty) &&
                            state.data.metric != 'lap_time' &&
                            state.data.metric != 'top_speed') ...[
                          TrackMap(
                            track: _track!,
                            selectedIndex: _cornerIndex,
                            onCornerSelected: _onCorner,
                          ),
                          const SizedBox(height: 12),
                        ],
                        FocusedGraph(
                          series: [
                            TelemetrySeries(
                              label: state.data.driver,
                              color: AppColors.teamColor(state.data.team),
                              points: state.data.data,
                            ),
                          ],
                          metric: state.data.metric,
                          metricUnit: state.data.metricUnit,
                          exportTitle:
                              '${state.data.driver} · ${state.data.metricLabel}',
                          exportSubtitle: _cornerIndex == null || _track == null
                              ? state.data.driverFullName
                              : '${state.data.driverFullName} · Turn ${_track!.corners[_cornerIndex!].label}',
                          turns: _turnMarks(),
                          cornerToken: _cornerToken,
                          cornerStart: _cornerRange()?.$1,
                          cornerEnd: _cornerRange()?.$2,
                          requests: [
                            WindowRequest(
                              year: state.data.year,
                              round: state.data.round,
                              session: state.data.session,
                              driver: state.data.driver,
                              metric: state.data.metric,
                              lapNumber: state.data.selectedLap,
                              color: AppColors.teamColor(state.data.team),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Compare button
                        if (_availableDrivers.length > 1)
                          _CompareButton(
                            driver1: _driver1!,
                            driver2: _driver2,
                            availableDrivers: _availableDrivers,
                            onDriver2Selected: (d) {
                              setState(() => _driver2 = d);
                              _loadComparison();
                            },
                          ),
                        const SizedBox(height: 16),
                        _InsightCard(
                          summary: state.data.summary,
                          pending: state.insightPending,
                        ),
                      ],
                    );
                  }
                  if (state is ComparisonLoaded) {
                    return Column(
                      children: [
                        _ComparisonGraph(
                          data: state.data,
                          track: _track,
                          cornerIndex: _cornerIndex,
                          cornerToken: _cornerToken,
                          onCornerSelected: _onCorner,
                        ),
                        const SizedBox(height: 16),
                        if (_availableDrivers.length > 1)
                          _CompareButton(
                            driver1: _driver1!,
                            driver2: _driver2,
                            availableDrivers: _availableDrivers,
                            onDriver2Selected: (d) {
                              setState(() => _driver2 = d);
                              _loadComparison();
                            },
                          ),
                        const SizedBox(height: 16),
                        _InsightCard(
                          summary: state.data.summary,
                          pending: state.insightPending,
                        ),
                      ],
                    );
                  }
                  // Initial state — show placeholder
                  return const _EmptyPlaceholder(
                    message: 'Pick a race, a session, and a driver.\nThe lap draws here.',
                  );
                },
              ),

              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Selection card ─────────────────────────────────────────────────────────────

class _SelectionCard extends StatelessWidget {
  final HomeBloc homeBloc;
  final RaceModel? selectedRace;
  final SessionModel? selectedSession;
  final DriverModel? selectedDriver;
  final String selectedMetric;
  final void Function(RaceModel) onRaceSelected;
  final void Function(SessionModel) onSessionSelected;
  final void Function(DriverModel, List<DriverModel>) onDriverSelected;
  final void Function(String) onMetricSelected;

  static const _metrics = [
    {'key': 'throttle', 'label': 'Throttle'},
    {'key': 'brake', 'label': 'Brake'},
    {'key': 'speed', 'label': 'Speed'},
    {'key': 'lap_time', 'label': 'Lap Time'},
    {'key': 'top_speed', 'label': 'Top Speed'},
  ];

  const _SelectionCard({
    required this.homeBloc,
    required this.selectedRace,
    required this.selectedSession,
    required this.selectedDriver,
    required this.selectedMetric,
    required this.onRaceSelected,
    required this.onSessionSelected,
    required this.onDriverSelected,
    required this.onMetricSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: BlocBuilder<HomeBloc, HomeState>(
        bloc: homeBloc,
        builder: (context, state) {
          return Column(
            children: [
              // Race selector
              _SelectorTile(
                label: 'RACE',
                value: selectedRace?.name ?? 'Select Race',
                hasValue: selectedRace != null,
                onTap: () => _showRacePicker(context, state),
              ),
              const Divider(height: 1, color: AppColors.cardBorder),
              // Session selector
              _SelectorTile(
                label: 'SESSION',
                value: selectedSession?.name ?? 'Select Session',
                hasValue: selectedSession != null,
                enabled: selectedRace != null,
                onTap: selectedRace != null
                    ? () => _showSessionPicker(context, state)
                    : null,
              ),
              const Divider(height: 1, color: AppColors.cardBorder),
              // Driver selector
              _SelectorTile(
                label: 'DRIVER',
                value: selectedDriver != null
                    ? '${selectedDriver!.code} · ${selectedDriver!.fullName}'
                    : 'Select Driver',
                hasValue: selectedDriver != null,
                enabled: selectedSession != null,
                onTap: selectedSession != null
                    ? () => _showDriverPicker(context, state)
                    : null,
              ),
              const Divider(height: 1, color: AppColors.cardBorder),
              // Metric chips
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('METRIC',
                        style: GoogleFonts.barlow(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                            color: AppColors.textSecondary)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: _metrics.map((m) {
                        final isActive = selectedMetric == m['key'];
                        return GestureDetector(
                          onTap: () => onMetricSelected(m['key']!),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? AppColors.primary
                                  : AppColors.background,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isActive
                                    ? AppColors.primary
                                    : AppColors.cardBorder,
                              ),
                            ),
                            child: Text(m['label']!,
                                style: GoogleFonts.barlow(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: isActive
                                        ? Colors.white
                                        : AppColors.textSecondary)),
                          ),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRacePicker(BuildContext context, HomeState state) {
    List<RaceModel> races = [];
    if (state is RacesLoaded) races = state.races;

    if (races.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading races...')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, controller) => _PickerSheet(
          title: 'SELECT RACE',
          items: races.map((r) => _PickerItem(
            label: r.name,
            subtitle: r.date,
            badge: 'R${r.round}',
            onTap: () {
              Navigator.pop(context);
              onRaceSelected(r);
            },
          )).toList(),
          scrollController: controller,
        ),
      ),
    );
  }

  void _showSessionPicker(BuildContext context, HomeState state) {
    List<SessionModel> sessions = [];
    if (state is SessionsLoaded) sessions = state.sessions;

    if (sessions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading sessions...')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _PickerSheet(
        title: 'SELECT SESSION',
        items: sessions.map((s) => _PickerItem(
          label: s.name,
          subtitle: s.key,
          onTap: () {
            Navigator.pop(context);
            onSessionSelected(s);
          },
        )).toList(),
      ),
    );
  }

  void _showDriverPicker(BuildContext context, HomeState state) {
    List<DriverModel> drivers = [];
    if (state is DriversLoaded) drivers = state.drivers;

    if (drivers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Loading drivers...')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, controller) => _PickerSheet(
          title: 'SELECT DRIVER',
          items: drivers.map((d) => _PickerItem(
            label: d.fullName,
            subtitle: d.team,
            badge: d.code,
            teamColor: AppColors.teamColor(d.team),
            onTap: () {
              Navigator.pop(context);
              onDriverSelected(d, drivers);
            },
          )).toList(),
          scrollController: controller,
        ),
      ),
    );
  }
}

// ── Selector tile ─────────────────────────────────────────────────────────────

class _SelectorTile extends StatelessWidget {
  final String label;
  final String value;
  final bool hasValue;
  final bool enabled;
  final VoidCallback? onTap;

  const _SelectorTile({
    required this.label,
    required this.value,
    this.hasValue = false,
    this.enabled = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              child: Text(label,
                  style: GoogleFonts.barlow(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                      color: AppColors.textSecondary)),
            ),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.barlow(
                  fontSize: 14,
                  fontWeight:
                      hasValue ? FontWeight.w600 : FontWeight.w400,
                  color: enabled
                      ? (hasValue
                          ? AppColors.textPrimary
                          : AppColors.textSecondary)
                      : AppColors.textMuted,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Icon(Icons.keyboard_arrow_down,
                size: 18,
                color:
                    enabled ? AppColors.textSecondary : AppColors.textMuted),
          ],
        ),
      ),
    );
  }
}

// ── Generic picker sheet ──────────────────────────────────────────────────────

class _PickerItem {
  final String label;
  final String? subtitle;
  final String? badge;
  final Color? teamColor;
  final VoidCallback onTap;

  const _PickerItem({
    required this.label,
    this.subtitle,
    this.badge,
    this.teamColor,
    required this.onTap,
  });
}

class _PickerSheet extends StatelessWidget {
  final String title;
  final List<_PickerItem> items;
  final ScrollController? scrollController;

  const _PickerSheet({
    required this.title,
    required this.items,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.textMuted,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Text(title,
              style: GoogleFonts.barlow(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.5,
                  color: AppColors.textSecondary)),
        ),
        const Divider(height: 1, color: AppColors.primaryBorder),
        Flexible(
          child: ListView.builder(
            controller: scrollController,
            shrinkWrap: scrollController == null,
            itemCount: items.length,
            itemBuilder: (context, i) {
              final item = items[i];
              return GestureDetector(
                onTap: item.onTap,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 20, vertical: 14),
                  decoration: const BoxDecoration(
                    border: Border(
                        bottom: BorderSide(
                            color: AppColors.cardBorder, width: 0.5)),
                  ),
                  child: Row(
                    children: [
                      if (item.teamColor != null)
                        Container(
                          width: 3,
                          height: 32,
                          margin: const EdgeInsets.only(right: 12),
                          decoration: BoxDecoration(
                            color: item.teamColor,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      if (item.badge != null && item.teamColor == null)
                        Container(
                          width: 40,
                          height: 32,
                          margin: const EdgeInsets.only(right: 12),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: AppColors.primaryDim,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(item.badge!,
                              style: GoogleFonts.barlowCondensed(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primary)),
                        ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.label,
                                style: GoogleFonts.barlow(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary)),
                            if (item.subtitle != null)
                              Text(item.subtitle!,
                                  style: GoogleFonts.barlow(
                                      fontSize: 12,
                                      color: AppColors.textSecondary)),
                          ],
                        ),
                      ),
                      if (item.badge != null && item.teamColor != null)
                        Text(item.badge!,
                            style: GoogleFonts.barlowCondensed(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                fontStyle: FontStyle.italic,
                                color: AppColors.textPrimary)),
                      const Icon(Icons.chevron_right,
                          color: AppColors.textMuted, size: 20),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
      ],
    );
  }
}

// ── Compare button ────────────────────────────────────────────────────────────

class _CompareButton extends StatelessWidget {
  final DriverModel driver1;
  final DriverModel? driver2;
  final List<DriverModel> availableDrivers;
  final void Function(DriverModel) onDriver2Selected;

  const _CompareButton({
    required this.driver1,
    required this.driver2,
    required this.availableDrivers,
    required this.onDriver2Selected,
  });

  @override
  Widget build(BuildContext context) {
    final others = availableDrivers
        .where((d) => d.code != driver1.code)
        .toList();

    return GestureDetector(
      onTap: () => _showDriverPicker(context, others),
      child: Container(
        width: double.infinity,
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
              color: driver2 != null
                  ? AppColors.primary
                  : AppColors.primaryBorder),
        ),
        child: Row(
          children: [
            Icon(Icons.compare_arrows,
                color: driver2 != null
                    ? AppColors.primary
                    : AppColors.textSecondary,
                size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                driver2 != null
                    ? 'Comparing: ${driver1.code} vs ${driver2!.code}'
                    : 'Compare with another driver',
                style: GoogleFonts.barlow(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: driver2 != null
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
              ),
            ),
            Icon(Icons.keyboard_arrow_down,
                color: AppColors.textSecondary, size: 18),
          ],
        ),
      ),
    );
  }

  void _showDriverPicker(BuildContext context, List<DriverModel> drivers) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        expand: false,
        builder: (_, controller) => _PickerSheet(
          title: 'COMPARE WITH',
          items: drivers
              .map((d) => _PickerItem(
                    label: d.fullName,
                    subtitle: d.team,
                    badge: d.code,
                    teamColor: AppColors.teamColor(d.team),
                    onTap: () {
                      Navigator.pop(context);
                      onDriver2Selected(d);
                    },
                  ))
              .toList(),
          scrollController: controller,
        ),
      ),
    );
  }
}

// ── Comparison graph ──────────────────────────────────────────────────────────

class _ComparisonGraph extends StatelessWidget {
  final ComparisonData data;
  final TrackMapData? track;
  final int? cornerIndex;
  final int cornerToken;
  final ValueChanged<int> onCornerSelected;

  const _ComparisonGraph({
    required this.data,
    required this.track,
    required this.cornerIndex,
    required this.cornerToken,
    required this.onCornerSelected,
  });

  List<TurnMark> _turnMarksFor(TrackMapData? map, String metric) {
    if (map == null ||
        map.corners.isEmpty ||
        metric == 'lap_time' ||
        metric == 'top_speed') {
      return const [];
    }
    final known = map.corners.where((c) => c.distance != null).length;
    if (known == map.corners.length) {
      return [
        for (final corner in map.corners)
          TurnMark(distance: corner.distance!, label: 'T${corner.label}'),
      ];
    }
    return [
      for (var i = 0; i < map.corners.length; i++)
        TurnMark(
          distance: map.corners[i].distance ??
              (5000 * (i + 0.5) / map.corners.length),
          label: 'T${map.corners[i].label}',
        ),
    ];
  }

  (double, double)? _range() {
    final map = track;
    final index = cornerIndex;
    if (data.metric == 'lap_time' || data.metric == 'top_speed') return null;
    if (map == null || index == null || index >= map.corners.length) return null;
    return cornerWindow(map.corners, index);
  }

  @override
  Widget build(BuildContext context) {
    final d1 = data.driver1;
    final d2 = data.driver2;
    final color1 = AppColors.teamColor(d1.team);
    final rawColor2 = AppColors.teamColor(d2.team);
    final color2 = rawColor2 == color1 ? Colors.cyanAccent : rawColor2;

    if (d1.data.isEmpty && d2.data.isEmpty) return const SizedBox.shrink();

    final series = [
      TelemetrySeries(label: d1.driver, color: color1, points: d1.data),
      TelemetrySeries(label: d2.driver, color: color2, points: d2.data),
    ];
    return Column(
      children: [
        if (track != null &&
            (track!.outline.isNotEmpty || track!.corners.isNotEmpty) &&
            data.metric != 'lap_time' &&
            data.metric != 'top_speed') ...[
          TrackMap(
            track: track!,
            selectedIndex: cornerIndex,
            onCornerSelected: onCornerSelected,
          ),
          const SizedBox(height: 12),
        ],
        FocusedGraph(
          series: series,
          metric: data.metric,
          metricUnit: data.metricUnit,
          exportTitle: '${d1.driver} vs ${d2.driver} · ${data.metricLabel}',
          exportSubtitle: cornerIndex == null || track == null
              ? '${d1.team} · ${d2.team}'
              : '${d1.team} · ${d2.team} · Turn ${track!.corners[cornerIndex!].label}',
          turns: _turnMarksFor(track, data.metric),
          cornerToken: cornerToken,
          cornerStart: _range()?.$1,
          cornerEnd: _range()?.$2,
          requests: [
            WindowRequest(
              year: data.year,
              round: data.round,
              session: data.session,
              driver: d1.driver,
              metric: data.metric,
              lapNumber: d1.selectedLap,
              color: color1,
            ),
            WindowRequest(
              year: data.year,
              round: data.round,
              session: data.session,
              driver: d2.driver,
              metric: data.metric,
              lapNumber: d2.selectedLap,
              color: color2,
            ),
          ],
        ),
      ],
    );
  }
}

// ── Insight card ──────────────────────────────────────────────────────────────

class _InsightCard extends StatelessWidget {
  final String summary;
  final bool pending;
  const _InsightCard({required this.summary, this.pending = false});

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
          Row(children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                  color: AppColors.primary, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Text(pending ? 'READING THE TRACE' : 'AI INSIGHT',
                style: GoogleFonts.barlow(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: AppColors.primary)),
            if (pending) ...[
              const SizedBox(width: 8),
              const SizedBox(
                width: 10,
                height: 10,
                child: CircularProgressIndicator(
                  strokeWidth: 1.5,
                  color: AppColors.primary,
                ),
              ),
            ],
          ]),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              summary,
              key: ValueKey(summary),
              style: GoogleFonts.barlow(
                  fontSize: 14, color: AppColors.textPrimary, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Empty placeholder ─────────────────────────────────────────────────────────

class _EmptyPlaceholder extends StatelessWidget {
  final String message;
  const _EmptyPlaceholder({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 220,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.primaryDim,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.show_chart, color: AppColors.primary, size: 26),
          ),
          const SizedBox(height: 14),
          Text(message,
              textAlign: TextAlign.center,
              style: GoogleFonts.barlow(
                  color: AppColors.textSecondary, fontSize: 14, height: 1.4)),
        ],
      ),
    );
  }
}
