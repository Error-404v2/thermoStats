import 'package:flutter/material.dart';

import 'daily_times.dart';
import 'db.dart';
import 'export.dart';
import 'l10n.dart';
import 'main.dart' show ble;
import 'series.dart';
import 'times_editor.dart';
import 'ui.dart';
import 'view_filter.dart';

/// Export the values the chart shows. It opens on the period the Charts tab
/// is showing, with the same times of day. Remove every time for the full log.
class ExportPage extends StatefulWidget {
  const ExportPage({super.key});
  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  Period _p = chartPeriod.value.$1;
  DateTime _anchor = chartPeriod.value.$2;
  DateTimeRange? _range;
  bool _ar = false;
  List<Reading> _rows = [];
  bool _busy = false;
  int _loadId = 0;

  @override
  void initState() {
    super.initState();
    DailyTimes.minutes.addListener(_reload);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ar = S.of(context).ar;
    _reload();
  }

  @override
  void dispose() {
    DailyTimes.minutes.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final id = ble.deviceId;
    if (id == null) return;
    final my = ++_loadId;
    final (from, to) = periodSpan(_p, _anchor, satWeek: _ar, custom: _range);
    final rs = await Db.range(id, dateToTs(from), dateToTs(to) - 1);
    final shaped = shape(_p, rs, DailyTimes.minutes.value, from);
    if (!mounted || my != _loadId) return;
    setState(() => _rows = shaped);
  }

  void _shift(int dir) {
    setState(() => _anchor = shiftAnchor(_p, _anchor, dir));
    _reload();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day + 1),
      initialDateRange: _range ??
          DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
    );
    if (r == null) return;
    setState(() {
      _range = r;
      _p = Period.custom;
    });
    _reload();
  }

  Future<void> _go(bool excel) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await shareSeries(_rows, DailyTimes.minutes.value, s,
          excel: excel, name: 'thermo_${_p.name}');
    } catch (e) {
      debugPrint('export failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.shareFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final span = periodSpan(_p, _anchor, satWeek: _ar, custom: _range);
    final isCustom = _p == Period.custom;
    return Scaffold(
      appBar: AppBar(title: Text(s.export)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          SegmentedButton<Period>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: Period.day, label: Text(s.day)),
              ButtonSegment(value: Period.week, label: Text(s.week)),
              ButtonSegment(value: Period.month, label: Text(s.month)),
              ButtonSegment(value: Period.year, label: Text(s.year)),
              ButtonSegment(value: Period.custom, label: Text(s.custom)),
            ],
            selected: {_p},
            onSelectionChanged: (v) {
              if (v.first == Period.custom) {
                _pickRange();
              } else {
                setState(() => _p = v.first);
                _reload();
              }
            },
          ),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: isCustom ? null : () => _shift(-1)),
            Expanded(
              child: InkWell(
                onTap: isCustom ? _pickRange : null,
                child: Center(
                  child: Text(periodTitle(_p, _anchor, s, span),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleSmall),
                ),
              ),
            ),
            IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: isCustom ? null : () => _shift(1)),
          ]),
          const SizedBox(height: 8),
          Text(s.timesOfDay, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 6),
          const TimesEditor(),
          const SizedBox(height: 6),
          Text(s.exportFilterHelp,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          Text(s.readings(_rows.length),
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          for (final r in _rows.take(200))
            Directionality(
              textDirection: TextDirection.ltr,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  Expanded(
                      child: Text(fmtTime(tsToDate(r.ts), s.ar),
                          style: tabular.copyWith(fontSize: 12.5))),
                  Text('${r.t.toStringAsFixed(1)}°  ${r.h.toStringAsFixed(0)}%',
                      style: tabular.copyWith(fontSize: 12.5)),
                ]),
              ),
            ),
          if (_rows.length > 200)
            Text('… +${_rows.length - 200}',
                style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: _busy || _rows.isEmpty ? null : () => _go(false),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(s.formatCsv))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton.icon(
                    onPressed: _busy || _rows.isEmpty ? null : () => _go(true),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: Text(s.formatXlsx))),
          ]),
        ]),
      ),
    );
  }
}

/// Export from the Log tab: the whole log, no filters. One toggle chooses
/// between the sensor's own history and everything (app-recorded + sensor).
class FullLogExportPage extends StatefulWidget {
  const FullLogExportPage({super.key});
  @override
  State<FullLogExportPage> createState() => _FullLogExportPageState();
}

class _FullLogExportPageState extends State<FullLogExportPage> {
  bool _sensorOnly = false;
  bool _busy = false;
  int? _count;

  @override
  void initState() {
    super.initState();
    _loadCount();
  }

  Future<void> _loadCount() async {
    final id = ble.deviceId;
    if (id == null) return;
    final rs = await Db.all(id);
    final n = _sensorOnly ? rs.where((r) => !r.live).length : rs.length;
    if (mounted) setState(() => _count = n);
  }

  Future<void> _go(bool excel) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      await shareAll(ble.deviceId!, s, excel: excel, sensorOnly: _sensorOnly);
    } catch (e) {
      debugPrint('export failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(s.shareFailed)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final cs = Theme.of(context).colorScheme;
    final off = _busy || (_count ?? 0) == 0;
    return Scaffold(
      appBar: AppBar(title: Text(s.export)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(s.fullLogHelp, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(s.srcSensorOnly)),
              ButtonSegment(value: false, label: Text(s.srcAllData)),
            ],
            selected: {_sensorOnly},
            onSelectionChanged: (v) {
              setState(() => _sensorOnly = v.first);
              _loadCount();
            },
          ),
          const SizedBox(height: 12),
          Text(_count == null ? '…' : s.readings(_count!),
              style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: off ? null : () => _go(false),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(s.formatCsv))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton.icon(
                    onPressed: off ? null : () => _go(true),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: Text(s.formatXlsx))),
          ]),
        ]),
      ),
    );
  }
}
