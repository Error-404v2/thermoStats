import 'package:flutter/material.dart';

import 'ble_service.dart';
import 'l10n.dart';
import 'main.dart' show ble;

/// Top bar under the app title: shows the selected sensor and its state.
/// Tap to open the picker and connect / disconnect sensors.
class SensorBar extends StatelessWidget {
  const SensorBar({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: ble,
      builder: (context, _) {
        final id = ble.deviceId;
        final on = ble.connected;
        final String text = id == null
            ? s.sensorNone
            : '${Nearby.label(id)}  ·  ${on ? s.connected : s.notConnected}';
        return Material(
          color: on ? cs.primaryContainer : cs.surfaceContainerHighest,
          child: InkWell(
            onTap: () => showSensorPicker(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Icon(on ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                    size: 18,
                    color: on ? cs.onPrimaryContainer : cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: on ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                          fontWeight: FontWeight.w500)),
                ),
                Icon(Icons.expand_more,
                    size: 20, color: on ? cs.onPrimaryContainer : cs.onSurfaceVariant),
              ]),
            ),
          ),
        );
      },
    );
  }
}

Future<void> showSensorPicker(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => const _SensorSheet(),
    );

class _SensorSheet extends StatelessWidget {
  const _SensorSheet();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: ListenableBuilder(
        listenable: ble,
        builder: (context, _) {
          final list = ble.nearbyList;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.nearbySensors, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(s.noNearby, style: TextStyle(color: cs.onSurfaceVariant)),
                ),
              for (final n in list) _row(context, s, n),
              const Divider(),
              if (ble.deviceId != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton.icon(
                    onPressed: () async {
                      await ble.disconnect();
                    },
                    icon: const Icon(Icons.link_off),
                    label: Text(s.disconnect),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, S s, Nearby n) {
    final isCurrent = n.id == ble.deviceId;
    final connected = isCurrent && ble.connected;
    final cs = Theme.of(context).colorScheme;
    final a = n.adv;
    final details = a == null
        ? 'RSSI ${n.rssi} dBm'
        : '${a.temp.toStringAsFixed(1)} °C · ${a.hum.toStringAsFixed(0)} % · RSSI ${n.rssi}';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(connected ? Icons.bluetooth_connected : Icons.bluetooth,
          color: connected ? cs.primary : cs.onSurfaceVariant),
      title: Text(Nearby.label(n.id)),
      subtitle: Text(details),
      trailing: isCurrent
          ? Chip(label: Text(connected ? s.connected : s.current))
          : FilledButton.tonal(
              onPressed: () async {
                await ble.selectDevice(n.id);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: Text(s.connect),
            ),
    );
  }
}
