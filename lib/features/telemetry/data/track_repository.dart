import '../../../core/network/dio_client.dart';

class TrackPoint {
  final double x;
  final double y;
  const TrackPoint(this.x, this.y);

  factory TrackPoint.fromJson(Map<String, dynamic> json) => TrackPoint(
        (json['x'] as num).toDouble(),
        (json['y'] as num).toDouble(),
      );
}

class TrackCorner {
  final int number;
  final String letter;
  final double x;
  final double y;
  final double? distance;

  const TrackCorner({
    required this.number,
    required this.letter,
    required this.x,
    required this.y,
    this.distance,
  });

  String get label => '$number$letter';

  factory TrackCorner.fromJson(Map<String, dynamic> json) => TrackCorner(
        number: json['number'] as int,
        letter: json['letter'] as String? ?? '',
        x: (json['x'] as num).toDouble(),
        y: (json['y'] as num).toDouble(),
        distance: json['distance'] == null ? null : (json['distance'] as num).toDouble(),
      );
}

class TrackMapData {
  final List<TrackPoint> outline;
  final List<TrackCorner> corners;

  const TrackMapData({required this.outline, required this.corners});

  factory TrackMapData.fromJson(Map<String, dynamic> json) => TrackMapData(
        outline: (json['outline'] as List)
            .map((p) => TrackPoint.fromJson(p as Map<String, dynamic>))
            .toList(),
        corners: (json['corners'] as List)
            .map((c) => TrackCorner.fromJson(c as Map<String, dynamic>))
            .toList(),
      );
}

class TrackRepository {
  Future<TrackMapData> getTrack({
    required int year,
    required int round,
    required String session,
  }) async {
    final response = await DioClient().dio.get(
      '/races/$year/$round/track',
      queryParameters: {'session': session},
    );
    return TrackMapData.fromJson(response.data as Map<String, dynamic>);
  }
}

/// Distance window covering one corner, from the previous corner to the next.
(double, double) cornerWindow(List<TrackCorner> corners, int index) {
  final corner = corners[index];
  final dist = corner.distance;
  if (dist == null) {
    const fallback = 180.0;
    final start = index * fallback;
    return (start, start + fallback);
  }
  final prev = index > 0 ? corners[index - 1].distance : 0.0;
  final next = index + 1 < corners.length ? corners[index + 1].distance : null;
  var start = prev == null ? dist - 80 : (prev + dist) / 2;
  var end = next == null ? dist + 120 : (dist + next) / 2;
  if (end - start < 140) {
    start = dist - 70;
    end = dist + 70;
  }
  if (start < 0) start = 0;
  return (start, end);
}
