import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'alerts.dart';
import 'ble_service.dart';
import 'charts_page.dart';
import 'daily_times.dart';
import 'db.dart';
import 'l10n.dart';
import 'live_page.dart';
import 'export_page.dart';
import 'log_page.dart';
import 'sensor_picker.dart';
import 'settings_page.dart';

late final BleService ble;

/// null = follow the device language; otherwise 'en' or 'ar'.
final ValueNotifier<String?> appLocale = ValueNotifier(null);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Db.open();
  appLocale.value = await Db.getMeta('lang');
  await Alerts.init();
  await DailyTimes.load();
  // If alerts are on but Android is blocking notifications, ask again at start.
  if (Alerts.rules.enabled && !await Alerts.allowed()) {
    Alerts.requestPermission();
  }
  ble = BleService();
  runApp(const App());
  ble.start();
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) {
    ThemeData t(Brightness b) => ThemeData(
        colorSchemeSeed: Colors.teal, brightness: b, useMaterial3: true);
    return ValueListenableBuilder<String?>(
      valueListenable: appLocale,
      builder: (context, lang, _) => MaterialApp(
        title: 'Thermo Logger',
        debugShowCheckedModeBanner: false, // the DEBUG ribbon covers the status bar
        theme: t(Brightness.light),
        darkTheme: t(Brightness.dark),
        locale: lang == null ? null : Locale(lang),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) {
          final s = S.of(context);
          Alerts.strings = s; // notifications follow the app language
          // Respect the user's font size, but cap it so the data layout stays
          // intact: 1.3x on a 720 px wide screen is already very large, and
          // beyond ~1.35x the dense tables cannot fit. Narrow screens are
          // capped lower still.
          final mq = MediaQuery.of(context);
          final narrow = mq.size.width < 400;
          final maxScale = narrow ? 1.15 : 1.35;
          return MediaQuery(
            data: mq.copyWith(
                textScaler: mq.textScaler.clamp(
                    minScaleFactor: 0.85, maxScaleFactor: maxScale)),
            child: Directionality(
              textDirection: s.ar ? TextDirection.rtl : TextDirection.ltr,
              child: child!,
            ),
          );
        },
        home: const Home(),
      ),
    );
  }
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final gearBtn = IconButton(
      tooltip: s.settings,
      icon: const Icon(Icons.settings),
      onPressed: () => Navigator.push(context,
          MaterialPageRoute(builder: (_) => const SettingsPage())),
    );
    // Log tab: whole-data export. Charts tab: filtered export. Not on Live.
    final exportBtn = _tab == 0
        ? null
        : IconButton(
            tooltip: s.export,
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => _tab == 1
                        ? const FullLogExportPage()
                        : const ExportPage())),
          );
    return Scaffold(
      appBar: AppBar(
        title: Text(s.appName),
        // Export stays on the right of the gear in both directions: in Arabic
        // the bar is mirrored, so the order is reversed.
        actions: [
          for (final b in (s.ar ? [exportBtn, gearBtn] : [gearBtn, exportBtn]))
            if (b != null) b,
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          const SensorBar(),
          Expanded(
            child: IndexedStack(index: _tab, children: const [
              LivePage(),
              LogPage(),
              ChartsPage(),
            ]),
          ),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(icon: const Icon(Icons.sensors), label: s.live),
          NavigationDestination(icon: const Icon(Icons.list_alt), label: s.log),
          NavigationDestination(
              icon: const Icon(Icons.show_chart), label: s.charts),
        ],
      ),
    );
  }
}
