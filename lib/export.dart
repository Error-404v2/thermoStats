import 'dart:io';

import 'package:excel/excel.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'db.dart';
import 'l10n.dart';
import 'series.dart' show slotted;
import 'ui.dart' show fmtClock;

/// One requested time and what we found for it.
class ExportRow {
  final DateTime requested;
  final Reading? found;
  final String note; // empty = exact match
  final bool issue;
  const ExportRow(this.requested, this.found, this.note, this.issue);
}

/// Parse lines like `2026-11-21 14:30`, `2026-11-21T14:30:15` or `2026-11-21`.
/// Returns null for lines that cannot be read.
DateTime? parseTimeLine(String line) {
  final s = line.trim().replaceAll('/', '-').replaceFirst(' ', 'T');
  if (s.isEmpty) return null;
  return DateTime.tryParse(s);
}

String fmtDiff(Duration d, S s) {
  final m = d.inMinutes;
  if (m < 1) return s.ar ? '${d.inSeconds} ث' : '${d.inSeconds}s';
  if (m < 60) return s.ar ? '$m د' : '${m}m';
  final h = m ~/ 60, r = m % 60;
  if (h < 48) return s.ar ? '$h س ${r} د' : '${h}h ${r}m';
  return s.ar ? '${h ~/ 24} يوم' : '${h ~/ 24}d';
}

/// "Exact" means within half the logging interval; otherwise the nearest
/// reading (before or after) is used and the row is flagged.
Future<List<ExportRow>> lookup(
    String dev, List<DateTime> times, int interval, S s) async {
  final out = <ExportRow>[];
  for (final t in times) {
    final ts = t.millisecondsSinceEpoch ~/ 1000;
    final r = await Db.nearest(dev, ts);
    if (r == null) {
      out.add(ExportRow(t, null, s.noteNoData, true));
      continue;
    }
    final diff = (r.ts - ts).abs();
    if (diff <= interval ~/ 2) {
      out.add(ExportRow(t, r, '', false));
    } else {
      out.add(ExportRow(
          t, r, s.noteNearest(fmtDiff(Duration(seconds: diff), s), r.ts > ts),
          true));
    }
  }
  return out;
}

String _stamp(DateTime d) =>
    '${d.year}-${_2(d.month)}-${_2(d.day)} ${_2(d.hour)}:${_2(d.minute)}:${_2(d.second)}';
String _2(int n) => n.toString().padLeft(2, '0');
DateTime _dt(int ts) => DateTime.fromMillisecondsSinceEpoch(ts * 1000);

String _csvCell(String v) =>
    v.contains(RegExp(r'[",\n]')) ? '"${v.replaceAll('"', '""')}"' : v;

Future<void> shareRows(List<ExportRow> rows, S s, {required bool excel}) async {
  final head = [s.colTime, s.colFound, s.colTemp, s.colHum, s.colNote];
  final data = [
    for (final r in rows)
      [
        _stamp(r.requested),
        r.found == null ? '' : _stamp(_dt(r.found!.ts)),
        r.found?.t.toStringAsFixed(2) ?? '',
        r.found?.h.toStringAsFixed(1) ?? '',
        r.note,
      ]
  ];
  await _write(head, data, excel, 'thermo_selected');
}

const _enDays = ['', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday',
  'Saturday', 'Sunday'];
String _dayName(DateTime d, S s) => s.ar ? s.weekdays[d.weekday] : _enDays[d.weekday];
String _date(DateTime d) =>
    '${(d.year % 100).toString().padLeft(2, '0')}-${_2(d.month)}-${_2(d.day)}';

/// Writes the values the chart shows for the period.
///  * With times of day chosen: one row per day, Day | YY-MM-DD, then
///    "<time> temp" and "<time> humidity" for each chosen time. A time with no
///    reading within 15 minutes is left blank.
///  * With no times (full log): one row per reading,
///    Day | YY-MM-DD | HH:MM AM/PM | Temp | Humidity.
Future<void> shareSeries(List<Reading> rs, List<int> minutes, S s,
    {required bool excel, required String name}) async {
  final List<String> head;
  final List<List<String>> data;
  if (minutes.isEmpty) {
    head = [s.colDay, s.colDate, s.colClock, s.colTemp, s.colHum];
    data = [
      for (final r in rs)
        [
          _dayName(_dt(r.ts), s),
          _date(_dt(r.ts)),
          fmtClock(_dt(r.ts), s.ar),
          r.t.toStringAsFixed(2),
          r.h.toStringAsFixed(1)
        ]
    ];
  } else {
    String label(int m) => fmtClock(DateTime(2000, 1, 1, m ~/ 60, m % 60), s.ar);
    head = [
      s.colDay,
      s.colDate,
      for (final m in minutes) ...['${label(m)} ${s.colTemp}', '${label(m)} ${s.colHum}']
    ];
    final days = slotted(rs, minutes);
    final keys = days.keys.toList()..sort();
    data = [
      for (final k in keys)
        [
          _dayName(_dt(k), s),
          _date(_dt(k)),
          for (final m in minutes) ...[
            days[k]![m]?.t.toStringAsFixed(2) ?? '',
            days[k]![m]?.h.toStringAsFixed(1) ?? '',
          ]
        ]
    ];
  }
  await _write(head, data, excel, name);
}

/// Every stored reading. [sensorOnly] leaves out the readings the app
/// recorded itself and keeps only what was downloaded from the sensor.
Future<void> shareAll(String dev, S s,
    {required bool excel, bool sensorOnly = false}) async {
  var rs = await Db.all(dev);
  if (sensorOnly) rs = rs.where((r) => !r.live).toList();
  final head = [s.colDay, s.colDate, s.colClock, s.colTemp, s.colHum, s.colSource];
  final data = [
    for (final r in rs)
      [
        _dayName(_dt(r.ts), s),
        _date(_dt(r.ts)),
        fmtClock(_dt(r.ts), s.ar),
        r.t.toStringAsFixed(2),
        r.h.toStringAsFixed(1),
        r.live ? s.srcApp : s.srcSensor
      ]
  ];
  await _write(head, data, excel, sensorOnly ? 'thermo_sensor' : 'thermo_all');
}

Future<void> _write(List<String> head, List<List<String>> data, bool excel,
    String base) async {
  final dir = await getTemporaryDirectory();
  final name = '${base}_${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
  final File f;
  if (excel) {
    final x = Excel.createExcel();
    final sheet = x[x.getDefaultSheet()!];
    sheet.appendRow([for (final h in head) TextCellValue(h)]);
    for (final row in data) {
      sheet.appendRow([
        // Temperature and humidity (columns that parse as numbers, after the
        // time column) are stored as real numbers so Excel can chart them.
        for (var i = 0; i < row.length; i++)
          (i > 0 && double.tryParse(row[i]) != null)
              ? DoubleCellValue(double.parse(row[i]))
              : TextCellValue(row[i])
      ]);
    }
    f = File('${dir.path}/$name.xlsx')..writeAsBytesSync(x.encode()!);
  } else {
    final b = StringBuffer('﻿'); // BOM so Excel opens UTF-8 (Arabic) right
    b.writeln(head.map(_csvCell).join(','));
    for (final row in data) {
      b.writeln(row.map(_csvCell).join(','));
    }
    f = File('${dir.path}/$name.csv')..writeAsStringSync(b.toString());
  }
  await SharePlus.instance.share(ShareParams(files: [XFile(f.path)]));
}
