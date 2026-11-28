// Independent Dart implementation of the documented protocol primitives.
// Algorithm reference: openhongguo (Apache-2.0); see THIRD_PARTY_NOTICES.md.
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/digests/sm3.dart';

Uint8List bytes(Iterable<int> values) => Uint8List.fromList(values.toList());
Uint8List fromHex(String s) => bytes([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);
String toHex(List<int> b) =>
    b.map((n) => n.toRadixString(16).padLeft(2, '0')).join();
Uint8List le32(int n) => (ByteData(
  4,
)..setUint32(0, n & 0xffffffff, Endian.little)).buffer.asUint8List();
Uint8List be32(int n) =>
    (ByteData(4)..setUint32(0, n & 0xffffffff)).buffer.asUint8List();
int word(List<int> b, int at) =>
    ByteData.sublistView(bytes(b)).getUint32(at, Endian.little);
int ror32(int v, int n) {
  n &= 31;
  v &= 0xffffffff;
  return ((v >>> n) | (v << (32 - n))) & 0xffffffff;
}

int rol32(int v, int n) => ror32(v, 32 - (n & 31));
int ror64(int v, int n) => (v >>> n) | (v << (64 - n));
List<int> md5Bytes(List<int> b) => md5.convert(b).bytes;
Uint8List sm3(List<int> b) => SM3Digest().process(bytes(b));

List<int> varint(int value) {
  final out = <int>[];
  while (value < 0 || value > 127) {
    out.add((value & 127) | 128);
    value = value >>> 7;
  }
  return [...out, value];
}

List<int> pi(int tag, int n) => [
  ...varint(tag << 3),
  ...varint((n << 1) ^ (n >> 63)),
];
List<int> pb(int tag, List<int> b) =>
    b.isEmpty ? [] : [...varint((tag << 3) | 2), ...varint(b.length), ...b];
List<int> ps(int tag, String value) => pb(tag, utf8.encode(value));
List<int> pf(int tag, double value) => [
  ...varint((tag << 3) | 5),
  ...(ByteData(4)..setFloat32(0, value, Endian.little)).buffer.asUint8List(),
];
double f32(double v) =>
    (ByteData(4)..setFloat32(0, v, Endian.little)).getFloat32(0, Endian.little);
int foldHash(int seed, List<int> data) {
  var h = seed;
  for (var i = 0; i < data.length; i++) {
    h =
        (i.isEven
            ? (h >>> 4) ^ h ^ (h << 6) ^ data[i]
            : ~((h >>> 7) ^ h ^ (data[i] | (h << 12)))) &
        0xffffffff;
  }
  return h;
}

String gorgon(
  String query,
  List<int>? body,
  int timestamp,
  int random, {
  List<int> flags = const [8, 0, 0, 0, 0, 0, 0, 0],
}) {
  final input = [
    ...md5Bytes(utf8.encode(query)).take(4),
    ...(body == null ? List.filled(4, 0) : md5Bytes(body).take(4)),
    0,
    0,
    0,
    0,
    ...le32(0x040a0300),
    ...be32(timestamp),
  ];
  final key = [
    0x4a,
    flags[0],
    0x16,
    (random >> 8) & 255,
    0x47,
    0x6c,
    flags[1],
    random & 255,
  ];
  final s = List.generate(256, (i) => i);
  var j = 0;
  for (var i = 0; i < 256; i++) {
    j = (j + s[i] + key[i % 8]) & 255;
    s[i] = s[j];
  }
  j = 0;
  final out = Uint8List(input.length);
  for (var i = 0; i < input.length; i++) {
    final x = s[(i + 1) & 255];
    j += x;
    final y = s[j & 255];
    s[(i + 1) & 255] = y;
    out[i] = input[i] ^ s[(y + y) & 255];
  }
  for (var i = 0; i < out.length; i++) {
    final swapped = ((out[i] >> 4) | (out[i] << 4)) & 255;
    final v = out[(i + 1) % out.length] ^ swapped;
    var reversed = 0;
    for (var bit = 0; bit < 8; bit++) {
      reversed = (reversed << 1) | ((v >> bit) & 1);
    }
    out[i] = ~(reversed ^ 20);
  }
  return toHex([
    0x84,
    4,
    random & 255,
    (random >> 8) & 255,
    flags[0],
    flags[1],
    ...out,
  ]);
}

String helios(
  int timestamp,
  int random, {
  String license = '646637794',
  String aid = '8662',
}) {
  final ascii = bytes(
    utf8.encode(toHex(md5Bytes([...le32(random), ...utf8.encode(aid)]))),
  );
  final view = ByteData.sublistView(ascii);
  final words = List.generate(4, (i) => view.getUint64(i * 8, Endian.little));
  final table = <int>[words[0]], queue = <int>[words[2], words[3]];
  var a = words[0], b = words[1];
  for (var i = 0; i < 34; i++) {
    final x = (ror64(b, 8) + a) ^ i;
    queue.add(x);
    a = x ^ ror64(a, 61);
    table.add(a);
    b = queue.removeAt(0);
  }
  final text = utf8.encode('$timestamp-$license-$aid');
  final pad = 16 - text.length % 16;
  final plain = bytes([...text, ...List.filled(pad, pad)]);
  final data = ByteData.sublistView(plain);
  final out = <int>[...le32(random)];
  for (var offset = 0; offset < plain.length; offset += 16) {
    var a = data.getUint64(offset, Endian.little),
        b = data.getUint64(offset + 8, Endian.little);
    for (final key in table.take(34)) {
      b = key ^ (a + ror64(b, 8));
      a = b ^ ror64(a, 61);
    }
    out.addAll(
      (ByteData(16)
            ..setUint64(0, a, Endian.little)
            ..setUint64(8, b, Endian.little))
          .buffer
          .asUint8List(),
    );
  }
  return base64.encode(out);
}
