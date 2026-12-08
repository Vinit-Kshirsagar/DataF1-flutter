import '../../../core/network/dio_client.dart';

class DriverStanding {
  final int position;
  final String code;
  final String fullName;
  final String team;
  final double points;
  final int wins;

  const DriverStanding({
    required this.position,
    required this.code,
    required this.fullName,
    required this.team,
    required this.points,
    required this.wins,
  });

  factory DriverStanding.fromJson(Map<String, dynamic> json) => DriverStanding(
        position: json['position'] as int,
        code: json['code'] as String,
        fullName: json['full_name'] as String,
        team: json['team'] as String,
        points: (json['points'] as num).toDouble(),
        wins: json['wins'] as int,
      );
}

class ConstructorStanding {
  final int position;
  final String team;
  final double points;
  final int wins;

  const ConstructorStanding({
    required this.position,
    required this.team,
    required this.points,
    required this.wins,
  });

  factory ConstructorStanding.fromJson(Map<String, dynamic> json) =>
      ConstructorStanding(
        position: json['position'] as int,
        team: json['team'] as String,
        points: (json['points'] as num).toDouble(),
        wins: json['wins'] as int,
      );
}

class ChampionshipStandings {
  final int year;
  final int round;
  final List<DriverStanding> drivers;
  final List<ConstructorStanding> constructors;

  const ChampionshipStandings({
    required this.year,
    required this.round,
    required this.drivers,
    required this.constructors,
  });

  factory ChampionshipStandings.fromJson(Map<String, dynamic> json) =>
      ChampionshipStandings(
        year: json['year'] as int,
        round: json['round'] as int? ?? 0,
        drivers: (json['drivers'] as List)
            .map((d) => DriverStanding.fromJson(d as Map<String, dynamic>))
            .toList(),
        constructors: (json['constructors'] as List)
            .map((c) => ConstructorStanding.fromJson(c as Map<String, dynamic>))
            .toList(),
      );
}

class StandingsRepository {
  Future<ChampionshipStandings> getStandings(int year) async {
    final response = await DioClient().dio.get('/standings/$year');
    return ChampionshipStandings.fromJson(response.data as Map<String, dynamic>);
  }
}
