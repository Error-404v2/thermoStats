import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'package:permission_handler/permission_handler.dart';

import 'alerts.dart';
import 'db.dart';
import 'l10n.dart';
import 'protocol.dart';
import 'ui.dart' show Agg;

/// Status is stored as a code + args so the UI can show it in any language.
enum St { starting, permission, searching, listening, live, waitAdvert,
  connecting, downloading, synced, refreshed, failed, scanError, off }

/// A ThermoBeacon heard nearby (any of them, not only the selected one).
class Nearby {
  final String id;
  int rssi;
  DateTime seen;
  Advert? adv;
  Nearby(this.id, this.rssi, this.seen, this.adv);

  /// Short label: the last two bytes of the MAC, e.g. "ThermoBeacon EE:FF".
  static String label(String id) =>
      'ThermoBeacon ${id.length > 5 ? id.substring(id.length - 5) : id}';
}

final _svc = Uuid.parse('ffe0');
final _tx = Uuid.parse('fff5');
final _rx = Uuid.parse('fff3');
final _adv = Uuid.parse('fff0'); // service UUID in the sensor's broadcasts

/// Owns all Bluetooth activity:
///  * continuous passive scan -> live readings (no connection needed)
///  * periodic GATT history sync -> fills any gaps while the phone was away
class BleService extends ChangeNotifier {
  final _ble = FlutterReactiveBle();
  StreamSubscription<DiscoveredDevice>? _scan;
  Timer? _syncTimer;

  String? deviceId;
  Advert? live;
  DateTime? liveAt;
  int interval = 600;
  St st = St.starting;
  List<int> stArgs = const [];
  String? stDetail; // raw error text, shown under the translated status

  String status(S s) => (stale && syncProgress == null) ? s.stStale : switch (st) {
        St.starting => s.stStarting,
        St.permission => s.stPermission,
        St.searching => s.stSearching,
        St.listening => s.stListening,
        St.live => s.stLive,
        St.waitAdvert => s.stWaitAdvert,
        St.connecting => s.stConnecting,
        St.downloading => s.stDownloading(stArgs[0]),
        St.synced => s.stSynced(stArgs[0], stArgs[1]),
        St.refreshed => s.stRefreshed(stArgs[0]),
        St.failed => s.stFailed,
        St.scanError => s.stScanError,
        St.off => s.stDisconnected,
      };

  // ---- Sensor selection (the chip at the top of the app) ----
  /// Every ThermoBeacon heard recently, keyed by id. Several phones can listen
  /// to the same sensor at once; only the history download is one-at-a-time.
  final Map<String, Nearby> nearby = {};
  /// True after the user pressed Disconnect: don't auto-pick a sensor.
  bool manualOff = false;
  DateTime _nearbyNotified = DateTime(2000);

  /// Nearby sensors heard in the last 2 minutes, strongest signal first.
  List<Nearby> get nearbyList {
    final now = DateTime.now();
    final l = nearby.values
        .where((n) => now.difference(n.seen).inSeconds < 120)
        .toList()
      ..sort((a, b) => b.rssi.compareTo(a.rssi));
    return l;
  }

  /// Selected and heard within the last minute.
  bool get connected => deviceId != null && _heardAt != null && !stale;

  Future<void> selectDevice(String id) async {
    if (id == deviceId) return;
    deviceId = id;
    manualOff = false;
    await Db.setMeta('device', id);
    await Db.setMeta('manualOff', '0');
    _resetLive();
    final n = nearby[id];
    if (n?.adv != null) {
      // Show the reading we already have for it straight away.
      live = n!.adv;
      liveAt = n.seen;
      _heardAt = n.seen;
      _set(St.live);
    } else {
      _set(St.listening);
    }
    await _refreshStats();
    notifyListeners();
    // Pull its history a moment later (needs a fresh broadcast first).
    Future.delayed(const Duration(seconds: 3), sync);
  }

  /// Stop following the current sensor. Nearby sensors are still listed so
  /// the user can connect to one again.
  Future<void> disconnect() async {
    deviceId = null;
    manualOff = true;
    await Db.setMeta('device', '');
    await Db.setMeta('manualOff', '1');
    _resetLive();
    _set(St.off);
    _dataVersion++;
    notifyListeners();
  }

  void _resetLive() {
    live = null;
    liveAt = null;
    _heardAt = null;
    _bucket = -1;
    _acc = Agg();
    dbCount = 0;
    firstTs = lastTs = null;
  }

  void _set(St s, [List<int> args = const [], String? detail]) {
    st = s;
    stArgs = args;
    stDetail = detail;
  }
  double? syncProgress; // null = idle, 0..1 while syncing
  DateTime? lastSync;
  int dbCount = 0;
  int? firstTs, lastTs;
  int _dataVersion = 0;
  int get dataVersion => _dataVersion;

  Future<void> start() async {
    final saved = await Db.getMeta('device');
    deviceId = (saved == null || saved.isEmpty) ? null : saved; // '' = none
    manualOff = await Db.getMeta('manualOff') == '1';
    interval = int.tryParse(await Db.getMeta('interval') ?? '') ?? 600;
    liveSec = int.tryParse(await Db.getMeta('liveSec') ?? '') ?? 5;
    if (!liveOptions.contains(liveSec)) liveSec = 5;
    logSec = int.tryParse(await Db.getMeta('logSec') ?? '') ?? 60;
    if (!logOptions.contains(logSec)) logSec = 60;
    logAvg = (await Db.getMeta('logAvg') ?? '1') == '1';
    final ls = int.tryParse(await Db.getMeta('lastSync') ?? '');
    if (ls != null) lastSync = DateTime.fromMillisecondsSinceEpoch(ls * 1000);
    await _refreshStats();
    final res = await [Permission.bluetoothScan, Permission.bluetoothConnect]
        .request();
    if (res.values.any((s) => !s.isGranted)) {
      _set(St.permission);
      notifyListeners();
      return;
    }
    _startScan();
    // Sync soon after start, then every logging interval.
    Future.delayed(const Duration(seconds: 4), sync);
    _syncTimer =
        Timer.periodic(Duration(seconds: interval), (_) => sync());
    // Watchdog: if nothing has been heard for 45 s (e.g. Android paused the
    // scan while the app was in the background), restart listening.
    _watchdog = Timer.periodic(const Duration(seconds: 15), (_) {
      if (syncProgress != null) return;
      final at = _heardAt;
      if (at == null || DateTime.now().difference(at).inSeconds > 45) {
        _startScan();
      } else {
        notifyListeners(); // keeps "last update" and the stale note current
      }
    });
  }

  Timer? _watchdog;

  /// True when no broadcast has been heard for over a minute.
  bool get stale =>
      _heardAt != null && DateTime.now().difference(_heardAt!).inSeconds > 60;

  // ---- Live update speed (the toggle at the top of the Live page) ----
  // The sensor broadcasts about once a second. The phone keeps one scan open
  // and the screen shows a new value every [liveSec] seconds (1, 5, 10, 30 or
  // 60). Slower choices also use gentler scan modes to save battery. The
  // app's own log (1 minute or slower) averages every broadcast it hears.
  static const liveOptions = [1, 5, 10, 30, 60];
  int liveSec = 5;
  DateTime? _heardAt; // last broadcast of any kind (for the watchdog)
  DateTime _shownAt = DateTime(2000);
  bool _forceShow = false;

  Future<void> setLiveInterval(int sec) async {
    liveSec = liveOptions.contains(sec) ? sec : 5;
    await Db.setMeta('liveSec', '$liveSec');
    _forceShow = true; // show the next reading straight away
    _startScan();
  }

  ScanMode get _mode => liveSec <= 1
      ? ScanMode.lowLatency
      : liveSec <= 5
          ? ScanMode.balanced
          : ScanMode.lowPower;

  void _startScan() {
    _scan?.cancel();
    _scan = null;
    _set(deviceId != null
        ? St.listening
        : manualOff
            ? St.off
            : St.searching);
    notifyListeners();
    _listen(_mode);
  }

  /// Quick refresh (pull-down on Live): restart the listener at full speed,
  /// wait for the next broadcast (max ~6 s) and save it as a reading.
  /// Does not connect and does not touch the sensor's stored history.
  /// Pull-to-refresh on Live. Reuses the scan that is already listening (the
  /// sensor broadcasts about once a second), so nothing is restarted and
  /// Android has nothing to throttle. Pulls while one is running share it.
  Future<void> quickRefresh() =>
      _quick ??= _doQuickRefresh().whenComplete(() => _quick = null);

  Future<void> _doQuickRefresh() async {
    if (deviceId == null || syncProgress != null) return;
    final before = liveAt;
    _forceShow = true; // show the very next broadcast, whatever the speed
    // Reuse the scan that is already listening; only start one if none runs.
    // Restarting scans is what Android throttles.
    if (_scan == null) _listen(ScanMode.lowLatency);
    final end = DateTime.now().add(const Duration(seconds: 4));
    while (liveAt == before && DateTime.now().isBefore(end)) {
      await Future.delayed(const Duration(milliseconds: 150));
    }
  }

  Future<void>? _quick;
  final List<DateTime> _scanStarts = [];
  Timer? _retry;

  void _listen(ScanMode mode) {
    // Stay under Android's limit of 5 scan starts per 30 seconds: if we are at
    // 4, wait until the oldest start is more than 30 s old.
    final now = DateTime.now();
    _scanStarts.removeWhere((t) => now.difference(t).inSeconds >= 30);
    if (_scanStarts.length >= 4) {
      final wait = 31 - now.difference(_scanStarts.first).inSeconds;
      _retry?.cancel();
      _retry = Timer(Duration(seconds: wait.clamp(1, 31)), () => _listen(mode));
      return;
    }
    _scanStarts.add(now);
    _scan?.cancel();
    _scan = _ble
        .scanForDevices(
            // Filter on the sensor's advertised service (FFF0). Android pauses
            // unfiltered scans when the screen is off; filtered ones keep going.
            withServices: [_adv],
            scanMode: mode,
            requireLocationServicesEnabled: false)
        .listen(_onAdvert, onError: (e) {
      _scan = null;
      // A scan error is usually temporary (e.g. throttling): don't alarm the
      // user, retry once the 30 s window has passed.
      _set(St.listening);
      notifyListeners();
      _retry?.cancel();
      _retry = Timer(const Duration(seconds: 31), _startScan);
    });
  }

  Future<void> _onAdvert(DiscoveredDevice d) async {
    if (d.name != 'ThermoBeacon') return;
    final a = parseAdvert(d.manufacturerData, d.rssi);
    final now = DateTime.now();
    // Remember every sensor in range for the picker.
    final known = nearby[d.id];
    if (known == null) {
      nearby[d.id] = Nearby(d.id, d.rssi, now, a);
    } else {
      known
        ..rssi = d.rssi
        ..seen = now
        ..adv = a ?? known.adv;
    }
    if (deviceId == null) {
      if (manualOff) {
        // Keep the picker fresh without rebuilding on every broadcast.
        if (known == null ||
            now.difference(_nearbyNotified).inSeconds >= 2) {
          _nearbyNotified = now;
          notifyListeners();
        }
        return;
      }
      deviceId = d.id; // first launch: follow the first sensor heard
      await Db.setMeta('device', d.id);
      await _refreshStats();
    }
    if (d.id != deviceId) {
      if (known == null) notifyListeners(); // a new sensor appeared
      return;
    }
    if (a == null) return;
    _heardAt = now;
    // The screen (and alerts) update every [liveSec] seconds; a pull-down or a
    // change of speed shows the next broadcast immediately.
    if (_forceShow ||
        now.difference(_shownAt).inMilliseconds >= liveSec * 1000 - 300) {
      _forceShow = false;
      _shownAt = now;
      live = a;
      liveAt = now;
      if (syncProgress == null) _set(St.live);
      Alerts.evaluate(a.temp, a.hum);
      notifyListeners();
    }
    // The app's log averages every broadcast, shown or not.
    await _log(a);
  }

  // ---- App logging (the phone's own record, independent of the sensor) ----
  // Periods are aligned to the clock (e.g. 14:00, 14:01 …). In average mode the
  // mean of every broadcast heard in the period is stored at the period start;
  // in snapshot mode the first reading of each period is stored.
  /// The app never logs more often than once a minute.
  static const logOptions = [60, 120, 300, 600, 900, 1800, 3600];
  int logSec = 60;
  bool logAvg = true;
  int _bucket = -1;
  Agg _acc = Agg();
  DateTime _statsAt = DateTime(2000);

  Future<void> setLogging(int sec, bool avg) async {
    logSec = sec < 60 ? 60 : sec;
    logAvg = avg;
    _bucket = -1;
    _acc = Agg();
    await Db.setMeta('logSec', '$logSec');
    await Db.setMeta('logAvg', avg ? '1' : '0');
    notifyListeners();
  }

  Future<void> _log(Advert a) async {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    Reading? out;
    final b = now ~/ logSec;
    if (logAvg) {
      if (b != _bucket) {
        if (_bucket >= 0 && _acc.n > 0) {
          out = Reading(_bucket * logSec, _acc.tAvg, _acc.hAvg, true);
        }
        _bucket = b;
        _acc = Agg();
      }
      _acc.add(a.temp, a.hum);
    } else if (b != _bucket) {
      _bucket = b;
      out = Reading(now, a.temp, a.hum, true);
    }
    if (out == null) return;
    await Db.insertAll(deviceId!, [out]);
    // Don't rebuild the log on every single broadcast.
    if (DateTime.now().difference(_statsAt).inSeconds >= 30) {
      _statsAt = DateTime.now();
      await _refreshStats();
    }
  }

  Future<void> _refreshStats() async {
    if (deviceId == null) return;
    final s = await Db.stats(deviceId!);
    dbCount = s.$1;
    firstTs = s.$2;
    lastTs = s.$3;
    _dataVersion++;
  }

  /// Download the sensor's full stored history and merge it into the DB.
  ///
  /// [force] false (default): append only, existing app data is kept.
  /// [force] true (pull-to-refresh): replace app data inside the sensor's
  /// time range with the sensor's own records.
  Future<void> sync({bool force = false}) async {
    final id = deviceId;
    final adv = live, advAt = liveAt;
    if (id == null || syncProgress != null) return;
    if (adv == null || advAt == null) {
      _set(St.waitAdvert);
      notifyListeners();
      return;
    }
    syncProgress = 0;
    _set(St.connecting);
    notifyListeners();

    final got = <int, (double, double)>{};
    final done = Completer<void>();
    StreamSubscription<List<int>>? notifySub;
    late StreamSubscription<ConnectionStateUpdate> conn;
    int? total;
    var lastNotify = DateTime.now();

    conn = _ble
        .connectToDevice(id: id, connectionTimeout: const Duration(seconds: 15))
        .listen((u) async {
      // A failed connection is reported as "disconnected", not as an error:
      // fail fast instead of waiting for the 3-minute timeout.
      if (u.connectionState == DeviceConnectionState.disconnected) {
        if (!done.isCompleted) {
          done.completeError(StateError('disconnected: ${u.failure}'));
        }
        return;
      }
      if (u.connectionState == DeviceConnectionState.connected) {
        try {
          final q = QualifiedCharacteristic(
              serviceId: _svc, characteristicId: _tx, deviceId: id);
          final r = QualifiedCharacteristic(
              serviceId: _svc, characteristicId: _rx, deviceId: id);
          final countC = Completer<int>();
          notifySub = _ble.subscribeToCharacteristic(r).listen((b) {
            lastNotify = DateTime.now();
            final c = parseQueryCount(b);
            if (c != null && !countC.isCompleted) countC.complete(c);
            final ch = parseDump(b);
            if (ch != null) {
              for (var i = 0; i < ch.values.length; i++) {
                got[ch.offset + i] = ch.values[i];
              }
              if (total != null && total! > 0) {
                syncProgress = got.length / total!;
                notifyListeners();
              }
            }
          });
          await Future.delayed(const Duration(milliseconds: 300));
          await _ble.writeCharacteristicWithResponse(q, value: [0x01]);
          total = await countC.future.timeout(const Duration(seconds: 5));
          _set(St.downloading, [total!]);
          notifyListeners();
          // Request in blocks; each notification carries ~3 records at MTU 23.
          // Re-request from the first missing offset until complete.
          var stalls = 0;
          while (true) {
            final missing = [
              for (var i = 0; i < total!; i++)
                if (!got.containsKey(i)) i
            ];
            if (missing.isEmpty || stalls > 5) break;
            final start = missing.first;
            final before = got.length;
            final n = (total! - start).clamp(1, 30);
            await _ble.writeCharacteristicWithResponse(q,
                value: dumpCommand(start, n));
            lastNotify = DateTime.now();
            while (DateTime.now().difference(lastNotify) <
                const Duration(milliseconds: 600)) {
              await Future.delayed(const Duration(milliseconds: 100));
            }
            stalls = got.length == before ? stalls + 1 : 0;
          }
          if (!done.isCompleted) done.complete();
        } catch (e) {
          if (!done.isCompleted) done.completeError(e);
        }
      }
    }, onError: (e) {
      if (!done.isCompleted) done.completeError(e);
    });

    try {
      await done.future.timeout(const Duration(minutes: 3));
      final added = await _store(id, adv, advAt, total ?? 0, got, force);
      lastSync = DateTime.now();
      await Db.setMeta(
          'lastSync', '${lastSync!.millisecondsSinceEpoch ~/ 1000}');
      force
          ? _set(St.refreshed, [got.length])
          : _set(St.synced, [added, got.length]);
    } catch (e) {
      debugPrint('sync failed: $e'); // technical detail stays in the log
      _set(St.failed);
    } finally {
      await notifySub?.cancel();
      await conn.cancel(); // disconnects
      syncProgress = null;
      await _refreshStats();
      notifyListeners();
    }
  }

  Future<int> _store(String id, Advert adv, DateTime advAt, int total,
      Map<int, (double, double)> got, bool force) async {
    if (total == 0 || got.isEmpty) return 0;
    final iv = inferInterval(adv.uptime, total);
    if (iv != interval) {
      interval = iv;
      await Db.setMeta('interval', '$iv');
    }
    // Boot time is stable for a given power-on; reuse the stored estimate if
    // close so repeated syncs produce identical timestamps (dedup by PK).
    var boot = advAt.millisecondsSinceEpoch ~/ 1000 - adv.uptime;
    final prev = int.tryParse(await Db.getMeta('boot:$id') ?? '');
    if (prev != null && (prev - boot).abs() < 30) boot = prev;
    await Db.setMeta('boot:$id', '$boot');
    // Anchor on the newest record: robust even if the sensor memory wraps.
    final newest = boot + (adv.uptime ~/ iv) * iv;
    final rs = [
      for (final e in got.entries)
        Reading(newest - (total - 1 - e.key) * iv, e.value.$1, e.value.$2,
            false)
    ];
    if (force) {
      await Db.replaceRange(id, rs);
      return rs.length;
    }
    return Db.insertMissing(id, rs, iv ~/ 2);
  }

  Future<void> forgetDevice() => disconnect();

  @override
  void dispose() {
    _scan?.cancel();
    _syncTimer?.cancel();
    _retry?.cancel();
    _watchdog?.cancel();
    super.dispose();
  }
}
