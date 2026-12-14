import 'dart:math' as math;

/// How the driving screen picks its dimmed night look.
enum NightMode { auto, on, off }

/// Approximate solar elevation in degrees (NOAA simplified formulas,
/// accurate to well under a degree, enough to tell day from night).
double solarElevation(DateTime time, double lat, double lon) {
  final utc = time.toUtc();
  final startOfYear = DateTime.utc(utc.year);
  final dayOfYear = utc.difference(startOfYear).inDays + 1;
  final hours = utc.hour + utc.minute / 60 + utc.second / 3600;
  final gamma = 2 * math.pi / 365 * (dayOfYear - 1 + (hours - 12) / 24);
  final eqTime =
      229.18 *
      (0.000075 +
          0.001868 * math.cos(gamma) -
          0.032077 * math.sin(gamma) -
          0.014615 * math.cos(2 * gamma) -
          0.040849 * math.sin(2 * gamma));
  final decl =
      0.006918 -
      0.399912 * math.cos(gamma) +
      0.070257 * math.sin(gamma) -
      0.006758 * math.cos(2 * gamma) +
      0.000907 * math.sin(2 * gamma) -
      0.002697 * math.cos(3 * gamma) +
      0.00148 * math.sin(3 * gamma);
  final trueSolarMinutes = hours * 60 + eqTime + 4 * lon;
  final hourAngle = (trueSolarMinutes / 4 - 180) * math.pi / 180;
  final latRad = lat * math.pi / 180;
  final cosZenith =
      math.sin(latRad) * math.sin(decl) +
      math.cos(latRad) * math.cos(decl) * math.cos(hourAngle);
  final zenith = math.acos(cosZenith.clamp(-1.0, 1.0));
  return 90 - zenith * 180 / math.pi;
}

/// Whether the dimmed screen should be used. With no position, falls back to
/// local clock hours (21:00–07:00).
bool isNight(NightMode mode, DateTime now, {double? lat, double? lon}) {
  switch (mode) {
    case NightMode.on:
      return true;
    case NightMode.off:
      return false;
    case NightMode.auto:
      if (lat != null && lon != null && lat.isFinite && lon.isFinite) {
        // Civil twilight: the sky is still bright until the sun is 6° down.
        return solarElevation(now, lat, lon) < -6;
      }
      final hour = now.toLocal().hour;
      return hour >= 21 || hour < 7;
  }
}
