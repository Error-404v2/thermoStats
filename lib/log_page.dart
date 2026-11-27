import 'package:flutter/material.dart';

import 'db.dart';
import 'l10n.dart';
import 'main.dart' show ble;
import 'ui.dart';

/// Collapsible log: Year > Month > Day, with hour rows as the last level.
/// Each heading carries its own summary (avg, min-max), so the numbers sit on
/// the heading itself. Year, month and day headings stay pinned at the top
/// while their content scrolls under them.
class LogPage extends StatefulWidget {
  const LogPage({super.key});
  @override
  State<LogPage> createState() => _LogPageState();
}

class _Node {
  final String key;
  final DateTime start;
  final Agg agg = Agg();
  final List<_Node> children = [];
  _Node(this.key, this.start);
}

class _LogPageState extends State<LogPage> {
  List<_Node> _years = [];
  final Set<String> _open = {};
  bool _defaulted = false;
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

  Future<void> _load() async {
    _version = ble.dataVersion;
    final id = ble.deviceId;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    final rs = await Db.all(id);
    // Build newest-first tree.
    final years = <_Node>[];
    _Node? y, m, d, h;
    for (final r in rs.reversed) {
      final t = tsToDate(r.ts);
      final yk = '${t.year}';
      final mk = '$yk-${t.month}';
      final dk = '$mk-${t.day}';
      final hk = '$dk-${t.hour}';
      if (y?.key != yk) years.add(y = _Node(yk, DateTime(t.year)));
      if (m?.key != mk) y!.children.add(m = _Node(mk, DateTime(t.year, t.month)));
      if (d?.key != dk) {
        m!.children.add(d = _Node(dk, DateTime(t.year, t.month, t.day)));
      }
      if (h?.key != hk) {
        d!.children.add(h = _Node(hk, DateTime(t.year, t.month, t.day, t.hour)));
      }
      for (final n in [y!, m!, d!, h!]) {
        n.agg.add(r.t, r.h);
      }
    }
    if (!_defaulted && years.isNotEmpty) {
      // Open the newest year, month and day by default.
      _defaulted = true;
      final ny = years.first, nm = ny.children.first, nd = nm.children.first;
      _open.addAll([ny.key, nm.key, nd.key]);
    }
    if (!mounted) return;
    setState(() {
      _years = years;
      _loading = false;
    });
  }

  void _toggle(String k) =>
      setState(() => _open.contains(k) ? _open.remove(k) : _open.add(k));

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (ble.deviceId == null) return Center(child: Text(s.noSensor));
    if (_years.isEmpty) return Center(child: Text(s.noReadings));
    final cs = Theme.of(context).colorScheme;

    Widget head(_Node n, int level, String label) => _Header(
          level: level,
          label: label,
          agg: n.agg,
          open: _open.contains(n.key),
          onTap: () => _toggle(n.key),
          s: s,
          cs: cs,
        );

    return RefreshIndicator(
      onRefresh: () => ble.sync(force: true),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: Text(s.pullHintLog,
                  style: TextStyle(fontSize: 11, color: cs.outline)),
            ),
          ),
          for (final y in _years)
            SliverMainAxisGroup(slivers: [
              _pin(_Header.heights[0], head(y, 0, '${y.start.year}')),
              if (_open.contains(y.key))
                for (final m in y.children)
                  SliverMainAxisGroup(slivers: [
                    _pin(_Header.heights[1],
                        head(m, 1, '${s.monthNames[m.start.month - 1]} ${m.start.year}')),
                    if (_open.contains(m.key))
                      for (final d in m.children)
                        SliverMainAxisGroup(slivers: [
                          _pin(
                              _Header.heights[2],
                              head(d, 2,
                                  '${s.weekdays[d.start.weekday]} ${d.start.day}')),
                          if (_open.contains(d.key))
                            SliverFixedExtentList(
                              itemExtent: 30,
                              delegate: SliverChildBuilderDelegate(
                                (_, i) => _HourRow(d.children[i], cs, s.ar),
                                childCount: d.children.length,
                              ),
                            ),
                        ]),
                  ]),
            ]),
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }

  Widget _pin(double h, Widget child) => SliverPersistentHeader(
      pinned: true, delegate: _PinDelegate(h, child));
}

class _PinDelegate extends SliverPersistentHeaderDelegate {
  final double h;
  final Widget child;
  _PinDelegate(this.h, this.child);
  @override
  double get minExtent => h;
  @override
  double get maxExtent => h;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox.expand(child: child);
  @override
  bool shouldRebuild(_PinDelegate old) => true;
}

/// Heading styles follow the reference: the year is a small, bold, muted,
/// letter-spaced label; month and day are progressively plainer; a chevron
/// rotates when collapsed; the summary is aligned to the end.
/// A Year/Month/Day heading. Public so the layout tests can draw it.
class LogHeader extends StatelessWidget {
  final int level;
  final String label;
  final Agg agg;
  final bool open;
  const LogHeader(
      {super.key,
      required this.level,
      required this.label,
      required this.agg,
      this.open = true});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: _Header.heights[level],
        child: _Header(
            level: level,
            label: label,
            agg: agg,
            open: open,
            onTap: () {},
            s: S.of(context),
            cs: Theme.of(context).colorScheme),
      );
}

class _Header extends StatelessWidget {
  static const heights = [34.0, 40.0, 38.0];
  final int level;
  final String label;
  final Agg agg;
  final bool open;
  final VoidCallback onTap;
  final S s;
  final ColorScheme cs;
  const _Header(
      {required this.level,
      required this.label,
      required this.agg,
      required this.open,
      required this.onTap,
      required this.s,
      required this.cs});

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final muted = cs.onSurfaceVariant;
    final labelStyle = switch (level) {
      0 => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: s.ar ? 0 : 0.6,
          color: open ? cs.primary : muted),
      1 => TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: open ? cs.primary : cs.onSurface),
      _ => TextStyle(fontSize: 13, color: cs.onSurface),
    };
    final sumStyle = tabular.copyWith(
        fontSize: level == 0 ? 11.5 : 12.5,
        fontWeight: level == 0 ? FontWeight.w600 : FontWeight.w400,
        color: muted);
    final bg = level == 0
        ? cs.surfaceContainerHigh
        : level == 1
            ? cs.surfaceContainer
            : cs.surface;
    return Material(
      color: bg,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: EdgeInsetsDirectional.only(start: 8.0 + level * 14, end: 12),
          decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: cs.outlineVariant, width: 0.5))),
          child: Row(children: [
            AnimatedRotation(
              turns: open ? 0 : (rtl ? 0.25 : -0.25),
              duration: const Duration(milliseconds: 150),
              child: Icon(Icons.expand_more, size: 18, color: muted),
            ),
            const SizedBox(width: 6),
            // The label keeps its size; the summary shrinks to the space left,
            // so nothing overflows on narrow screens or with large system text.
            Text(level == 0 && !s.ar ? label.toUpperCase() : label,
                style: labelStyle),
            const SizedBox(width: 8),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                        '${agg.tAvg.toStringAsFixed(1)}°  '
                        '${agg.tMin.toStringAsFixed(1)}–${agg.tMax.toStringAsFixed(1)}   '
                        '${agg.hAvg.toStringAsFixed(0)}%  '
                        '${agg.hMin.toStringAsFixed(0)}–${agg.hMax.toStringAsFixed(0)}',
                        maxLines: 1,
                        style: sumStyle),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Last level: one compact row per hour with avg and min-max.
class _HourRow extends StatelessWidget {
  final _Node n;
  final ColorScheme cs;
  final bool ar;
  const _HourRow(this.n, this.cs, this.ar);
  @override
  Widget build(BuildContext context) =>
      HourRow(hour: n.start.hour, agg: n.agg, ar: ar);
}

/// One hour of the log. Public so the layout tests can draw it on its own.
class HourRow extends StatelessWidget {
  final int hour;
  final Agg agg;
  final bool ar;
  const HourRow(
      {super.key, required this.hour, required this.agg, required this.ar});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final a = agg;
    final st = tabular.copyWith(fontSize: 12.5);
    final dim = st.copyWith(color: cs.onSurfaceVariant);
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 40, end: 10),
      alignment: AlignmentDirectional.centerStart,
      decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.4), width: 0.5))),
      // The whole row scales down to fit, whatever the screen width or the
      // system font size, so the columns never overflow.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 330,
            child: Row(children: [
              SizedBox(
                  width: 84,
                  child: Text(fmtHour(hour, ar), style: st)),
              SizedBox(
                  width: 50,
                  child: Text('${a.tAvg.toStringAsFixed(1)}°',
                      textAlign: TextAlign.right,
                      style: st.copyWith(color: cs.primary))),
              SizedBox(
                  width: 84,
                  child: Text(
                      '${a.tMin.toStringAsFixed(1)}–${a.tMax.toStringAsFixed(1)}',
                      textAlign: TextAlign.right,
                      style: dim)),
              SizedBox(
                  width: 46,
                  child: Text('${a.hAvg.toStringAsFixed(0)}%',
                      textAlign: TextAlign.right,
                      style: st.copyWith(color: cs.tertiary))),
              SizedBox(
                  width: 66,
                  child: Text(
                      '${a.hMin.toStringAsFixed(0)}–${a.hMax.toStringAsFixed(0)}',
                      textAlign: TextAlign.right,
                      style: dim)),
            ]),
          ),
        ),
      ),
    );
  }
}
