/// CX0726 / ThermoBeacon-family protocol, verified against the real sensor.
///
/// Advertisement (manufacturer data, 20 bytes incl. 2-byte company id):
///   [3] button flag (0x80)  [4..9] mac  [10..11] battery mV
///   [12..13] temp  [14..15] humidity  [16..19] uptime seconds (all LE)
/// Temp/humidity are signed 16-bit little-endian, divided by 16.
///
/// GATT (service FFE0): write commands to FFF5, notifications on FFF3.
/// ```
///   01                       -> reply 01 <count u16 LE> ...
///   07 <offset u32> <cnt u32> -> notifications 07 <offset u32> <n> <n*temp> <n*hum>
/// ```
library;

double decodeTH(int lo, int hi) {
  final raw = (hi << 8) | lo;
  return (raw >= 0x8000 ? raw - 0x10000 : raw) / 16.0;
}

class Advert {
  final double temp, hum;
  final int battMv, uptime, rssi;
  final bool button;
  const Advert(this.temp, this.hum, this.battMv, this.uptime, this.rssi,
      this.button);

  /// Piecewise mapping used by the open-source ThermoBeacon parsers.
  int get battPct {
    final v = battMv;
    if (v >= 3000) return 100;
    if (v >= 2600) return (60 + (v - 2600) * 0.1).round();
    if (v >= 2500) return (40 + (v - 2500) * 0.2).round();
    if (v >= 2450) return (20 + (v - 2450) * 0.4).round();
    return 0;
  }
}

Advert? parseAdvert(List<int> m, int rssi) {
  if (m.length != 20) return null; // 22-byte packets are min/max, ignored
  final t = decodeTH(m[12], m[13]);
  final h = decodeTH(m[14], m[15]);
  if (t < -40 || t > 100 || h < 0 || h > 100) return null;
  return Advert(
    t,
    h,
    m[10] | (m[11] << 8),
    m[16] | (m[17] << 8) | (m[18] << 16) | (m[19] << 24),
    rssi,
    (m[3] & 0x80) != 0,
  );
}

class DumpChunk {
  final int offset;
  final List<(double, double)> values;
  const DumpChunk(this.offset, this.values);
}

DumpChunk? parseDump(List<int> b) {
  if (b.length < 6 || b[0] != 0x07) return null;
  final offset = b[1] | (b[2] << 8) | (b[3] << 16) | (b[4] << 24);
  final n = b[5];
  if (n == 0 || b.length < 6 + n * 4) return null;
  return DumpChunk(offset, [
    for (var i = 0; i < n; i++)
      (
        decodeTH(b[6 + i * 2], b[7 + i * 2]),
        decodeTH(b[6 + n * 2 + i * 2], b[7 + n * 2 + i * 2]),
      )
  ]);
}

/// Number of stored history records from the reply to command 01.
int? parseQueryCount(List<int> b) =>
    (b.length >= 3 && b[0] == 0x01) ? (b[1] | (b[2] << 8)) : null;

List<int> dumpCommand(int offset, int count) => [
      0x07,
      for (var i = 0; i < 4; i++) (offset >> (8 * i)) & 0xff,
      for (var i = 0; i < 4; i++) (count >> (8 * i)) & 0xff,
    ];

/// Logging interval is not transmitted; infer it from uptime / record count
/// (record 0 is written at boot) and snap to a standard value.
int inferInterval(int uptime, int count) {
  if (count < 3) return 600;
  final raw = uptime / (count - 1);
  const c = [60, 120, 180, 300, 600, 900, 1200, 1800, 3600];
  return c.reduce((a, b) => (a - raw).abs() <= (b - raw).abs() ? a : b);
}
