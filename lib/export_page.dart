import 'package:flutter/material.dart';

import 'daily_times.dart';
import 'export.dart';
import 'l10n.dart';
import 'main.dart' show ble;
import 'ui.dart';

/// Export N exact times a day for a chosen month.
///
/// The user adds the times of day with "+" (default 9:00 AM and 9:00 PM).
/// Every day of the selected month is sampled at those times; when there is
/// no reading at a time, the nearest one before or after is used and flagged.
class ExportPage extends StatefulWidget {
  const ExportPage({super.key});
  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<ExportRow> _rows = [];
  bool _busy = false;

  List<int> get _times => DailyTimes.minutes.value;

  Future<void> _addTime() async {
    final t = await showTimePicker(
        context: context, initialTime: const TimeOfDay(hour: 12, minute: 0));
    if (t == null) return;
    await DailyTimes.set([..._times, t.hour * 60 + t.minute]);
    setState(() => _rows = []);
  }

  Future<void> _editTime(int old) async {
    final t = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: old ~/ 60, minute: old % 60));
    if (t == null) return;
    await DailyTimes.set(
        [..._times.where((m) => m != old), t.hour * 60 + t.minute]);
    setState(() => _rows = []);
  }

  Future<void> _removeTime(int m) async {
    if (_times.length <= 1) return; // keep at least one time
    await DailyTimes.set(_times.where((x) => x != m).toList());
    setState(() => _rows = []);
  }

  void _shiftMonth(int d) => setState(() {
        _month = DateTime(_month.year, _month.month + d);
        _rows = [];
      });

  Future<void> _preview() async {
    final s = S.of(context);
    final id = ble.deviceId;
    if (id == null) return;
    final ts = DailyTimes.forMonth(_month, until: DateTime.now());
    final rows = await lookup(id, ts, ble.interval, s);
    if (!mounted) return;
    setState(() => _rows = rows);
  }

  Future<void> _go(bool excel, {bool all = false}) async {
    final s = S.of(context);
    setState(() => _busy = true);
    try {
      if (all) {
        await shareAll(ble.deviceId!, s, excel: excel);
      } else {
        if (_rows.isEmpty) await _preview();
        await shareRows(_rows, s, excel: excel);
      }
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
    final issues = _rows.where((r) => r.issue).length;
    final perDay = _times.length;
    return Scaffold(
      appBar: AppBar(title: Text(s.exportPoints)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
          // "N times a day for <month>" — one readable sentence, like the sketch.
          Text(s.timesPerDayFor(perDay),
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Row(children: [
            IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => _shiftMonth(-1)),
            Expanded(
              child: Center(
                child: Text('${s.monthNames[_month.month - 1]} ${_month.year}',
                    style: Theme.of(context).textTheme.titleSmall),
              ),
            ),
            IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: () => _shiftMonth(1)),
          ]),
          const SizedBox(height: 8),
          Text(s.timesOfDay, style: TextStyle(color: cs.onSurfaceVariant)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final m in _times)
              InputChip(
                label: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(fmtClock(DateTime(2000, 1, 1, m ~/ 60, m % 60), s.ar),
                      style: tabular),
                ),
                onPressed: () => _editTime(m),
                onDeleted: _times.length > 1 ? () => _removeTime(m) : null,
              ),
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(s.addTime),
              onPressed: _addTime,
            ),
          ]),
          const SizedBox(height: 6),
          Text(s.timesHelp,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          FilledButton.tonalIcon(
              onPressed: _preview,
              icon: const Icon(Icons.visibility),
              label: Text(s.preview)),
          if (_rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(issues == 0 ? s.allExact : s.issues(issues, _rows.length),
                style: TextStyle(color: issues == 0 ? cs.primary : cs.error)),
            const SizedBox(height: 4),
            for (final r in _rows.take(200))
              Directionality(
                textDirection: TextDirection.ltr,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Icon(r.issue ? Icons.warning_amber_rounded : Icons.check,
                        size: 16, color: r.issue ? cs.error : cs.primary),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(fmtTime(r.requested, s.ar),
                            style: tabular.copyWith(fontSize: 12.5))),
                    Text(
                        r.found == null
                            ? '--'
                            : '${r.found!.t.toStringAsFixed(1)}°  ${r.found!.h.toStringAsFixed(0)}%',
                        style: tabular.copyWith(fontSize: 12.5)),
                  ]),
                ),
              ),
            if (_rows.length > 200)
              Text('… +${_rows.length - 200}',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 4),
            for (final r in _rows.where((r) => r.issue).take(3))
              Text(r.note, style: TextStyle(fontSize: 11, color: cs.error)),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: _busy ? null : () => _go(false),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(s.formatCsv))),
            const SizedBox(width: 12),
            Expanded(
                child: FilledButton.icon(
                    onPressed: _busy ? null : () => _go(true),
                    icon: const Icon(Icons.table_chart_outlined),
                    label: Text(s.formatXlsx))),
          ]),
          const SizedBox(height: 24),
          Text(s.exportAll, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
                child: OutlinedButton(
                    onPressed: _busy ? null : () => _go(false, all: true),
                    child: Text(s.formatCsv))),
            const SizedBox(width: 12),
            Expanded(
                child: OutlinedButton(
                    onPressed: _busy ? null : () => _go(true, all: true),
                    child: Text(s.formatXlsx))),
          ]),
        ]),
      ),
    );
  }
}
