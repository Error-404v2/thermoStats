// Layout tests: draw the dense parts of the app at real phone sizes and with
// large system fonts, and fail on any overflow ("RIGHT OVERFLOWED BY ...").
//
// The Galaxy A22 (SM-A225F) is 720x1600 px at density 320 = 360x800 dp, with
// the user's font size at 1.3. The app caps text scale at 1.15 on screens
// narrower than 400 dp, so we test at 1.3 raw too (worst case if the cap were
// removed) and at the app's capped value.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thermo_logger/live_page.dart';
import 'package:thermo_logger/log_page.dart';
import 'package:thermo_logger/ui.dart';

Agg agg(double tLo, double tHi, double hLo, double hHi) => Agg()
  ..add(tLo, hLo)
  ..add(tHi, hHi);

Widget host(Widget child, {required bool ar, required double scale}) =>
    MaterialApp(
      locale: Locale(ar ? 'ar' : 'en'),
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: Directionality(
            textDirection: ar ? TextDirection.rtl : TextDirection.ltr,
            child: Scaffold(body: child),
          ),
        ),
      ),
    );

void main() {
  // Phone widths in logical pixels: A22 (360), small (320), S25 Ultra (412).
  const widths = [320.0, 360.0, 412.0];
  const scales = [1.0, 1.15, 1.3, 1.5];

  for (final w in widths) {
    for (final scale in scales) {
      for (final ar in [false, true]) {
        final name = '${w.toInt()}dp x$scale ${ar ? 'ar' : 'en'}';

        testWidgets('log rows and headings fit: $name', (tester) async {
          tester.view.physicalSize = Size(w * 2, 800 * 2);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          // Worst-case values: negative temperatures with wide ranges.
          await tester.pumpWidget(host(
            Column(children: [
              LogHeader(level: 0, label: '2026', agg: agg(-12.5, 29.5, 46, 100)),
              LogHeader(
                  level: 1,
                  label: ar ? 'نوفمبر 2026' : 'Nov 2026',
                  agg: agg(-12.5, 29.5, 46, 100)),
              LogHeader(
                  level: 2,
                  label: ar ? 'الأربعاء 22' : 'Wed 22',
                  agg: agg(-12.5, 29.5, 46, 100)),
              SizedBox(
                  height: 30,
                  child: HourRow(
                      hour: 23, agg: agg(-12.5, 29.5, 46, 100), ar: ar)),
              SizedBox(
                  height: 30,
                  child: HourRow(hour: 0, agg: agg(26.1, 26.6, 50, 51), ar: ar)),
            ]),
            ar: ar,
            scale: scale,
          ));
          expect(tester.takeException(), isNull);
        });

        testWidgets('big live readings fit: $name', (tester) async {
          tester.view.physicalSize = Size(w * 2, 800 * 2);
          tester.view.devicePixelRatio = 2;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(host(
            const Row(children: [
              Expanded(
                  child: BigReading(
                      value: '-12.5',
                      unit: '°C',
                      label: 'Temperature',
                      color: Colors.teal)),
              Expanded(
                  child: BigReading(
                      value: '100',
                      unit: '%',
                      label: 'Humidity',
                      color: Colors.blue)),
            ]),
            ar: ar,
            scale: scale,
          ));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
