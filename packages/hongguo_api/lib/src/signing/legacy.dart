import 'dart:convert';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';
import 'primitives.dart';

List<int> _uint(int tag, int value) => [...varint(tag << 3), ...varint(value)];
List<int> _blob(int tag, List<int> b) => [
  ...varint((tag << 3) | 2),
  ...varint(b.length),
  ...b,
];
List<int> _string(int tag, String s) => _blob(tag, utf8.encode(s));
Uint8List _pad(List<int> b) {
  final n = 16 - b.length % 16;
  return bytes([...b, ...List.filled(n, n)]);
}

/// Legacy Argus 551 envelope, independently implemented with standard
/// AES-CBC plus the protocol's 72-round Simon transform.
String argus(String query, List<int>? body, int ts, int nonce) {
  final q = Uri.splitQueryString(query), aid = q['aid'] ?? '1967';
  final bodyHash = sm3(
    body == null || body.isEmpty ? Uint8List(16) : md5Bytes(body),
  );
  final queryHash = sm3(query.isEmpty ? Uint8List(16) : utf8.encode(query));
  final bean = [
    ..._uint(1, 1077940818),
    ..._uint(2, 2),
    ..._uint(3, nonce),
    ..._string(4, aid),
    ..._string(5, q['device_id'] ?? ''),
    ..._string(6, '1611921764'),
    ..._string(7, q['version_name'] ?? ''),
    ..._string(8, 'v04.04.05-ov-android'),
    ..._uint(9, 134744640),
    ..._blob(10, Uint8List(8)),
    ..._uint(11, 0),
    ..._uint(12, (ts << 1) & 0xffffffff),
    ..._blob(13, bodyHash.sublist(0, 6)),
    ..._blob(14, queryHash.sublist(0, 6)),
    ..._blob(15, [
      ..._uint(1, 1),
      ..._uint(2, 1),
      ..._uint(3, 1),
      ..._uint(7, 0xc792eccc),
    ]),
    ..._string(16, q['iid'] ?? ''),
    ..._string(20, 'none'),
    ..._uint(21, 738),
    ..._blob(23, [
      ..._string(1, 'NX551J'),
      ..._uint(2, 8196),
      ..._uint(4, 0x80e0d800),
    ]),
    ..._uint(25, 2),
  ];
  final source = ByteData.sublistView(
    fromHex('fc78e0a9657a0c748ce51559903ccf03510e51d3cff232d71343e88a321c5304'),
  );
  final keys = List<int>.filled(72, 0);
  for (var i = 0; i < 4; i++) {
    keys[i] = source.getUint64(i * 8, Endian.little);
  }
  for (var i = 4; i < 72; i++) {
    var x = ror64(keys[i - 1], 3) ^ keys[i - 3];
    x ^= ror64(x, 1);
    keys[i] =
        ~keys[i - 4] ^ x ^ ((0x3dc94c3a046d678b >>> ((i - 4) % 62)) & 1) ^ 3;
  }
  final plain = _pad(bean), view = ByteData.sublistView(plain);
  for (var at = 0; at < plain.length; at += 16) {
    var a = view.getUint64(at, Endian.little),
        b = view.getUint64(at + 8, Endian.little);
    for (final key in keys) {
      final next = a ^ (ror64(b, 63) & ror64(b, 56)) ^ ror64(b, 62) ^ key;
      a = b;
      b = next;
    }
    view.setUint64(at, a, Endian.little);
    view.setUint64(at + 8, b, Endian.little);
  }
  final mask = fromHex('f2f7fcfff2f7fcff');
  final frame = bytes([...mask, ...plain, ...fromHex('eafb2cfe8568519154')]);
  for (var i = mask.length; i < frame.length; i++) {
    frame[i] ^= mask[i % mask.length];
  }
  final padded = _pad([...frame.reversed, 0x61, 0x6f]);
  final cipher = CBCBlockCipher(AESEngine())
    ..init(
      true,
      ParametersWithIV(
        KeyParameter(fromHex('d31e3718288a1027baab59f146a09a9c')),
        fromHex('ea180a0336ed352fcd24e4d50018ae54'),
      ),
    );
  final encrypted = Uint8List(padded.length);
  for (var i = 0; i < padded.length; i += 16) {
    cipher.processBlock(padded, i, encrypted, i);
  }
  return base64.encode([0xf2, 0x81, ...encrypted]);
}
