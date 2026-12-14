import 'package:flutter_test/flutter_test.dart';
import 'package:radar_local/core/drive_log.dart';
import 'package:radar_local/core/night.dart';
import 'package:radar_local/core/radar.dart';
import 'package:radar_local/core/speed_limit.dart';

void main() {
  group('night mode', () {
    // València.
    const lat = 39.47, lon = -0.38;

    test('midday in summer is day, midnight in winter is night', () {
      expect(
        solarElevation(DateTime.utc(2026, 6, 21, 12), lat, lon),
        greaterThan(60),
      );
      expect(
        isNight(
          NightMode.auto,
          DateTime.utc(2026, 6, 21, 12),
          lat: lat,
          lon: lon,
        ),
        isFalse,
      );
      expect(
        isNight(
          NightMode.auto,
          DateTime.utc(2026, 12, 14, 23),
          lat: lat,
          lon: lon,
        ),
        isTrue,
      );
    });

    test('civil twilight after sunset is still day', () {
      // Sunset in València on 14 Dec is about 16:40 UTC; civil dusk ~17:10.
      expect(
        isNight(
          NightMode.auto,
          DateTime.utc(2026, 12, 14, 16, 50),
          lat: lat,
          lon: lon,
        ),
        isFalse,
      );
      expect(
        isNight(
          NightMode.auto,
          DateTime.utc(2026, 12, 14, 17, 30),
          lat: lat,
          lon: lon,
        ),
        isTrue,
      );
    });

    test('forced modes ignore the sun', () {
      final noon = DateTime.utc(2026, 6, 21, 12);
      expect(isNight(NightMode.on, noon, lat: lat, lon: lon), isTrue);
      expect(
        isNight(NightMode.off, DateTime.utc(2026, 1, 1, 0), lat: lat, lon: lon),
        isFalse,
      );
    });

    test('without position falls back to clock hours', () {
      expect(isNight(NightMode.auto, DateTime(2026, 12, 14, 22)), isTrue);
      expect(isNight(NightMode.auto, DateTime(2026, 12, 14, 12)), isFalse);
    });
  });

  group('drive log', () {
    test('round-trips without coordinates and counts fines', () {
      final log = DriveLog(startedAt: DateTime.utc(2026, 12, 14, 10))
        ..add(
          DriveEvent(
            time: DateTime.utc(2026, 12, 14, 10, 5),
            type: DriveEventType.approach,
            kind: RadarKind.fixed,
            name: 'A-7 PK 300',
            speedLimit: 120,
            speedKmh: 130,
          ),
        )
        ..add(
          DriveEvent(
            time: DateTime.utc(2026, 12, 14, 10, 6),
            type: DriveEventType.passed,
            kind: RadarKind.fixed,
            name: 'A-7 PK 300',
            speedLimit: 120,
            speedKmh: 131,
          ),
        )
        ..add(
          DriveEvent(
            time: DateTime.utc(2026, 12, 14, 10, 20),
            type: DriveEventType.sectionEnd,
            kind: RadarKind.section,
            speedLimit: 100,
            averageKmh: 98,
          ),
        );
      log.endedAt = DateTime.utc(2026, 12, 14, 11);
      final raw = log.encode();
      expect(raw, isNot(contains('lat')));
      final back = DriveLog.decode(raw)!;
      expect(back.events, hasLength(3));
      expect(back.endedAt, DateTime.utc(2026, 12, 14, 11));
      expect(back.radarCount, 2);
      expect(back.overLimitCount, 1);
      expect(back.events.last.zone, SpeedZone.within);
      expect(back.events.first.name, 'A-7 PK 300');
    });

    test('keeps only the newest events and ignores damaged data', () {
      final log = DriveLog(startedAt: DateTime.utc(2026));
      for (var i = 0; i < DriveLog.maxEvents + 5; i++) {
        log.add(
          DriveEvent(
            time: DateTime.utc(2026).add(Duration(seconds: i)),
            type: DriveEventType.approach,
            kind: RadarKind.fixed,
          ),
        );
      }
      expect(log.events, hasLength(DriveLog.maxEvents));
      expect(
        log.events.first.time,
        DateTime.utc(2026).add(const Duration(seconds: 5)),
      );
      expect(DriveLog.decode('{broken'), isNull);
      expect(DriveLog.decode(null), isNull);
    });
  });
}
