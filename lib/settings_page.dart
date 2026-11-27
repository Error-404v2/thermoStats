import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart' show openAppSettings;

import 'alerts.dart';
import 'ble_service.dart' show BleService;
import 'db.dart';
import 'l10n.dart';
import 'main.dart' show ble, appLocale;

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late AlertRules _r;
  late TextEditingController _tMin, _tMax, _hMin, _hMax, _cd;
  bool _ready = false;
  bool _notifOk = true;

  @override
  void initState() {
    super.initState();
    _load();
    _checkNotif();
  }

  Future<void> _checkNotif() async {
    final ok = await Alerts.allowed();
    if (mounted) setState(() => _notifOk = ok);
  }

  Future<void> _load() async {
    _r = Alerts.rules;
    String f(double? v) => v?.toString() ?? '';
    _tMin = TextEditingController(text: f(_r.tMin));
    _tMax = TextEditingController(text: f(_r.tMax));
    _hMin = TextEditingController(text: f(_r.hMin));
    _hMax = TextEditingController(text: f(_r.hMax));
    _cd = TextEditingController(text: '${_r.cooldownMin}');
    setState(() => _ready = true);
  }

  double? _p(TextEditingController c) =>
      c.text.trim().isEmpty ? null : double.tryParse(c.text.trim());

  Future<void> _saveAlerts() async {
    _r.tMin = _p(_tMin);
    _r.tMax = _p(_tMax);
    _r.hMin = _p(_hMin);
    _r.hMax = _p(_hMax);
    _r.cooldownMin = int.tryParse(_cd.text.trim()) ?? 30;
    Alerts.rules = _r;
    await _r.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(S.of(context).saved)));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (!_ready) return const Scaffold(body: SizedBox());
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
        // ---- Language ----
        _Section(s.language, [
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'system', label: Text(s.systemLang)),
              const ButtonSegment(value: 'en', label: Text('English')),
              const ButtonSegment(value: 'ar', label: Text('العربية')),
            ],
            selected: {appLocale.value ?? 'system'},
            onSelectionChanged: (v) async {
              final c = v.first;
              appLocale.value = c == 'system' ? null : c;
              await Db.setMeta('lang', c);
            },
          ),
        ]),

        // ---- App logging ----
        _Section(s.appLogging, [
          Text(s.appLoggingD,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          DropdownButtonFormField<int>(
            initialValue: ble.logSec,
            decoration: const InputDecoration(
                isDense: true, border: OutlineInputBorder()),
            items: [
              for (final v in BleService.logOptions)
                DropdownMenuItem(value: v, child: Text(s.everyMin(v ~/ 60))),
            ],
            onChanged: (v) async {
              await ble.setLogging(v!, ble.logAvg);
              setState(() {});
            },
          ),
          const SizedBox(height: 10),
          Text(s.saveAs),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: true, label: Text(s.saveAvg)),
              ButtonSegment(value: false, label: Text(s.saveSnap)),
            ],
            selected: {ble.logAvg},
            onSelectionChanged: (v) async {
              await ble.setLogging(ble.logSec, v.first);
              setState(() {});
            },
          ),
          const SizedBox(height: 10),
          Text(s.sensorMemNote,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),

        // ---- Alerts ----
        _Section(s.alerts, [
          // Shown when Android is blocking this app's notifications.
          if (!_notifOk)
            Card(
              color: cs.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.notifBlocked,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: cs.onErrorContainer)),
                      const SizedBox(height: 4),
                      Text(s.notifBlockedHelp,
                          style: TextStyle(
                              fontSize: 12, color: cs.onErrorContainer)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        FilledButton(
                            onPressed: () async {
                              // Opens the app's page in Android settings.
                              await openAppSettings();
                            },
                            child: Text(s.openSettings)),
                        OutlinedButton(
                            onPressed: _checkNotif, child: Text(s.checkAgain)),
                      ]),
                    ]),
              ),
            ),
          if (!_notifOk) const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _num(_tMin, '${s.temperature} ${s.minLabel} °C')),
            const SizedBox(width: 8),
            Expanded(child: _num(_tMax, '${s.temperature} ${s.maxLabel} °C')),
          ]),
          // One control between the two rows: Off / OR / AND.
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Center(
              child: SizedBox(
                width: 190,
                child: DropdownButtonFormField<int>(
                  initialValue: !_r.enabled ? 0 : (_r.and ? 2 : 1),
                  decoration: InputDecoration(
                      labelText: s.rule,
                      isDense: true,
                      border: const OutlineInputBorder()),
                  items: [
                    DropdownMenuItem(value: 0, child: Text(s.off)),
                    DropdownMenuItem(value: 1, child: Text(s.modeOr)),
                    DropdownMenuItem(value: 2, child: Text(s.modeAnd)),
                  ],
                  onChanged: (v) async {
                    setState(() {
                      _r.enabled = v != 0;
                      _r.and = v == 2;
                    });
                    await _saveAlerts();
                    if (v != 0) {
                      await Alerts.requestPermission();
                      await _checkNotif();
                    }
                  },
                ),
              ),
            ),
          ),
          Row(children: [
            Expanded(child: _num(_hMin, '${s.humidity} ${s.minLabel} %')),
            const SizedBox(width: 8),
            Expanded(child: _num(_hMax, '${s.humidity} ${s.maxLabel} %')),
          ]),
          const SizedBox(height: 8),
          Text(
              !_r.enabled ? s.ruleHint : (_r.and ? s.ruleAnd : s.ruleOr),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          Text(s.ruleHint,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _num(_cd, s.cooldown)),
            const SizedBox(width: 8),
            Text(s.minUnit),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  final ok = await Alerts.test();
                  await _checkNotif();
                  if (!ok && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(s.notifBlocked)));
                  }
                },
                child: Text(s.testAlert),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(onPressed: _saveAlerts, child: Text(s.save)),
            ),
          ]),
        ]),
      ]),
    ),
    );
  }

  Widget _num(TextEditingController c, String label) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(
            decimal: true, signed: true),
        decoration: InputDecoration(labelText: label, hintText: '—'),
      );
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section(this.title, this.children);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...children,
            ]),
      );
}
