import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'daily_times.dart';
import 'db.dart';
import 'l10n.dart';
import 'main.dart' show ble;
import 'series.dart';
import 'times_editor.dart';
import 'ui.dart';
import 'view_filter.dart';

class _Pt {
  final double x; // ms since epoch
  final double t, h;
  const _Pt(this.x, this.t, this.h);
  factory _Pt.of(Reading r) => _Pt(r.ts * 1000.0, r.t, r.h);
}

class ChartsPage extends StatefulWidget {
  const ChartsPage({super.key});
  @override
  State<ChartsPage> createState() => _ChartsPageState();
}

class _ChartsPageState extends State<ChartsPage> {
  Period _p = chartPeriod.value.$1;
  DateTime _anchor = chartPeriod.value.$2;
  bool _ar = false;
  List<_Pt> _pts = [];
  List<_Pt> _marks = [];
  double _x0 = 0, _x1 = 1;
  double? _cursor;
  int _version = -1;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    ble.addListener(_onBle);
    DailyTimes.minutes.addListener(_load);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ar = S.of(context).ar;
    if (ar != _ar || _loading) {
      _ar = ar;
      _load();
    }
  }

  @override
  void dispose() {
    ble.removeListener(_onBle);
    DailyTimes.minutes.removeListener(_load);
    super.dispose();
  }

  void _onBle() {
    if (ble.dataVersion != _version) _load();
  }

  void _go(Period p, DateTime a) {
    _p = p;
    _anchor = a;
    chartPeriod.value = (_p, _anchor);
    _load();
  }

  Future<void> _load() async {
    _version = ble.dataVersion;
    final id = ble.deviceId;
    if (id == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final (from, to) = periodSpan(_p, _anchor, satWeek: _ar);
    final rs = await Db.range(id, dateToTs(from), dateToTs(to) - 1);
    final mins = DailyTimes.minutes.value;
    final List<_Pt> pts;
    final List<_Pt> marks;
    if (_p == Period.day) {
      // Day: the full log as the line; chosen times drawn on top as rings.
      pts = [for (final r in rs) _Pt.of(r)];
      marks = mins.isEmpty ? const [] : [for (final r in filterByTimes(rs, mins)) _Pt.of(r)];
    } else {
      pts = [for (final r in shape(_p, rs, mins, from)) _Pt.of(r)];
      marks = const [];
    }
    if (!mounted) return;
    setState(() {
      _x0 = from.millisecondsSinceEpoch.toDouble();
      _x1 = to.millisecondsSinceEpoch.toDouble();
      _pts = pts;
      _marks = marks;
      _cursor = null;
      _loading = false;
    });
  }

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
    final span = periodSpan(_p, _anchor, satWeek: _ar);
    final sel = _cursor == null ? null : _nearest(_cursor!);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: SegmentedButton<Period>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: Period.day, label: Text(s.day)),
            ButtonSegment(value: Period.week, label: Text(s.week)),
            ButtonSegment(value: Period.month, label: Text(s.month)),
            ButtonSegment(value: Period.year, label: Text(s.year)),
          ],
          selected: {_p},
          onSelectionChanged: (v) => _go(v.first, _anchor),
        ),
      ),
      Row(children: [
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => _go(_p, shiftAnchor(_p, _anchor, -1))),
        Expanded(
            child: Center(
                child: Text(periodTitle(_p, _anchor, s, span),
                    style: Theme.of(context).textTheme.titleSmall))),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () => _go(_p, shiftAnchor(_p, _anchor, 1))),
      ]),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: const TimesEditor(compact: true),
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
      when = switch (_p) {
        Period.day || Period.custom => fmtClock(d, s.ar),
        Period.week => '${s.weekdays[d.weekday]} ${d.day}  ${fmtClock(d, s.ar)}',
        Period.month => '${d.day} ${s.monthNames[d.month - 1]}  ${fmtClock(d, s.ar)}',
        Period.year => s.monthNames[d.month - 1],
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
    switch (_p) {
      case Period.day || Period.custom:
        for (var h = 0; h < 24; h += 4) {
          out.add((DateTime(a.year, a.month, a.day, h).millisecondsSinceEpoch.toDouble(),
              '${hour12(h)} ${ampm(h, s.ar)}'));
        }
      case Period.week:
        for (var i = 0; i < 7; i++) {
          final d = DateTime(a.year, a.month, a.day + i);
          out.add((d.millisecondsSinceEpoch.toDouble(),
              s.weekdays[d.weekday].characters.take(s.ar ? 3 : 2).toString()));
        }
      case Period.month:
        final days = DateTime(a.year, a.month + 1, 0).day;
        for (var d = 1; d <= days; d += 5) {
          out.add((DateTime(a.year, a.month, d).millisecondsSinceEpoch.toDouble(), '$d'));
        }
      case Period.year:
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
    for (var i = 0; i <= 3; i++) {
      final v = lo + (hi - lo) * i / 3;
      final y = sy(v);
      canvas.drawLine(Offset(left, y), Offset(size.width, y), grid);
      final t = tp('${v.toStringAsFixed(hi - lo < 6 ? 1 : 0)}${p.unit}', p.cs.onSurfaceVariant);
      t.paint(canvas, Offset(left - t.width - 4, y - t.height / 2));
    }
    for (final (x, label) in p.ticks) {
      final px = sx(x);
      if (px < left || px > size.width) continue;
      canvas.drawLine(Offset(px, top), Offset(px, top + h), grid);
      if (p.showAxis) {
        final t = tp(label, p.cs.onSurfaceVariant);
        t.paint(canvas, Offset(px - t.width / 2, top + h + 4));
      }
    }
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
