import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/loading_shimmer.dart';
import '../../telemetry/data/telemetry_repository.dart';
import '../bloc/home_bloc.dart';
import '../data/home_models.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final HomeBloc _bloc;

  @override
  void initState() {
    super.initState();
    _bloc = HomeBloc();
    _bloc.add(LoadRaces(year: DateTime.now().year));
  }

  @override
  void dispose() {
    _bloc.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _bloc,
      child: BlocListener<HomeBloc, HomeState>(
        listener: (context, state) {
          if (state is MetricSelectionReady) {
            // Series for every metric chip, ready while the list is on screen
            TelemetryRepository().prefetchDriver(
              year: state.year,
              round: state.selectedRace.round,
              session: state.selectedSession.key,
              driver: state.selectedDriver.code,
            );
          } else if (state is SelectionComplete) {
            context.push(
              '/telemetry',
              extra: {
                'race': state.race, 'year': state.year,
                'session': state.session,
                'driver': state.driver,
                'metric': state.metric,
              },
            );
            // Stay on the metric step so Back from the graph returns here.
            _bloc.add(RestoreMetricStep());
          }
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: BlocBuilder<HomeBloc, HomeState>(
              builder: (context, state) {
                return CustomScrollView(
                  slivers: [
                    _buildHeader(context, state),
                    SliverToBoxAdapter(
                      child: _buildBody(context, state),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────

  Widget _buildHeader(BuildContext context, HomeState state) {
    return SliverAppBar(
      backgroundColor: AppColors.background,
      expandedHeight: 148,
      floating: true,
      pinned: true,
      elevation: 0,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, color: AppColors.cardBorder),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF2A0A08), AppColors.background],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: 'DATA',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: Colors.white,
                            height: 0.9,
                          ),
                        ),
                        TextSpan(
                          text: 'F1',
                          style: GoogleFonts.barlowCondensed(
                            fontSize: 40,
                            fontWeight: FontWeight.w900,
                            fontStyle: FontStyle.italic,
                            color: AppColors.primary,
                            height: 0.9,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Read a lap without the engineering.',
                    style: GoogleFonts.barlow(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _subtitleForState(state),
                    style: GoogleFonts.barlow(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.6,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _subtitleForState(HomeState state) {
    if (state is SessionsLoaded || state is SessionsLoading) {
      return 'SELECT SESSION';
    } else if (state is DriversLoaded || state is DriversLoading) {
      return 'SELECT DRIVER';
    } else if (state is MetricSelectionReady) {
      return 'SELECT METRIC';
    }
    return 'SELECT RACE';
  }

  // ── Body ─────────────────────────────────────────────────────────────────

  Widget _buildBody(BuildContext context, HomeState state) {
    if (state is HomeLoading) {
      return const Padding(
        padding: EdgeInsets.only(top: 16),
        child: ListLoadingSkeleton(itemCount: 10),
      );
    }

    if (state is SessionsLoading || state is DriversLoading) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _backButton(context),
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: ListLoadingSkeleton(itemCount: 10),
          ),
        ],
      );
    }

    if (state is HomeError) {
      return _buildError(context, state.message);
    }

    if (state is RacesLoaded) {
      return _buildRaceList(context, state.races);
    }

    if (state is SessionsLoaded) {
      return _buildSessionList(context, state);
    }

    if (state is DriversLoaded) {
      return _buildDriverList(context, state);
    }

    if (state is MetricSelectionReady) {
      return _buildMetricList(context, state);
    }

    return const ListLoadingSkeleton();
  }

  // ── Error ─────────────────────────────────────────────────────────────────

  Widget _buildError(BuildContext context, String message) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.wifi_off_outlined,
              color: AppColors.textMuted, size: 48),
          const SizedBox(height: 20),
          Text(
            message,
            textAlign: TextAlign.center,
            style: GoogleFonts.barlow(
              color: AppColors.textSecondary,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: () => _bloc.add(LoadRaces(year: DateTime.now().year)),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.primaryBorder),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'TAP TO RETRY',
                style: GoogleFonts.barlow(
                  color: AppColors.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Race list ─────────────────────────────────────────────────────────────

  Widget _buildRaceList(BuildContext context, List<RaceModel> races) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    RaceModel? next;
    for (final race in races) {
      final dt = DateTime.tryParse(race.date);
      if (dt != null && !dt.isBefore(today)) {
        next = race;
        break;
      }
    }
    final List<RaceModel> rest;
    Widget? hero;
    if (next == null) {
      rest = races;
    } else {
      final featured = next;
      rest = races.where((race) => race.round != featured.round).toList();
      hero = _NextRaceHero(
        race: featured,
        year: now.year,
        onOpen: () => _bloc.add(RaceSelected(race: featured, year: now.year)),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _StepProgress(index: 0),
        if (hero != null) hero,
        _sectionLabel(hero == null ? '${now.year} SEASON' : 'FULL CALENDAR'),
        ...rest.map((race) => _RaceCard(
              race: race,
              year: now.year,
              isNext: false,
              onTap: () => _bloc.add(RaceSelected(race: race, year: now.year)),
            )),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── Session list ──────────────────────────────────────────────────────────

  Widget _buildSessionList(BuildContext context, SessionsLoaded state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _backButton(context),
        const _StepProgress(index: 1),
        _selectionBreadcrumb(state.selectedRace.name),
        _sectionLabel('SESSIONS'),
        ...state.sessions.map((session) => _SelectionTile(
              title: session.name,
              subtitle: session.key,
              onTap: () {
                TelemetryRepository().warmSession(
                  year: state.year,
                  round: state.selectedRace.round,
                  session: session.key,
                );
                _bloc.add(SessionSelected(session: session));
              },
            )),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── Driver list ───────────────────────────────────────────────────────────

  Widget _buildDriverList(BuildContext context, DriversLoaded state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _backButton(context),
        const _StepProgress(index: 2),
        _selectionBreadcrumb(
          '${state.selectedRace.name} · ${state.selectedSession.name}',
        ),
        _sectionLabel('DRIVERS'),
        ...state.drivers.map((driver) => _DriverTile(
              driver: driver,
              onTap: () => _bloc.add(DriverSelected(driver: driver)),
            )),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── Metric list ───────────────────────────────────────────────────────────

  Widget _buildMetricList(BuildContext context, MetricSelectionReady state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _backButton(context),
        const _StepProgress(index: 3),
        _selectionBreadcrumb(
          '${state.selectedRace.name} · ${state.selectedDriver.code}',
        ),
        _sectionLabel('TELEMETRY METRIC'),
        ...state.metrics.map((metric) => _SelectionTile(
              title: metric.label,
              subtitle: metric.unit,
              icon: _metricIcon(metric.key),
              onTap: () => _bloc.add(MetricSelected(metric: metric)),
            )),
        const SizedBox(height: 24),
      ],
    );
  }

  // ── Shared widgets ────────────────────────────────────────────────────────

  Widget _sectionLabel(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        label,
        style: GoogleFonts.barlow(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.8,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }

  Widget _selectionBreadcrumb(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Text(
        text,
        style: GoogleFonts.barlow(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.textSecondary,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _backButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: GestureDetector(
        onTap: () => _bloc.add(SelectionStepBack()),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.arrow_back_ios,
                size: 14, color: AppColors.textSecondary),
            const SizedBox(width: 4),
            Text(
              'BACK',
              style: GoogleFonts.barlow(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.2,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Race card ─────────────────────────────────────────────────────────────────

class _StepProgress extends StatelessWidget {
  final int index;
  static const _labels = ['Race', 'Session', 'Driver', 'Metric'];

  const _StepProgress({required this.index});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _labels.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 1,
                  margin: const EdgeInsets.only(top: 9),
                  color: i <= index ? AppColors.primary : AppColors.cardBorder,
                ),
              ),
            Column(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i <= index ? AppColors.primary : AppColors.surface,
                    border: Border.all(
                      color: i <= index ? AppColors.primary : AppColors.cardBorder,
                    ),
                  ),
                  child: Text(
                    '${i + 1}',
                    style: GoogleFonts.barlow(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: i <= index ? Colors.white : AppColors.textMuted,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _labels[i].toUpperCase(),
                  style: GoogleFonts.barlow(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: i == index ? AppColors.primary : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _NextRaceHero extends StatelessWidget {
  final RaceModel race;
  final int year;
  final VoidCallback onOpen;

  const _NextRaceHero({
    required this.race,
    required this.year,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF3A100C), AppColors.surface],
          ),
          border: Border.all(color: AppColors.primaryBorder),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NEXT ON THE CALENDAR',
                style: GoogleFonts.barlow(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.6,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                race.round.toString().padLeft(2, '0'),
                style: GoogleFonts.barlowCondensed(
                  fontSize: 42,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                  height: 0.9,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                race.name,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  fontStyle: FontStyle.italic,
                  color: Colors.white,
                  height: 1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${race.country} · ${race.circuit} · ${_formatRaceDate(race.date)}',
                style: GoogleFonts.barlow(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: onOpen,
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'OPEN TELEMETRY',
                          style: GoogleFonts.barlow(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => context.push(
                      '/results',
                      extra: {
                        'year': year,
                        'round': race.round,
                        'raceName': race.name,
                      },
                    ),
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        'RESULTS',
                        style: GoogleFonts.barlow(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RaceCard extends StatelessWidget {
  final RaceModel race;
  final int year;
  final bool isNext;
  final VoidCallback onTap;

  const _RaceCard({
    required this.race,
    required this.year,
    required this.isNext,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isNext ? AppColors.primaryBorder : AppColors.cardBorder,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Row(
          children: [
            GestureDetector(
              onTap: onTap,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: isNext ? AppColors.primary : AppColors.primaryDim,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      race.round.toString().padLeft(2, '0'),
                      style: GoogleFonts.barlowCondensed(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isNext ? Colors.white : AppColors.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: GestureDetector(
                onTap: onTap,
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            race.name,
                            style: GoogleFonts.barlow(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isNext) ...[
                          const SizedBox(width: 8),
                          Text(
                            'NEXT',
                            style: GoogleFonts.barlow(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.1,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${race.circuit} · ${_formatRaceDate(race.date)}',
                      style: GoogleFonts.barlow(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Results',
              onPressed: () => context.push(
                '/results',
                extra: {
                  'year': year,
                  'round': race.round,
                  'raceName': race.name,
                },
              ),
              icon: const Icon(Icons.emoji_events_outlined,
                  size: 18, color: AppColors.textSecondary),
            ),
            GestureDetector(
              onTap: onTap,
              child: const Icon(Icons.chevron_right,
                  color: AppColors.textMuted, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Generic selection tile ────────────────────────────────────────────────────

IconData _metricIcon(String key) {
  switch (key) {
    case 'brake':
      return Icons.album_outlined;
    case 'speed':
      return Icons.speed;
    case 'lap_time':
      return Icons.timer_outlined;
    case 'top_speed':
      return Icons.bolt;
    default:
      return Icons.linear_scale;
  }
}

String _formatRaceDate(String raw) {
  final dt = DateTime.tryParse(raw);
  if (dt == null) return raw;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${dt.day} ${months[dt.month - 1]}';
}

class _SelectionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData? icon;
  final VoidCallback onTap;

  const _SelectionTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.barlow(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.barlow(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right,
              color: AppColors.textMuted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Driver tile ───────────────────────────────────────────────────────────────

class _DriverTile extends StatelessWidget {
  final DriverModel driver;
  final VoidCallback onTap;

  const _DriverTile({required this.driver, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final teamColor = AppColors.teamColor(driver.team);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            // Team color bar
            Container(
              width: 4,
              height: 64,
              decoration: BoxDecoration(
                color: teamColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  bottomLeft: Radius.circular(12),
                ),
              ),
            ),
            const SizedBox(width: 14),
            // Driver code badge
            SizedBox(
              width: 52,
              child: Text(
                driver.code,
                style: GoogleFonts.barlowCondensed(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: teamColor,
                ),
              ),
            ),
            if (driver.number != null && driver.number!.isNotEmpty) ...[
              Text(
                driver.number!,
                style: GoogleFonts.barlow(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(width: 10),
            ],
            // Driver details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    driver.fullName,
                    style: GoogleFonts.barlow(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    driver.team,
                    style: GoogleFonts.barlow(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(right: 12),
              child: Icon(
                Icons.chevron_right,
                color: AppColors.textMuted,
                size: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
