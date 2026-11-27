import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

class Reading {
  final int ts; // unix seconds
  final double t, h;
  final bool live; // true = recorded from live advert, false = device history
  const Reading(this.ts, this.t, this.h, this.live);
}

class Db {
  static late Database _d;

  static Future<void> open() async {
    _d = await openDatabase(
      p.join(await getDatabasesPath(), 'thermo.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE readings('
            'dev TEXT NOT NULL, ts INTEGER NOT NULL, t REAL NOT NULL, '
            'h REAL NOT NULL, live INTEGER NOT NULL, '
            'PRIMARY KEY(dev, ts)) WITHOUT ROWID');
        await db.execute(
            'CREATE TABLE meta(k TEXT PRIMARY KEY, v TEXT NOT NULL)');
      },
    );
  }

  static Future<String?> getMeta(String k) async {
    final r = await _d.query('meta', where: 'k=?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['v'] as String;
  }

  static Future<void> setMeta(String k, String v) async {
    await _d.insert('meta', {'k': k, 'v': v},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> insertAll(String dev, Iterable<Reading> rs) async {
    final b = _d.batch();
    for (final r in rs) {
      b.insert(
          'readings',
          {
            'dev': dev,
            'ts': r.ts,
            't': r.t,
            'h': r.h,
            'live': r.live ? 1 : 0,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await b.commit(noResult: true);
  }

  /// Default sync: append only. A sensor record is skipped if the app already
  /// holds a reading within [tol] seconds of it (e.g. one saved from a live advert).
  static Future<int> insertMissing(
      String dev, List<Reading> rs, int tol) async {
    if (rs.isEmpty) return 0;
    final lo = rs.map((r) => r.ts).reduce((a, b) => a < b ? a : b) - tol;
    final hi = rs.map((r) => r.ts).reduce((a, b) => a > b ? a : b) + tol;
    final ex = (await _d.query('readings',
            columns: ['ts'],
            where: 'dev=? AND ts BETWEEN ? AND ?',
            whereArgs: [dev, lo, hi],
            orderBy: 'ts'))
        .map((m) => m['ts'] as int)
        .toList();
    bool near(int ts) {
      var a = 0, b = ex.length;
      while (a < b) {
        final m = (a + b) >> 1;
        if (ex[m] < ts) {
          a = m + 1;
        } else {
          b = m;
        }
      }
      return (a < ex.length && ex[a] - ts <= tol) ||
          (a > 0 && ts - ex[a - 1] <= tol);
    }

    final add = [for (final r in rs) if (!near(r.ts)) r];
    await insertAll(dev, add);
    return add.length;
  }

  /// Forced sync: sensor data wins inside the range it covers; readings
  /// outside that range are left untouched.
  static Future<void> replaceRange(String dev, List<Reading> rs) async {
    if (rs.isEmpty) return;
    final lo = rs.map((r) => r.ts).reduce((a, b) => a < b ? a : b);
    final hi = rs.map((r) => r.ts).reduce((a, b) => a > b ? a : b);
    await _d.delete('readings',
        where: 'dev=? AND ts BETWEEN ? AND ?', whereArgs: [dev, lo, hi]);
    await insertAll(dev, rs);
  }

  /// Nearest reading to [ts], before or after.
  static Future<Reading?> nearest(String dev, int ts) async {
    Reading? row(List<Map<String, Object?>> r) => r.isEmpty
        ? null
        : Reading(r.first['ts'] as int, (r.first['t'] as num).toDouble(),
            (r.first['h'] as num).toDouble(), (r.first['live'] as int) == 1);
    final before = row(await _d.query('readings',
        where: 'dev=? AND ts<=?',
        whereArgs: [dev, ts],
        orderBy: 'ts DESC',
        limit: 1));
    final after = row(await _d.query('readings',
        where: 'dev=? AND ts>=?',
        whereArgs: [dev, ts],
        orderBy: 'ts ASC',
        limit: 1));
    if (before == null) return after;
    if (after == null) return before;
    return (ts - before.ts) <= (after.ts - ts) ? before : after;
  }

  static Future<List<Reading>> range(String dev, int from, int to) async {
    final r = await _d.query('readings',
        where: 'dev=? AND ts BETWEEN ? AND ?',
        whereArgs: [dev, from, to],
        orderBy: 'ts');
    return [
      for (final m in r)
        Reading(m['ts'] as int, (m['t'] as num).toDouble(),
            (m['h'] as num).toDouble(), (m['live'] as int) == 1)
    ];
  }

  static Future<List<Reading>> all(String dev) async =>
      range(dev, 0, 1 << 40);

  /// (count, first ts, last ts)
  static Future<(int, int?, int?)> stats(String dev) async {
    final r = await _d.rawQuery(
        'SELECT COUNT(*) c, MIN(ts) a, MAX(ts) b FROM readings WHERE dev=?',
        [dev]);
    final m = r.first;
    return (m['c'] as int, m['a'] as int?, m['b'] as int?);
  }

  static Future<List<Reading>> latest(String dev, int n) async {
    final r = await _d.query('readings',
        where: 'dev=?',
        whereArgs: [dev],
        orderBy: 'ts DESC',
        limit: n);
    return [
      for (final m in r)
        Reading(m['ts'] as int, (m['t'] as num).toDouble(),
            (m['h'] as num).toDouble(), (m['live'] as int) == 1)
    ];
  }
}
