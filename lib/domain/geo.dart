import 'dart:math' as math;

/// One reading from the phone's location service, frozen when it was taken.
/// WGS84 degrees; accuracy is the horizontal radius in metres the platform
/// reports.
class GeoFix {
  const GeoFix({
    required this.lat,
    required this.lng,
    required this.at,
    this.accuracyM,
    this.mocked = false,
  });

  final double lat;
  final double lng;

  /// When the platform says the fix was taken, UTC. Can be minutes older than
  /// the entry if the phone handed back a cached position.
  final DateTime at;

  /// Null when the platform gave no accuracy figure.
  final double? accuracyM;

  /// True when Android says the position came from a mock-location app.
  final bool mocked;

  Map<String, Object?> toJson() => {
    'lat': lat,
    'lng': lng,
    'at': at.toUtc().toIso8601String(),
    'accuracyM': accuracyM,
    'mocked': mocked,
  };

  static GeoFix fromJson(Map<String, Object?> j) => GeoFix(
    lat: (j['lat'] as num).toDouble(),
    lng: (j['lng'] as num).toDouble(),
    at: DateTime.parse(j['at'] as String).toUtc(),
    accuracyM: (j['accuracyM'] as num?)?.toDouble(),
    mocked: j['mocked'] as bool? ?? false,
  );
}

bool isValidCoordinate(double lat, double lng) =>
    lat.isFinite &&
    lng.isFinite &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180 &&
    // 0,0 is in the Gulf of Guinea: for India or the Philippines it only ever
    // means "no fix".
    !(lat == 0 && lng == 0);

const double _earthRadiusM = 6371008.8;

/// Great-circle distance in metres (haversine).
double distanceMetres(double lat1, double lng1, double lat2, double lng2) {
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * _earthRadiusM * math.asin(math.min(1, math.sqrt(a)));
}

String formatLatLng(double lat, double lng) =>
    '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';

/// The app's own working thresholds for calling a geotag doubtful. These are
/// not from any regulation; they are what a supervisor would question.
class GeoLimits {
  const GeoLimits({
    this.maxFixAge = const Duration(minutes: 2),
    this.maxAccuracyM = 100,
    this.maxDistanceFromAccountM = 300,
  });
  final Duration maxFixAge;
  final double maxAccuracyM;
  final double maxDistanceFromAccountM;
}

/// Every reason a geotag should not be taken at face value. An empty list is
/// the only state shown as a good geotag.
List<String> geoIssues({
  required GeoFix? fix,
  required String? failure,
  required DateTime recordedAt,
  double? accountLat,
  double? accountLng,
  GeoLimits limits = const GeoLimits(),
}) {
  if (fix == null) return ['No location: ${failure ?? 'none was taken'}'];
  if (!isValidCoordinate(fix.lat, fix.lng)) {
    return ['No usable location (the phone gave ${formatLatLng(fix.lat, fix.lng)})'];
  }
  final out = <String>[];
  final age = recordedAt.toUtc().difference(fix.at.toUtc());
  if (age > limits.maxFixAge) {
    out.add('Location is ${_age(age)} older than the entry (a cached position)');
  } else if (age.isNegative && -age > limits.maxFixAge) {
    out.add('Location time is ${_age(-age)} after the entry: the phone clock may be wrong');
  }
  final acc = fix.accuracyM;
  if (acc == null) {
    out.add('The phone gave no accuracy for this location');
  } else if (acc > limits.maxAccuracyM) {
    out.add('Location accurate only to ${acc.round()} m');
  }
  if (fix.mocked) out.add('The phone says this location came from a mock-location app');
  if (accountLat != null && accountLng != null) {
    final d = distanceMetres(fix.lat, fix.lng, accountLat, accountLng);
    if (d > limits.maxDistanceFromAccountM) {
      out.add('${_distance(d)} from the account’s listed location');
    }
  }
  return out;
}

String _age(Duration d) =>
    d.inMinutes >= 1 ? '${d.inMinutes} min' : '${d.inSeconds} s';

String _distance(double m) =>
    m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';
