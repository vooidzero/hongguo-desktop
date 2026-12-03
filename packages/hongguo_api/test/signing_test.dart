import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:test/test.dart';
import 'package:hongguo_api/src/signing/primitives.dart';
import 'package:hongguo_api/src/signing/digest.dart';
import 'package:hongguo_api/src/signing/medusa.dart';

Iterable<String> vectors(String name) => File(
  'test/fixtures/$name',
).readAsLinesSync().where((l) => l.isNotEmpty && !l.startsWith('#'));
void main() {
  test('device signature uses the December 2026 flags profile', () {
    expect(medusaFlags('device_type=23127PN0CC'), List.filled(8, 0));
    // Historical emulator vectors retain their original flags.
    expect(medusaFlags('aid=8662'), [8, 0, 0, 0, 0, 0, 0, 0]);
  });
  test('Gorgon and Helios match all upstream SDK header vectors', () {
    var count = 0;
    for (final line in vectors('headers_v5.tsv')) {
      final p = line.split('\t'), query = p[0].substring(p[0].indexOf('?') + 1);
      final body = p[1] == '-' ? null : fromHex(p[1]), ts = int.parse(p[2]);
      final g = fromHex(p[3]), h = base64.decode(p[4]);
      expect(
        gorgon(query, body, ts, g[2] | (g[3] << 8)),
        p[3],
        reason: 'gorgon vector $count',
      );
      expect(helios(ts, word(h, 0)), p[4], reason: 'helios vector $count');
      count++;
    }
    expect(count, greaterThanOrEqualTo(8));
  });
  test(
    'every field 13 tail matches upstream; forced variant 5 heads match',
    () {
      var count = 0, heads = 0;
      for (final line in vectors('f13_v5.txt')) {
        final p = line.split(':'),
            input = fromHex(p[0]),
            expected = fromHex(p[2]);
        final q = input.sublist(0, 32),
            b = input.sublist(32, 48),
            ts = word(input, 48);
        expect(digestTail(expected.sublist(0, 16)), expected.sublist(16));
        if (p[1] == '5') {
          expect(digest5(q, b, ts), expected);
          heads++;
        }
        count++;
      }
      expect(heads, greaterThanOrEqualTo(20));
      expect(count, greaterThanOrEqualTo(320));
    },
  );
  test(
    'complete Medusa matches upstream SDK vectors using verified variant 5',
    () {
      var count = 0;
      for (final line in vectors('medusa_v5.tsv')) {
        final p = line.split('\t'),
            query = p[0].substring(p[0].indexOf('?') + 1),
            ts = int.parse(p[2]);
        final q = sm3(utf8.encode(query)),
            b = p[1] == '-' ? Uint8List(16) : md5Bytes(fromHex(p[1]));
        if (digestVariant(q, b, ts) != 5) continue;
        final env = SigningEnvironment(
          0,
          overrides: {
            ...jsonDecode(p[4]) as Map<String, dynamic>,
            'Status': 377,
          },
        );
        final rnd = jsonDecode(p[5]);
        expect(
          medusa(
            query,
            q,
            digest5(q, b, ts),
            ts,
            p[3],
            env,
            messageRandom: rnd['Message'],
            keyRandom: rnd['Key'],
            packedRandom: rnd['Packed'],
          ),
          p[6],
          reason: 'medusa vector $count',
        );
        count++;
      }
      // Two of the complete upstream vectors select branch 5. The remaining
      // vectors select branch 12, which this implementation does not claim.
      expect(count, 2);
    },
  );
}
