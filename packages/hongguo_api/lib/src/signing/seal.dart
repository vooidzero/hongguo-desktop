import 'dart:convert';
import 'dart:typed_data';
import 'primitives.dart';
import 'tables.dart';

final magic = fromHex('2d4b4fca49750d433fb5ae2c226dcc56');
final signKey = fromHex(
  'b23c2a470a20d105dc3f8c4438f8272ed46d6c89ffdcdedd5108698d26e9489d',
);

Uint8List scramble(List<int> data, List<int> key) {
  final n = data.length, out = Uint8List(data.length);
  for (var i = 0; i < n; i++) {
    final at = (i * 4) & 28, a = key[at], b = key[at + 1];
    var v = ((((data[i] << 4) | (data[i] >> 4)) & 255) + a) & 255;
    v = (~v ^ b) & 255;
    v = ((v << 3) | (v >> 5)) & 255;
    v = ((v + b) & 255) ^ a;
    out[n - i - 1] = ~v;
  }
  final last = out[n - 1] ^ out[n - 2], first = out[0];
  out[0] = ~last + first;
  out[1] = (out[0] ^ out[n - 1] ^ 254) + out[1];
  final shifted = ((out[1] << 3) | (out[1] >> 5)) & 255;
  out[2] += ((last - first) & 255) ^ (shifted ^ 2);
  for (var i = 0; i < n - 4; i++) {
    final shift = ((out[i + 2] << 3) | (out[i + 2] >> 5)) & 255;
    out[i + 3] = ~(shift ^ out[i + 1] ^ ((i + 3) & 255)) + out[i + 3];
  }
  out[n - 1] ^= out[n - 2];
  final sum = out.skip(1).fold(0, (int a, int b) => a + b);
  out[0] = (out[0] ^ out[1]) + sum;
  return out;
}

class _WireCipher {
  _WireCipher(List<int> key, int timestamp) {
    final slot = timestamp & 3;
    box = fromHex(playbackSboxHex).sublist(slot * 256, (slot + 1) * 256);
    permutation = const [
      [2, 0, 3, 1],
      [1, 3, 2, 0],
      [3, 2, 1, 0],
      [2, 3, 1, 0],
    ][slot];
    order = const [
      [0, 9, 14, 15, 4, 13, 2, 7, 8, 1, 6, 3, 12, 5, 10, 11],
      [0, 9, 14, 11, 4, 13, 2, 3, 8, 1, 6, 15, 12, 5, 10, 7],
      [0, 9, 14, 3, 4, 13, 2, 15, 8, 1, 6, 11, 12, 5, 10, 7],
      [0, 9, 14, 15, 4, 13, 2, 3, 8, 1, 6, 11, 12, 5, 10, 7],
    ][slot];
    final initial = const [
      0xbbb5de72,
      0xd4638d5b,
      0x92a5f73b,
      0x89f8a1c9,
    ][slot];
    final expanded = Uint8List(48), initBytes = le32(initial);
    for (var i = 0; i < 16; i++) {
      expanded[i] = initBytes[i % 4] ^ key[i];
    }
    var rounds = 8;
    for (var i = 4; i < 12; i++) {
      final at = 4 * (i - 1);
      var a = expanded[at],
          b = expanded[at + 1],
          c = expanded[at + 2],
          d = expanded[at + 3];
      if ((i & 3) == 0) {
        final t = ((initial >> (rounds & 24)) ^ box[b]) & 255;
        b = box[c];
        c = box[d];
        d = box[a];
        a = t;
      }
      rounds += 2;
      expanded[at + 4] = a ^ expanded[at - 12];
      expanded[at + 5] = b ^ expanded[at - 11];
      expanded[at + 6] = c ^ expanded[at - 10];
      expanded[at + 7] = d ^ expanded[at - 9];
    }
    keys = List.generate(12, (i) => expanded.sublist(i * 4, i * 4 + 4));
  }
  late final List<int> box, permutation, order;
  late final List<List<int>> keys;
  Uint8List block(List<int> input) {
    var state = List.generate(4, (i) => bytes(input.sublist(i * 4, i * 4 + 4)));
    void add(int offset) {
      for (var i = 0; i < 4; i++) {
        for (var j = 0; j < 4; j++) {
          state[i][j] ^= keys[offset + i][permutation[j]];
        }
      }
    }

    add(0);
    for (var round = 1; round < 3; round++) {
      final substituted = state
          .map((row) => bytes(row.map((v) => box[v])))
          .toList();
      state = List.generate(4, (i) => substituted[permutation[i]]);
      final flat = state.expand((row) => row).toList();
      state = List.generate(
        4,
        (i) => bytes(List.generate(4, (j) => flat[order[i * 4 + j]])),
      );
      if (round == 1) {
        state = state
            .map((row) => bytes(permutation.map((j) => row[j])))
            .toList();
        int xt(int v) => ((v << 1) ^ ((v & 128) != 0 ? 0x1b : 0)) & 255;
        for (var i = 0; i < 4; i++) {
          final t = state[0][i] ^ state[1][i] ^ state[2][i] ^ state[3][i],
              u = state[0][i];
          state[0][i] ^= t ^ xt(state[0][i] ^ state[1][i]);
          state[1][i] ^= t ^ xt(state[1][i] ^ state[2][i]);
          state[2][i] ^= t ^ xt(state[2][i] ^ state[3][i]);
          state[3][i] ^= t ^ xt(state[3][i] ^ u);
        }
      }
      add(round * 4);
    }
    return bytes([
      for (var i = 0; i < 4; i++)
        for (var j = 0; j < 4; j++) state[i][j] ^ keys[4 + i][j],
    ]);
  }
}

List<int> encryptWire(
  List<int> data,
  List<int> key,
  List<int> iv,
  int timestamp,
) {
  final cipher = _WireCipher(key, timestamp);
  const wire = [6, 5, 3, 4, 2, 7, 1, 0], compact = [1, 7, 3, 6, 2, 0, 4, 5];
  final plain = Uint8List(32);
  for (var i = 0; i < 31; i++) {
    for (var j = 0; j < 8; j++) {
      final at = i * 8 + j;
      if (at < data.length) {
        plain[i] |= ((data[at] >> wire[j]) & 1) << compact[j];
      }
    }
  }
  plain[31] = 1;
  final first = cipher.block(List.generate(16, (i) => plain[i] ^ iv[i]));
  final bits = [
    ...first,
    ...cipher.block(List.generate(16, (i) => plain[i + 16] ^ first[i])),
  ];
  final out = bytes(data);
  for (var i = 0; i < 31; i++) {
    for (var j = 0; j < 8; j++) {
      final at = i * 8 + j;
      if (at < out.length) {
        out[at] =
            (out[at] & ~(1 << wire[j])) |
            (((bits[i] >> compact[j]) & 1) << wire[j]);
      }
    }
  }
  return [bits[31], ...out];
}

String sealMedusa(
  List<int> message,
  List<int> queryHash,
  List<int> digest,
  int ts,
  int keyRandom,
  int packedRandom,
  List<int> flags,
) {
  final hash = sm3([...signKey, ...le32(keyRandom), ...signKey]);
  final d1 = (keyRandom >> 16) & 255;
  final seed = le32(~(((d1 << 11) | (keyRandom >> 24)) ^ (d1 >> 5) ^ d1));
  final reversed = [...flags, ...scramble(message, hash)].reversed.toList();
  final transformed = List.generate(
    reversed.length,
    (i) => reversed[i] ^ seed[(~i) & 3],
  );
  final check =
      0x18000001 | ((queryHash[0] & 63) << 14) | ((digest[0] & 63) << 8);
  final packed = [
    0xca,
    ...le32(packedRandom),
    ...le32(check),
    ...transformed,
    (keyRandom >> 16) & 255,
    (keyRandom >> 24) & 255,
  ];
  final encrypted = encryptWire(
    packed,
    md5Bytes(signKey.sublist(0, 16)),
    md5Bytes(signKey.sublist(16)),
    ts,
  );
  final prefix = [...le32(5), ...magic];
  return base64.encode([
    for (var i = 0; i < prefix.length; i++)
      prefix[i] ^ ((ts >> ((i & 3) * 8)) & 255),
    keyRandom & 255,
    (keyRandom >> 8) & 255,
    0,
    1,
    ...encrypted,
  ]);
}
