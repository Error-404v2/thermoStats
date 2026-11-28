import 'package:flutter/material.dart';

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

/// Avg, min and max as coloured spans. Temperature (primary) and humidity
/// (tertiary) are separated by a divider; min is blue (↓), max red (↑).
/// Indices: 0 tAvg, 1 tMin, 2 tMax, 3 divider, 4 hAvg, 5 hMin, 6 hMax.
List<InlineSpan> statSpans(Agg a, ColorScheme cs, {double size = 12.5}) {
  final dark = cs.brightness == Brightness.dark;
  final lo = dark ? const Color(0xFF8AB4FF) : const Color(0xFF1565C0);
  final hi = dark ? const Color(0xFFFF8A80) : const Color(0xFFC62828);
  TextStyle st(Color c, {bool b = false}) => TextStyle(
      fontSize: size,
      color: c,
      fontWeight: b ? FontWeight.w700 : FontWeight.w400,
      fontFeatures: const [FontFeature.tabularFigures()]);
  return [
    TextSpan(text: '${a.tAvg.toStringAsFixed(1)}°', style: st(cs.primary, b: true)),
    TextSpan(text: ' ↓${a.tMin.toStringAsFixed(1)}', style: st(lo)),
    TextSpan(text: ' ↑${a.tMax.toStringAsFixed(1)}', style: st(hi)),
    TextSpan(text: '  │  ', style: st(cs.outlineVariant)),
    TextSpan(text: '${a.hAvg.toStringAsFixed(0)}%', style: st(cs.tertiary, b: true)),
    TextSpan(text: ' ↓${a.hMin.toStringAsFixed(0)}', style: st(lo)),
    TextSpan(text: ' ↑${a.hMax.toStringAsFixed(0)}', style: st(hi)),
  ];
}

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
