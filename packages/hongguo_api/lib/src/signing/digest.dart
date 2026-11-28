import 'dart:typed_data';
import 'primitives.dart';
import 'tables.dart';

int digestVariant(List<int> queryHash, List<int> bodyHash, int ts) =>
    foldHash(foldHash(foldHash(0x20230928, queryHash), bodyHash), le32(ts)) &
    15;

List<int> digestTail(List<int> head) {
  var h = 0x20220420;
  for (var i = 0; i < 8; i++) {
    h =
        (i.isEven
            ? (h << 7) ^ head[i] ^ (h >>> 3) ^ h
            : ~((h << 11 | head[i]) ^ (h >>> 5) ^ h)) &
        0xffffffff;
  }
  final tail = le32(h);
  tail[0] &= 0xdb;
  tail[3] ^= 1;
  return tail;
}

/// Variant 5 only. Caller advances the request ticket within a bounded window
/// until this variant is selected; unsupported variants are never approximated.
Uint8List digest5(List<int> queryHash, List<int> bodyHash, int ts) {
  final input = [...queryHash, ...bodyHash, ...le32(ts)];
  final pad = bytes(
    f13V5Pad.map((b) {
      final n = (ts - 1) & 7;
      return ((b >> n) | (b << (8 - n))) & 255;
    }),
  );
  int w(int offset) => word(input, offset);
  final m = [
    w(36),
    w(32),
    word(pad, 0),
    w(24),
    w(40),
    w(28),
    word(pad, 4),
    w(44),
    w(0),
    w(4),
    w(8),
    0x1a0,
    w(48),
    w(16),
    w(20),
    w(12),
  ];
  final iv = f13V5IV.map((v) => ror32(v, ts + 2)).toList();
  var a = iv[0], b = iv[1], c = iv[2], d = iv[3];
  for (var i = 0; i < 64; i++) {
    final f = switch (i ~/ 16) {
      0 => d ^ (b & (c ^ d)),
      1 => c ^ (d & (b ^ c)),
      2 => b ^ c ^ d,
      _ => c ^ (b | ~d),
    };
    final x =
        (a + f + m[f13V5Order[i]] + ror32(f13V5K[i], ts + 3 + i ~/ 16)) &
        0xffffffff;
    final next = (b + rol32(x, f13V5Shift[i])) & 0xffffffff;
    a = d;
    d = c;
    c = b;
    b = next;
  }
  final state = [a, b, c, d];
  final head = [
    for (var i = 0; i < 4; i++)
      ...le32((iv[i] + state[i]) ^ ror32(f13V5Final[i], ts + 8)),
  ];
  return bytes([...head, ...digestTail(head)]);
}
