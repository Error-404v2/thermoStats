import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'db.dart';
import 'l10n.dart';

/// Upper/lower limits per reading, combined with an OR / AND rule.
///
/// OR : alert if ANY enabled limit is crossed.
/// AND: alert only if temperature AND humidity are both out of range
///      (each one counts as out of range if it crosses either of its limits).
/// A null limit is ignored. Under AND, a reading with no limits set is ignored.
class AlertRules {
  bool enabled;
  bool and;
  double? tMin, tMax, hMin, hMax;
  int cooldownMin;
  AlertRules(
      {this.enabled = false,
      this.and = false,
      this.tMin,
      this.tMax,
      this.hMin,
      this.hMax,
      this.cooldownMin = 30});

  /// Returns the list of violated limits as (kind, value, limit);
  /// empty = no alert. kind: tHigh, tLow, hHigh, hLow.
  List<(String, double, double)> check(double t, double h) {
    final tv = <(String, double, double)>[
      if (tMax != null && t > tMax!) ('tHigh', t, tMax!),
      if (tMin != null && t < tMin!) ('tLow', t, tMin!),
    ];
    final hv = <(String, double, double)>[
      if (hMax != null && h > hMax!) ('hHigh', h, hMax!),
      if (hMin != null && h < hMin!) ('hLow', h, hMin!),
    ];
    if (!and) return [...tv, ...hv];
    final tSet = tMin != null || tMax != null;
    final hSet = hMin != null || hMax != null;
    if (!tSet && !hSet) return [];
    final tOk = !tSet || tv.isNotEmpty;
    final hOk = !hSet || hv.isNotEmpty;
    return (tOk && hOk) ? [...tv, ...hv] : [];
  }

  static double? _d(String? s) => s == null || s.isEmpty ? null : double.tryParse(s);
  static String _s(double? v) => v?.toString() ?? '';

  static Future<AlertRules> load() async => AlertRules(
        enabled: await Db.getMeta('al.on') == '1',
        and: await Db.getMeta('al.and') == '1',
        tMin: _d(await Db.getMeta('al.tmin')),
        tMax: _d(await Db.getMeta('al.tmax')),
        hMin: _d(await Db.getMeta('al.hmin')),
        hMax: _d(await Db.getMeta('al.hmax')),
        cooldownMin: int.tryParse(await Db.getMeta('al.cd') ?? '') ?? 30,
      );

  Future<void> save() async {
    await Db.setMeta('al.on', enabled ? '1' : '0');
    await Db.setMeta('al.and', and ? '1' : '0');
    await Db.setMeta('al.tmin', _s(tMin));
    await Db.setMeta('al.tmax', _s(tMax));
    await Db.setMeta('al.hmin', _s(hMin));
    await Db.setMeta('al.hmax', _s(hMax));
    await Db.setMeta('al.cd', '$cooldownMin');
  }
}

class Alerts {
  static final _n = FlutterLocalNotificationsPlugin();
  static AlertRules rules = AlertRules();
  static S strings = const S(false);
  static DateTime? _last;

  static Future<void> init() async {
    rules = await AlertRules.load();
    await _n.initialize(
        settings: const InitializationSettings(
            android: AndroidInitializationSettings('@mipmap/ic_launcher')));
  }

  static AndroidFlutterLocalNotificationsPlugin? get _android => _n
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// Whether Android currently lets this app post notifications.
  static Future<bool> allowed() async =>
      (await _android?.areNotificationsEnabled()) ?? false;

  /// Asks for the Android 13+ notification permission. Returns the real state
  /// afterwards. Once the user has refused twice Android shows no prompt any
  /// more; the Settings page then offers to open the phone's own settings.
  static Future<bool> requestPermission() async {
    try {
      await _android?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('notification permission request failed: $e');
    }
    return allowed();
  }

  static String _f(double v) => v.toStringAsFixed(1);

  /// Called on every live reading.
  static Future<void> evaluate(double t, double h) async {
    if (!rules.enabled) return;
    final v = rules.check(t, h);
    if (v.isEmpty) return;
    final now = DateTime.now();
    if (_last != null &&
        now.difference(_last!).inMinutes < rules.cooldownMin) {
      return;
    }
    _last = now;
    final s = strings;
    final lines = [
      for (final (k, val, lim) in v)
        switch (k) {
          'tHigh' => s.tooHighT(_f(val), _f(lim)),
          'tLow' => s.tooLowT(_f(val), _f(lim)),
          'hHigh' => s.tooHighH(_f(val), _f(lim)),
          _ => s.tooLowH(_f(val), _f(lim)),
        }
    ];
    await _show(s.alertTitle, lines.join('\n'));
  }

  /// Sends a test notification. Returns false when Android is blocking them.
  static Future<bool> test() async {
    if (!await requestPermission()) return false;
    await _show(strings.alertTitle, strings.testBody);
    return true;
  }

  static Future<void> _show(String title, String body) async {
    if (!await allowed()) return; // blocked: nothing to show
    try {
      await _n.show(
        id: 1,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          // One channel per language: Android fixes a channel's name on creation.
          android: AndroidNotificationDetails(
              strings.ar ? 'alerts_ar' : 'alerts_en', strings.channelName,
              importance: Importance.high,
              priority: Priority.high,
              styleInformation: BigTextStyleInformation(body)),
        ),
      );
    } catch (e) {
      debugPrint('notify failed: $e');
    }
  }
}
