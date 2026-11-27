import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'daily_times.dart';
import 'db.dart';
import 'export_page.dart';
import 'l10n.dart';
import 'main.dart' show ble;
import 'ui.dart';

enum View { day, week, month, year }

class _Pt {
  final double x; // ms since epoch
  final double t, h;
  const _Pt(this.x, this.t, this.h);
}

/// The chart's line is always the full data for the period. When the "daily
/// times" filter is on, the readings at the user's chosen times of day are
/// drawn on top as larger rings, so they stand out from the full line.
List<_Pt> _overlay(List<_Pt> pts, List<int> minutes) {
  if (minutes.isEmpty || pts.isEmpty) return const [];
  final out = <_Pt>[];
  for (final m in minutes) {
    // The reading closest to HH:MM on each day present in the series.
    final byDay = <int, _Pt>{};
    final byDayD = <int, int>{};
    for (final p in pts) {
      final d = DateTime.fromMillisecondsSinceEpoch(p.x.toInt());
      final key = d.year * 10000 + d.month * 100 + d.day;
      final want = DateTime(d.year, d.month, d.day, m ~/ 60, m % 60)
          .millisecondsSinceEpoch;
      final diff = (p.x.toInt() - want).abs();
      if (diff < (byDayD[key] ?? 1 << 62)) {
        byDayD[key] = diff;
        byDay[key] = p;
      }
    }
    for (final e in byDay.entries) {
      // Only keep it when the reading is really near that time (within 20 min).
      if (byDayD[e.key]! <= 20 * 60 * 1000) out.add(e.value);
    }
  }
  out.sort((a, b) => a.x.compareTo(b.x));
  return out;
}

class ChartsPage extends StatefulWidget {
  const ChartsPage({super.key});
  @override
  State<ChartsPage> createState() => _ChartsPageState();
}

class _ChartsPageState extends State<ChartsPage> {
  View _view = View.day;
  DateTime _anchor = DateTime.now();
  List<_Pt> _pts = [];
  bool _filterOn = false;
  List<_Pt> get _marks =>
      _filterOn && (_view == View.day || _view == View.week)
          ? _overlay(_pts, DailyTimes.minutes.value)
          : const [];
  double _x0 = 0, _x1 = 1;
  double? _cursor; // selected x (ms)
  int _version = -1;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    ble.addListener(_onBle);
    _load();
  }

  @override
  void dispose() {
    ble.removeListener(_onBle);
    super.dispose();
  }

  void _onBle() {
    if (ble.dataVersion != _version) _load();
  }

  (DateTime, DateTime) get _span {
    final a = _anchor;
    switch (_view) {
      case View.day:
        final s = DateTime(a.year, a.month, a.day);
        return (s, DateTime(a.year, a.month, a.day + 1));
      case View.week:
        // Week starts on Saturday in Arabic locales, Monday otherwise.
        final first = _weekStartsSat ? DateTime.saturday : DateTime.monday;
        final back = (a.weekday - first + 7) % 7;
        final s = DateTime(a.year, a.month, a.day - back);
        return (s, DateTime(s.year, s.month, s.day + 7));
      case View.month:
        return (DateTime(a.year, a.month), DateTime(a.year, a.month + 1));
      case View.year:
        return (DateTime(a.year), DateTime(a.year + 1));
    }
  }

  Future<void> _load() async {
    _version = ble.dataVersion;
    final id = ble.deviceId;
    final (from, to) = _span;
    _x0 = from.millisecondsSinceEpoch.toDouble();
    _x1 = to.millisecondsSinceEpoch.toDouble();
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    final rs = await Db.range(id, dateToTs(from), dateToTs(to) - 1);
    List<_Pt> pts;
    switch (_view) {
      case View.day:
        // Full log of the day.
        pts = [for (final r in rs) _Pt(r.ts * 1000.0, r.t, r.h)];
      case View.week:
        // 30-minute averages keep seven days readable.
        pts = _bucket(rs, 1800);
      case View.month:
        // Every day of the month at the user's chosen daily times (default
        // 2 a day). With no readings yet, fall back to hourly averages.
        final chosen = DailyTimes.forMonth(from, until: DateTime.now());
        if (chosen.isNotEmpty && rs.isNotEmpty) {
          pts = [];
          for (final c in chosen) {
            final r = await Db.nearest(id, dateToTs(c));
            if (r != null) pts.add(_Pt(c.millisecondsSinceEpoch.toDouble(), r.t, r.h));
          }
        } else {
          pts = _bucket(rs, 3600);
        }
      case View.year:
        // Average of each month, placed mid-month.
        final byMonth = <int, Agg>{};
        for (final r in rs) {
          byMonth.putIfAbsent(tsToDate(r.ts).month, Agg.new).add(r.t, r.h);
        }
        pts = [
          for (final e in byMonth.entries)
            _Pt(DateTime(from.year, e.key, 15).millisecondsSinceEpoch.toDouble(),
                e.value.tAvg, e.value.hAvg)
        ]..sort((a, b) => a.x.compareTo(b.x));
    }
    if (!mounted) return;
    setState(() {
      _pts = pts;
      _cursor = null;
      _loading = false;
    });
  }

  List<_Pt> _bucket(List<Reading> rs, int secs) {
    final m = <int, Agg>{};
    for (final r in rs) {
      m.putIfAbsent(r.ts ~/ secs, Agg.new).add(r.t, r.h);
    }
    return [
      for (final e in m.entries)
        _Pt((e.key * secs + secs / 2) * 1000.0, e.value.tAvg, e.value.hAvg)
    ]..sort((a, b) => a.x.compareTo(b.x));
  }

  void _shift(int dir) {
    final a = _anchor;
    _anchor = switch (_view) {
      View.day => DateTime(a.year, a.month, a.day + dir),
      View.week => DateTime(a.year, a.month, a.day + 7 * dir),
      View.month => DateTime(a.year, a.month + dir, 1),
      View.year => DateTime(a.year + dir, 1, 1),
    };
    _load();
  }

  String _title(S s) {
    final a = _anchor;
    return switch (_view) {
      View.day => '${s.weekdays[a.weekday]} ${a.day} ${s.monthNames[a.month - 1]} ${a.year}',
      View.week => () {
          final (f, t) = _span;
          final e = t.subtract(const Duration(days: 1));
          return '${f.day} ${s.monthNames[f.month - 1]} – ${e.day} ${s.monthNames[e.month - 1]} ${e.year}';
        }(),
      View.month => '${s.monthNames[a.month - 1]} ${a.year}',
      View.year => '${a.year}',
    };
  }

  bool get _weekStartsSat => S.of(context).ar;

  _Pt? _nearest(double x) {
    if (_pts.isEmpty) return null;
    var lo = 0, hi = _pts.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_pts[mid].x < x) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && (x - _pts[lo - 1].x) < (_pts[lo].x - x)) lo--;
    return _pts[lo];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    if (ble.deviceId == null) return Center(child: Text(s.noSensor));
    final sel = _cursor == null ? null : _nearest(_cursor!);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(children: [
          Expanded(
            child: SegmentedButton<View>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: View.day, label: Text(s.day)),
                ButtonSegment(value: View.week, label: Text(s.week)),
                ButtonSegment(value: View.month, label: Text(s.month)),
                ButtonSegment(value: View.year, label: Text(s.year)),
              ],
              selected: {_view},
              onSelectionChanged: (v) {
                _view = v.first;
                _load();
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: s.export,
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ExportPage())),
          ),
        ]),
      ),
      Row(children: [
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _shift(-1)),
        Expanded(
            child: Center(
                child: Text(_title(s),
                    style: Theme.of(context).textTheme.titleSmall))),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _shift(1)),
      ]),
      // Filter bar: overlay the daily times picked on the export screen.
      if (_view == View.day || _view == View.week)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ValueListenableBuilder<List<int>>(
            valueListenable: DailyTimes.minutes,
            builder: (context, mins, _) => Wrap(
              spacing: 6,
              runSpacing: 0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  avatar: const Icon(Icons.filter_alt_outlined, size: 18),
                  label: Text(s.filterOn),
                  selected: _filterOn,
                  onSelected: (v) => setState(() => _filterOn = v),
                ),
                if (_filterOn)
                  for (final m in mins)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                            fmtClock(DateTime(2000, 1, 1, m ~/ 60, m % 60), s.ar),
                            style: tabular.copyWith(fontSize: 12)),
                      ),
                    ),
              ],
            ),
          ),
        ),
      _legend(s, cs, sel),
      Expanded(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _pts.isEmpty
                ? Center(child: Text(s.noDataRange))
                : Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 8),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: LayoutBuilder(builder: (context, c) {
                        const left = 44.0;
                        void touch(Offset p) {
                          final f = ((p.dx - left) / (c.maxWidth - left))
                              .clamp(0.0, 1.0);
                          setState(() => _cursor = _x0 + f * (_x1 - _x0));
                        }

                        return MouseRegion(
                          onHover: (e) => touch(e.localPosition),
                          onExit: (_) => setState(() => _cursor = null),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTapDown: (d) => touch(d.localPosition),
                            onPanStart: (d) => touch(d.localPosition),
                            onPanUpdate: (d) => touch(d.localPosition),
                            onPanEnd: (_) => setState(() => _cursor = null),
                            child: Column(children: [
                              Expanded(
                                  child: _Panel(
                                      pts: _pts,
                                      marks: _marks,
                                      pick: (p) => p.t,
                                      color: cs.primary,
                                      unit: '°',
                                      x0: _x0,
                                      x1: _x1,
                                      sel: sel,
                                      cs: cs,
                                      ticks: _ticks(s),
                                      showAxis: false)),
                              Expanded(
                                  child: _Panel(
                                      pts: _pts,
                                      marks: _marks,
                                      pick: (p) => p.h,
                                      color: cs.tertiary,
                                      unit: '%',
                                      x0: _x0,
                                      x1: _x1,
                                      sel: sel,
                                      cs: cs,
                                      ticks: _ticks(s),
                                      showAxis: true)),
                            ]),
                          ),
                        );
                      }),
                    ),
                  ),
      ),
    ]);
  }

  Widget _legend(S s, ColorScheme cs, _Pt? sel) {
    final p = sel ?? (_pts.isEmpty ? null : _pts.last);
    String when = '';
    if (p != null) {
      final d = DateTime.fromMillisecondsSinceEpoch(p.x.toInt());
      when = switch (_view) {
        View.day => fmtClock(d, s.ar),
        View.week => '${s.weekdays[d.weekday]} ${d.day}  ${fmtClock(d, s.ar)}',
        View.month => '${d.day} ${s.monthNames[d.month - 1]}  ${fmtClock(d, s.ar)}',
        View.year => s.monthNames[d.month - 1],
      };
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(children: [
          Text(when, style: tabular.copyWith(color: cs.onSurfaceVariant)),
          const Spacer(),
          Icon(Icons.circle, size: 9, color: cs.primary),
          const SizedBox(width: 4),
          Text(p == null ? '--' : '${p.t.toStringAsFixed(1)}°C', style: tabular),
          const SizedBox(width: 14),
          Icon(Icons.circle, size: 9, color: cs.tertiary),
          const SizedBox(width: 4),
          Text(p == null ? '--' : '${p.h.toStringAsFixed(0)}%', style: tabular),
        ]),
      ),
    );
  }

  List<(double, String)> _ticks(S s) {
    final out = <(double, String)>[];
    final a = DateTime.fromMillisecondsSinceEpoch(_x0.toInt());
    switch (_view) {
      case View.day:
        for (var h = 0; h < 24; h += 4) {
          out.add((DateTime(a.year, a.month, a.day, h).millisecondsSinceEpoch.toDouble(),
              '${hour12(h)} ${ampm(h, s.ar)}'));
        }
      case View.week:
        for (var i = 0; i < 7; i++) {
          final d = DateTime(a.year, a.month, a.day + i);
          out.add((d.millisecondsSinceEpoch.toDouble(),
              s.weekdays[d.weekday].characters.take(s.ar ? 3 : 2).toString()));
        }
      case View.month:
        final days = DateTime(a.year, a.month + 1, 0).day;
        for (var d = 1; d <= days; d += 5) {
          out.add((DateTime(a.year, a.month, d).millisecondsSinceEpoch.toDouble(), '$d'));
        }
      case View.year:
        for (var m = 1; m <= 12; m += 1) {
          out.add((DateTime(a.year, m, 1).millisecondsSinceEpoch.toDouble(),
              s.monthNames[m - 1].characters.first));
        }
    }
    return out;
  }
}

class _Panel extends StatelessWidget {
  final List<_Pt> pts;
  final List<_Pt> marks;
  final double Function(_Pt) pick;
  final Color color;
  final String unit;
  final double x0, x1;
  final _Pt? sel;
  final ColorScheme cs;
  final List<(double, String)> ticks;
  final bool showAxis;
  const _Panel(
      {required this.pts,
      required this.marks,
      required this.pick,
      required this.color,
      required this.unit,
      required this.x0,
      required this.x1,
      required this.sel,
      required this.cs,
      required this.ticks,
      required this.showAxis});

  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.infinite,
      painter: _PanelPainter(this));
}

class _PanelPainter extends CustomPainter {
  final _Panel p;
  _PanelPainter(this.p);

  @override
  void paint(Canvas canvas, Size size) {
    const left = 44.0, top = 6.0;
    final bottom = p.showAxis ? 20.0 : 6.0;
    final w = size.width - left, h = size.height - top - bottom;
    if (w <= 0 || h <= 0) return;
    var lo = p.pts.map(p.pick).reduce(math.min);
    var hi = p.pts.map(p.pick).reduce(math.max);
    if (hi - lo < 1) {
      lo -= 0.5;
      hi += 0.5;
    }
    final pad = (hi - lo) * 0.12;
    lo -= pad;
    hi += pad;
    double sx(double x) => left + (x - p.x0) / (p.x1 - p.x0) * w;
    double sy(double v) => top + (1 - (v - lo) / (hi - lo)) * h;

    final grid = Paint()
      ..color = p.cs.outlineVariant.withValues(alpha: 0.5)
      ..strokeWidth = 0.6;
    TextPainter tp(String t, Color c) => TextPainter(
        text: TextSpan(text: t, style: TextStyle(fontSize: 10, color: c)),
        textDirection: TextDirection.ltr)
      ..layout();
    // Horizontal grid + y labels.
    for (var i = 0; i <= 3; i++) {
      final v = lo + (hi - lo) * i / 3;
      final y = sy(v);
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final t = tp('${v.toStringAsFixed(hi - lo < 6 ? 1 : 0)}${p.unit}', p.cs.onSurfaceVariant);
      t.paint(canvas, Offset(left - t.width - 4, y - t.height / 2));
    }
    // Vertical ticks.
    for (final (x, label) in p.ticks) {
      final px = sx(x);
      if (px < left || px > size.width) continue;
      canvas.drawLine(Offset(px, top), Offset(px, top + h), grid);
      if (p.showAxis) {
        final t = tp(label, p.cs.onSurfaceVariant);
        t.paint(canvas, Offset(px - t.width / 2, top + h + 4));
      }
    }
    // Series: break the line across gaps larger than 3x the typical step.
    final line = Paint()
      ..color = p.color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final step = p.pts.length > 1
        ? (p.pts.last.x - p.pts.first.x) / (p.pts.length - 1)
        : 0.0;
    final path = Path();
    for (var i = 0; i < p.pts.length; i++) {
      final pt = Offset(sx(p.pts[i].x), sy(p.pick(p.pts[i])));
      final gap = i > 0 && step > 0 && (p.pts[i].x - p.pts[i - 1].x) > step * 3;
      (i == 0 || gap) ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    canvas.drawPath(path, line);
    if (p.pts.length < 60) {
      final dot = Paint()..color = p.color;
      for (final q in p.pts) {
        canvas.drawCircle(Offset(sx(q.x), sy(p.pick(q))), 2.5, dot);
      }
    }
    // Overlay layer: the readings at the chosen daily times, as rings.
    if (p.marks.isNotEmpty) {
      final ring = Paint()
        ..color = p.cs.surface
        ..style = PaintingStyle.fill;
      final edge = Paint()
        ..color = p.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      for (final q in p.marks) {
        final c = Offset(sx(q.x), sy(p.pick(q)));
        canvas.drawCircle(c, 5.5, ring);
        canvas.drawCircle(c, 5.5, edge);
      }
    }
    // Crosshair, drawn on both stacked panels at the same x.
    final s = p.sel;
    if (s != null) {
      final px = sx(s.x);
      canvas.drawLine(Offset(px, top), Offset(px, top + h),
          Paint()..color = p.cs.onSurface.withValues(alpha: 0.6)..strokeWidth = 1);
      canvas.drawCircle(Offset(px, sy(p.pick(s))), 4.5, Paint()..color = p.color);
      canvas.drawCircle(Offset(px, sy(p.pick(s))), 4.5,
          Paint()..color = p.cs.surface..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(_PanelPainter old) => true;
}
