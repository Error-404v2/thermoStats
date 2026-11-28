import 'package:flutter/material.dart';

import 'daily_times.dart';
import 'l10n.dart';
import 'ui.dart';

/// The chosen times of day as chips: tap to change, x to remove, + to add.
/// Shared by the Charts tab and the Export screen. Removing every time means
/// "no filter": the full log is used.
class TimesEditor extends StatelessWidget {
  final bool compact;
  const TimesEditor({super.key, this.compact = false});

  Future<void> _add(BuildContext context) async {
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 12, minute: 0));
    if (t == null) return;
    await DailyTimes.set([...DailyTimes.minutes.value, t.hour * 60 + t.minute]);
  }

  Future<void> _edit(BuildContext context, int old) async {
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: old ~/ 60, minute: old % 60));
    if (t == null) return;
    await DailyTimes.set([
      ...DailyTimes.minutes.value.where((m) => m != old),
      t.hour * 60 + t.minute
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final density = compact ? VisualDensity.compact : null;
    return ValueListenableBuilder<List<int>>(
      valueListenable: DailyTimes.minutes,
      builder: (context, mins, _) => Wrap(
        spacing: 6,
        runSpacing: compact ? 0 : 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.schedule, size: 18, color: cs.onSurfaceVariant),
          if (mins.isEmpty)
            Text(s.allTimes, style: TextStyle(color: cs.onSurfaceVariant)),
          for (final m in mins)
            InputChip(
              visualDensity: density,
              label: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(fmtClock(DateTime(2000, 1, 1, m ~/ 60, m % 60), s.ar),
                    style: tabular.copyWith(fontSize: compact ? 12 : null)),
              ),
              onPressed: () => _edit(context, m),
              onDeleted: () => DailyTimes.set(mins.where((x) => x != m).toList()),
            ),
          ActionChip(
            visualDensity: density,
            avatar: const Icon(Icons.add, size: 18),
            label: Text(s.addTime),
            onPressed: () => _add(context),
          ),
        ],
      ),
    );
  }
}
