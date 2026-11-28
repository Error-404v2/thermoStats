import 'db.dart';
import 'ui.dart';
import 'view_filter.dart';

/// The closest reading to each chosen time on each day, kept only if it is
/// within 15 minutes of that time. Key: midnight ts, then minute-of-day.
Map<int, Map<int, Reading>> slotted(List<Reading> rs, List<int> minutes) {
  final best = <int, Map<int, (int, Reading)>>{};
  for (final r in rs) {
    final d = tsToDate(r.ts);
    final day = dateToTs(DateTime(d.year, d.month, d.day));
    for (final m in minutes) {
      final want = dateToTs(DateTime(d.year, d.month, d.day, m ~/ 60, m % 60));
      final diff = (r.ts - want).abs();
      if (diff > 15 * 60) continue;
      final slot = best.putIfAbsent(day, () => {});
      final cur = slot[m];
      if (cur == null || diff < cur.$1) slot[m] = (diff, r);
    }
  }
  return {
    for (final e in best.entries)
      e.key: {for (final s in e.value.entries) s.key: s.value.$2}
  };
}

/// Readings at the chosen times of day (within 15 minutes of each).
/// Empty [minutes] returns [rs] unchanged.
List<Reading> filterByTimes(List<Reading> rs, List<int> minutes) {
  if (minutes.isEmpty) return rs;
  return [
    for (final day in slotted(rs, minutes).values) ...day.values
  ]..sort((a, b) => a.ts.compareTo(b.ts));
}

/// Average per [secs] bucket, stamped at the bucket middle.
List<Reading> _avgBuckets(List<Reading> rs, int secs) {
  final m = <int, Agg>{};
  for (final r in rs) {
    m.putIfAbsent(r.ts ~/ secs, Agg.new).add(r.t, r.h);
  }
  return [
    for (final e in m.entries)
      Reading(e.key * secs + secs ~/ 2, e.value.tAvg, e.value.hAvg, false)
  ];
}

/// Average per calendar month, stamped mid-month.
List<Reading> _monthly(List<Reading> rs, int year) {
  final m = <int, Agg>{};
  for (final r in rs) {
    m.putIfAbsent(tsToDate(r.ts).month, Agg.new).add(r.t, r.h);
  }
  return [
    for (final e in m.entries)
      Reading(dateToTs(DateTime(year, e.key, 15)), e.value.tAvg, e.value.hAvg,
          false)
  ];
}

/// The values a period shows (and that Export writes). Empty [minutes] means
/// the full log; otherwise only the readings at the chosen times of day.
/// Week and above with no times: averages (30 min / hourly / monthly).
List<Reading> shape(Period p, List<Reading> rs, List<int> minutes, DateTime from) {
  final on = minutes.isNotEmpty;
  return switch (p) {
    Period.day || Period.custom => filterByTimes(rs, minutes),
    Period.week => on ? filterByTimes(rs, minutes) : _avgBuckets(rs, 1800),
    Period.month => on ? filterByTimes(rs, minutes) : _avgBuckets(rs, 3600),
    Period.year => _monthly(on ? filterByTimes(rs, minutes) : rs, from.year),
  };
}
