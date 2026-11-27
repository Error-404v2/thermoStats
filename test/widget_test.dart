import 'package:flutter_test/flutter_test.dart';
import 'package:thermo_logger/protocol.dart';

// Byte strings below were captured from the real CX0726 sensor.
List<int> h(String s) =>
    s.split(' ').map((e) => int.parse(e, radix: 16)).toList();

void main() {
  test('advertisement', () {
    final a = parseAdvert(
        h('1b 00 00 00 45 02 00 00 8e 6f 3f 0c ae 01 1b 03 f8 c6 03 00'), -50)!;
    expect(a.temp, 26.875);
    expect(a.hum, 49.6875);
    expect(a.battMv, 3135);
    expect(a.uptime, 247544);
    expect(a.battPct, 100);
  });

  test('min/max advert (22 bytes) is ignored', () {
    expect(
        parseAdvert(
            h('1b 00 00 00 45 02 00 00 8e 6f ec 01 60 07 00 00 81 01 ab 65 00 00'),
            -50),
        isNull);
  });

  test('query count', () {
    expect(
        parseQueryCount(
            h('01 9e 01 00 00 01 a9 01 87 03 9d 01 86 03 88 03 95 03 00 00')),
        414);
  });

  test('history chunk', () {
    final c = parseDump(
        h('07 00 00 00 00 03 bb 01 d0 01 c9 01 02 04 5d 03 8a 03 00 00'))!;
    expect(c.offset, 0);
    expect(c.values, [(27.6875, 64.125), (29.0, 53.8125), (28.5625, 56.625)]);
  });

  test('dump command and interval inference', () {
    expect(dumpCommand(0, 3), h('07 00 00 00 00 03 00 00 00'));
    expect(inferInterval(248303, 414), 600);
  });
}
