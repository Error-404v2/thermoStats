import 'package:flutter/foundation.dart';

import 'db.dart';

/// The N exact times of day the user picked (default 2: 9:00 AM and 9:00 PM).
/// Used by the Month chart and by "Export selected times": every day of the
/// chosen month is sampled at these times.
class DailyTimes {
  /// Minutes since midnight, sorted.
  static final ValueNotifier<List<int>> minutes =
      ValueNotifier(const [9 * 60, 21 * 60]);

  static Future<void> load() async {
    final s = await Db.getMeta('dailyTimes');
    if (s == null || s.isEmpty) return;
    final v = s.split(',').map(int.tryParse).whereType<int>().toList()..sort();
    if (v.isNotEmpty) minutes.value = v;
  }

  static Future<void> set(List<int> v) async {
    final u = {...v}.toList()..sort();
    minutes.value = u;
    await Db.setMeta('dailyTimes', u.join(','));
  }

  /// Every day of [month] at each chosen time. Times after [until] are dropped
  /// (no point asking for readings in the future).
  static List<DateTime> forMonth(DateTime month, {DateTime? until}) {
    final days = DateTime(month.year, month.month + 1, 0).day;
    final out = <DateTime>[];
    for (var d = 1; d <= days; d++) {
      for (final m in minutes.value) {
        final t = DateTime(month.year, month.month, d, m ~/ 60, m % 60);
        if (until != null && t.isAfter(until)) continue;
        out.add(t);
      }
    }
    return out;
  }
}
