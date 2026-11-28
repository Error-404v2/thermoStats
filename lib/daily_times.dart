import 'package:flutter/foundation.dart';

import 'db.dart';

/// The exact times of day the user picked (default 2: 9:00 AM and 9:00 PM).
/// Used by the Charts tab and by Export: every day of the chosen period is
/// sampled at these times. An empty list means "no filter, use every reading".
class DailyTimes {
  /// Minutes since midnight, sorted. May be empty.
  static final ValueNotifier<List<int>> minutes =
      ValueNotifier(const [9 * 60, 21 * 60]);

  static Future<void> load() async {
    final s = await Db.getMeta('dailyTimes');
    if (s == null || s.isEmpty) return; // never set: keep the defaults
    if (s == 'none') {
      minutes.value = const [];
      return;
    }
    final v = s.split(',').map(int.tryParse).whereType<int>().toList()..sort();
    minutes.value = v;
  }

  static Future<void> set(List<int> v) async {
    final u = {...v}.toList()..sort();
    minutes.value = u;
    await Db.setMeta('dailyTimes', u.isEmpty ? 'none' : u.join(','));
  }

  /// Every day in [from, to) at each chosen time. Times after [until] are
  /// dropped (no point asking for readings in the future).
  static List<DateTime> forRange(DateTime from, DateTime to, {DateTime? until}) {
    final out = <DateTime>[];
    for (var d = DateTime(from.year, from.month, from.day);
        d.isBefore(to);
        d = DateTime(d.year, d.month, d.day + 1)) {
      for (final m in minutes.value) {
        final t = DateTime(d.year, d.month, d.day, m ~/ 60, m % 60);
        if (until != null && t.isAfter(until)) continue;
        out.add(t);
      }
    }
    return out;
  }

  /// Every day of [month] at each chosen time.
  static List<DateTime> forMonth(DateTime month, {DateTime? until}) =>
      forRange(DateTime(month.year, month.month),
          DateTime(month.year, month.month + 1),
          until: until);
}
