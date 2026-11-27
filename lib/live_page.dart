import 'package:flutter/material.dart';

import 'ble_service.dart' show BleService;
import 'l10n.dart';
import 'main.dart' show ble;
import 'ui.dart';

class LivePage extends StatelessWidget {
  const LivePage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: ble,
      builder: (context, _) {
        final a = ble.live;
        final age = ble.liveAt == null
            ? null
            : DateTime.now().difference(ble.liveAt!).inSeconds;
        return RefreshIndicator(
          onRefresh: ble.quickRefresh, // quick: just a fresh reading
          child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                // How often the screen updates: 1s / 5s / 10s / 30s / 1m.
                Text(s.updateEvery,
                    style: TextStyle(fontSize: 11, color: cs.outline)),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                        visualDensity: VisualDensity.compact),
                    segments: [
                      for (final v in BleService.liveOptions)
                        ButtonSegment(
                            value: v, label: Text(s.liveLabel(v))),
                    ],
                    selected: {ble.liveSec},
                    onSelectionChanged: (v) => ble.setLiveInterval(v.first),
                  ),
                ),
                const SizedBox(height: 8),
                Text(s.pullHintLive,
                    style: TextStyle(fontSize: 11, color: cs.outline)),
                Text(ble.status(s),
                    style: TextStyle(color: cs.onSurfaceVariant)),
                if (ble.syncProgress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(value: ble.syncProgress),
                  ),
                const SizedBox(height: 24),
                Row(children: [
                  Expanded(
                      child: _Big(a == null ? '--' : a.temp.toStringAsFixed(1),
                          '°C', s.temperature, cs.primary)),
                  Expanded(
                      child: _Big(a == null ? '--' : a.hum.toStringAsFixed(0),
                          '%', s.humidity, cs.tertiary)),
                ]),
                const SizedBox(height: 24),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(children: [
                      _kv(s.sensor, ble.deviceId ?? s.notFoundYet),
                      _kv(s.battery,
                          a == null ? '--' : '${a.battPct}%  (${a.battMv} mV)'),
                      _kv(s.signal, a == null ? '--' : '${a.rssi} dBm'),
                      _kv(s.lastAdvert, age == null ? '--' : s.secondsAgo(age)),
                      _kv(s.appLogging, s.everyMin(ble.logSec ~/ 60)),
                      _kv(s.interval, s.minutes(ble.interval ~/ 60)),
                      _kv(s.stored, '${ble.dbCount}'),
                      _kv(
                          s.range,
                          ble.firstTs == null
                              ? '--'
                              : '${fmtTime(tsToDate(ble.firstTs!), s.ar)}\n'
                                  '${fmtTime(tsToDate(ble.lastTs!), s.ar)}'),
                      _kv(s.lastSync,
                          ble.lastSync == null ? s.never : fmtTime(ble.lastSync!, s.ar)),
                    ]),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: ble.syncProgress == null ? ble.sync : null,
                  icon: const Icon(Icons.sync),
                  label: Text(s.syncNow),
                ),
              ]),
        );
      },
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(k)),
          Text(v, textAlign: TextAlign.end, style: tabular),
        ]),
      );
}

class _Big extends BigReading {
  const _Big(String value, String unit, String label, Color color)
      : super(value: value, unit: unit, label: label, color: color);
}

/// The large temperature / humidity figure. Public for the layout tests.
class BigReading extends StatelessWidget {
  final String value, unit, label;
  final Color color;
  const BigReading(
      {super.key,
      required this.value,
      required this.unit,
      required this.label,
      required this.color});
  @override
  Widget build(BuildContext context) => Column(children: [
        // Shrinks to fit its half of the screen on narrow phones or with a
        // large system font, instead of overflowing.
        Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: value,
                  style: TextStyle(
                      fontSize: 56, fontWeight: FontWeight.w300, color: color)),
              TextSpan(text: unit, style: TextStyle(fontSize: 20, color: color)),
            ])),
          ),
        ),
        Text(label),
      ]);
}
