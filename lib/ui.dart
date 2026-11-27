import 'package:flutter/widgets.dart';

String two(int n) => n.toString().padLeft(2, '0');

/// 12-hour clock helpers: "2:05 PM" / "٢:٠٥ م" style (Arabic uses ص / م).
String ampm(int h, bool ar) => h < 12 ? (ar ? 'ص' : 'AM') : (ar ? 'م' : 'PM');
int hour12(int h) => h % 12 == 0 ? 12 : h % 12;
String fmtClock(DateTime d, bool ar) =>
    '${hour12(d.hour)}:${two(d.minute)} ${ampm(d.hour, ar)}';
String fmtHour(int h, bool ar) => '${hour12(h)}:00 ${ampm(h, ar)}';
String fmtTime(DateTime d, [bool ar = false]) =>
    '${d.year}-${two(d.month)}-${two(d.day)} ${fmtClock(d, ar)}';

DateTime tsToDate(int ts) => DateTime.fromMillisecondsSinceEpoch(ts * 1000);
int dateToTs(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;

const tabular = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);

/// Running avg / min / max of temperature and humidity.
class Agg {
  int n = 0;
  double _ts = 0, _hs = 0;
  double tMin = double.infinity, tMax = double.negativeInfinity;
  double hMin = double.infinity, hMax = double.negativeInfinity;

  void add(double t, double h) {
    n++;
    _ts += t;
    _hs += h;
    if (t < tMin) tMin = t;
    if (t > tMax) tMax = t;
    if (h < hMin) hMin = h;
    if (h > hMax) hMax = h;
  }

  double get tAvg => _ts / n;
  double get hAvg => _hs / n;
}
