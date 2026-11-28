import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show DateTimeRange;

import 'l10n.dart';

enum Period { day, week, month, year, custom }

/// The period the Charts tab is showing. The Export button opens with it, so
/// what you export is what you are looking at.
final ValueNotifier<(Period, DateTime)> chartPeriod =
    ValueNotifier((Period.day, DateTime.now()));

/// Start (inclusive) and end (exclusive) of the period containing [a].
/// Weeks start on Saturday in Arabic, Monday otherwise.
(DateTime, DateTime) periodSpan(Period p, DateTime a,
    {required bool satWeek, DateTimeRange? custom}) {
  switch (p) {
    case Period.day:
      return (DateTime(a.year, a.month, a.day), DateTime(a.year, a.month, a.day + 1));
    case Period.week:
      final first = satWeek ? DateTime.saturday : DateTime.monday;
      final back = (a.weekday - first + 7) % 7;
      final s = DateTime(a.year, a.month, a.day - back);
      return (s, DateTime(s.year, s.month, s.day + 7));
    case Period.month:
      return (DateTime(a.year, a.month), DateTime(a.year, a.month + 1));
    case Period.year:
      return (DateTime(a.year), DateTime(a.year + 1));
    case Period.custom:
      final r = custom ?? DateTimeRange(start: a, end: a);
      final s = r.start, e = r.end;
      return (DateTime(s.year, s.month, s.day), DateTime(e.year, e.month, e.day + 1));
  }
}

DateTime shiftAnchor(Period p, DateTime a, int dir) => switch (p) {
      Period.day => DateTime(a.year, a.month, a.day + dir),
      Period.week => DateTime(a.year, a.month, a.day + 7 * dir),
      Period.month => DateTime(a.year, a.month + dir, 1),
      Period.year => DateTime(a.year + dir, 1, 1),
      Period.custom => a,
    };

String periodTitle(Period p, DateTime a, S s, (DateTime, DateTime) span) {
  String d(DateTime x) => '${x.day} ${s.monthNames[x.month - 1]} ${x.year}';
  final (f, t) = span;
  final e = t.subtract(const Duration(days: 1));
  return switch (p) {
    Period.day => '${s.weekdays[a.weekday]} ${d(a)}',
    Period.week => '${f.day} ${s.monthNames[f.month - 1]} – ${d(e)}',
    Period.month => '${s.monthNames[a.month - 1]} ${a.year}',
    Period.year => '${a.year}',
    Period.custom => f == e ? d(f) : '${d(f)} – ${d(e)}',
  };
}
