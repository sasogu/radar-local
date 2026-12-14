import 'dart:convert';

import 'radar.dart';
import 'speed_limit.dart';

/// What happened at one radar during a drive.
enum DriveEventType { approach, passed, sectionEnd }

/// One alert of the last drive. It deliberately stores no coordinates:
/// only the time, the kind of radar, its public name and the speeds.
class DriveEvent {
  const DriveEvent({
    required this.time,
    required this.type,
    required this.kind,
    this.name = '',
    this.speedLimit,
    this.speedKmh,
    this.averageKmh,
  });

  final DateTime time;
  final DriveEventType type;
  final RadarKind kind;
  final String name;
  final int? speedLimit;
  final int? speedKmh;
  final int? averageKmh;

  /// Speed that matters for this event: the section average at the end of a
  /// section, otherwise the instantaneous speed.
  int? get relevantKmh =>
      type == DriveEventType.sectionEnd ? averageKmh : speedKmh;

  SpeedZone? get zone {
    final speed = relevantKmh;
    final limit = speedLimit;
    if (speed == null || limit == null || limit <= 0) return null;
    return SpeedLimit.zone(speed, limit);
  }

  Map<String, dynamic> toJson() => {
    'time': time.toUtc().toIso8601String(),
    'type': type.name,
    'kind': kind.name,
    if (name.isNotEmpty) 'name': name,
    'limit': ?speedLimit,
    'speed': ?speedKmh,
    'average': ?averageKmh,
  };

  factory DriveEvent.fromJson(Map<String, dynamic> json) => DriveEvent(
    time: DateTime.parse(json['time'] as String),
    type: DriveEventType.values.byName(json['type'] as String),
    kind: RadarKind.values.byName(json['kind'] as String),
    name: (json['name'] as String?) ?? '',
    speedLimit: (json['limit'] as num?)?.toInt(),
    speedKmh: (json['speed'] as num?)?.toInt(),
    averageKmh: (json['average'] as num?)?.toInt(),
  );
}

/// Alerts of a single drive, kept only until the next one starts.
class DriveLog {
  DriveLog({required this.startedAt, this.endedAt, List<DriveEvent>? events})
    : events = events ?? [];

  static const maxEvents = 300;

  final DateTime startedAt;
  DateTime? endedAt;
  final List<DriveEvent> events;

  void add(DriveEvent event) {
    events.add(event);
    if (events.length > maxEvents) events.removeAt(0);
  }

  /// Radars passed or sections finished above the fine threshold.
  int get overLimitCount => events
      .where((e) => e.type != DriveEventType.approach)
      .where((e) => e.zone == SpeedZone.fine)
      .length;

  int get radarCount =>
      events.where((e) => e.type != DriveEventType.approach).length;

  String encode() => jsonEncode({
    'started_at': startedAt.toUtc().toIso8601String(),
    'ended_at': ?endedAt?.toUtc().toIso8601String(),
    'events': events.map((e) => e.toJson()).toList(),
  });

  /// Returns null when the stored log is missing or unreadable.
  static DriveLog? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return DriveLog(
        startedAt: DateTime.parse(json['started_at'] as String),
        endedAt: json['ended_at'] == null
            ? null
            : DateTime.parse(json['ended_at'] as String),
        events: [
          for (final e in json['events'] as List)
            DriveEvent.fromJson(e as Map<String, dynamic>),
        ],
      );
    } catch (_) {
      return null;
    }
  }
}
