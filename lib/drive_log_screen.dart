import 'package:flutter/material.dart';

import 'core/drive_log.dart';
import 'core/radar.dart';
import 'core/speed_limit.dart';
import 'services/settings.dart';

/// Alerts of the last drive. Nothing here holds coordinates.
class DriveLogScreen extends StatefulWidget {
  const DriveLogScreen({required this.settings, super.key});
  final AppSettings settings;

  @override
  State<DriveLogScreen> createState() => _DriveLogScreenState();
}

class _DriveLogScreenState extends State<DriveLogScreen> {
  late DriveLog? _log = widget.settings.lastDrive;
  bool get _va => widget.settings.language == 'va';
  String tr(String va, String es) => _va ? va : es;

  String _time(DateTime time) {
    final t = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}';
  }

  String _date(DateTime time) {
    final t = time.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.day)}/${two(t.month)}/${t.year} ${_time(t)}';
  }

  String _kind(RadarKind kind) => switch (kind) {
    RadarKind.section => tr('Radar de tram', 'Radar de tramo'),
    RadarKind.redLight => tr('Radar de semàfor', 'Radar de semáforo'),
    RadarKind.phone => tr(
      'Càmera de cinturó i mòbil',
      'Cámara de cinturón y móvil',
    ),
    RadarKind.lineStop => tr(
      'Càmera de línia contínua o stop',
      'Cámara de línea continua o stop',
    ),
    RadarKind.fixed => tr('Radar fix', 'Radar fijo'),
  };

  String _type(DriveEventType type) => switch (type) {
    DriveEventType.approach => tr('Avís', 'Aviso'),
    DriveEventType.passed => tr('Pas', 'Paso'),
    DriveEventType.sectionEnd => tr('Fi de tram', 'Fin de tramo'),
  };

  Color? _color(SpeedZone? zone) => switch (zone) {
    null => null,
    SpeedZone.within => Colors.green.shade400,
    SpeedZone.tolerance => Colors.orange.shade400,
    SpeedZone.fine => Colors.red.shade400,
  };

  String _detail(DriveEvent event) {
    final parts = <String>[_type(event.type)];
    final speed = event.relevantKmh;
    if (speed != null) {
      parts.add(
        event.type == DriveEventType.sectionEnd
            ? tr('mitjana $speed km/h', 'media $speed km/h')
            : '$speed km/h',
      );
    }
    if (event.speedLimit != null) {
      parts.add(tr('límit ${event.speedLimit}', 'límite ${event.speedLimit}'));
    }
    return parts.join(' · ');
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Esborrar l’historial?', '¿Borrar el historial?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(tr('Cancel·la', 'Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(tr('Esborra', 'Borrar')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await widget.settings.clearLastDrive();
    if (mounted) setState(() => _log = null);
  }

  @override
  Widget build(BuildContext context) {
    final log = _log;
    final events = log?.events.reversed.toList() ?? const <DriveEvent>[];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Última conducció', 'Última conducción')),
        actions: [
          if (log != null)
            IconButton(
              onPressed: _clear,
              tooltip: tr('Esborra l’historial', 'Borrar el historial'),
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: log == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  tr(
                    'Encara no hi ha cap conducció guardada.',
                    'Todavía no hay ninguna conducción guardada.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView(
              children: [
                ListTile(
                  title: Text(
                    log.endedAt == null
                        ? tr(
                            'Inici: ${_date(log.startedAt)}',
                            'Inicio: ${_date(log.startedAt)}',
                          )
                        : '${_date(log.startedAt)} – ${_time(log.endedAt!)}',
                  ),
                  subtitle: Text(
                    [
                      tr(
                        '${log.radarCount} radars passats',
                        '${log.radarCount} radares pasados',
                      ),
                      if (log.overLimitCount > 0)
                        tr(
                          '${log.overLimitCount} per damunt del llindar de multa',
                          '${log.overLimitCount} por encima del umbral de multa',
                        ),
                    ].join(' · '),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    tr(
                      'Només es guarda la darrera conducció, sense coordenades GPS.',
                      'Solo se guarda la última conducción, sin coordenadas GPS.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const Divider(),
                if (events.isEmpty)
                  ListTile(title: Text(tr('Sense avisos', 'Sin avisos'))),
                for (final event in events)
                  ListTile(
                    leading: Text(
                      _time(event.time),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    title: Text(
                      event.name.isEmpty
                          ? _kind(event.kind)
                          : '${_kind(event.kind)} · ${event.name}',
                    ),
                    subtitle: Text(
                      _detail(event),
                      style: TextStyle(color: _color(event.zone)),
                    ),
                  ),
              ],
            ),
    );
  }
}
