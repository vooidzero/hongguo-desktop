import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'primitives.dart';
import 'seal.dart';

/// Stable process metadata; the supplied clock makes vector tests deterministic.
class SigningEnvironment {
  SigningEnvironment(
    int launchMillis, {
    Map<String, dynamic> overrides = const {},
  }) : values = {
         'PID': 4321,
         'PPID': 1234,
         'LaunchMillis': launchMillis,
         'Clock18': 766353820,
         'Clock19': 16,
         'Clock20': -1072050540,
         'Channel': 'xiaomi_8662_64',
         'UnH': 2398682137,
         'Sts': 27,
         'Fkd': 1963693275,
         'Pd': 1442983616,
         'Lp': '2|520830913092|521433182354|2078052786776|1081701896',
         'Fl': '0|0|2523408538|2586339478|997724116|0|0|0|0|606600138',
         'Status': 369,
         ...overrides,
       };
  final Map<String, dynamic> values;
  int counter = 20;
  int n(String key) => values[key] as int;
  String s(String key) => values[key] as String;
}

List<int> _deviceBlock(
  String deviceId,
  Map<String, String> query,
  SigningEnvironment env,
  int now,
) {
  const unset = '!notset!', noPermission = '!noperm!';
  final hash = sha256
      .convert(utf8.encode('medusa-device\u0000$deviceId'))
      .bytes;
  int pick(int i, int n) => word(hash, i * 4) % n;
  final storage = f32(
    f32([106.83, 108.57, 229.36, 233.91, 487.62][pick(0, 5)]) +
        f32(pick(1, 400) / 1000),
  );
  final memory = f32(
    f32([5.37, 7.42, 11.18, 15.07][pick(2, 4)]) + f32(pick(3, 90) / 1000),
  );
  final free = f32(storage * f32(0.25 + f32(pick(5, 500) / 1000)));
  final memoryFree = f32(f32(0.35) + f32(pick(6, 900) / 1000));
  final install = 1795440816000 - 86400000 - pick(4, 20 * 86400000);
  String q(String key) => query[key]?.isNotEmpty == true ? query[key]! : unset;
  return [
    ...pi(1, 1),
    ...ps(3, '8662'),
    ...ps(4, deviceId),
    ...ps(5, unset),
    ...ps(6, noPermission),
    ...pi(7, -888888),
    ...pi(8, -888888),
    ...pi(9, 2),
    ...pi(10, -888888),
    ...ps(11, unset),
    ...ps(12, 'Asia/Shanghai,8'),
    ...ps(13, 'zh_CN'),
    ...pi(14, 8),
    ...pf(16, storage),
    ...pf(17, free),
    ...pf(18, memory),
    ...pf(19, memoryFree),
    ...pf(20, f32(storage * 2)),
    ...pf(21, f32(free * 2)),
    ...ps(22, q('os_version')),
    ...pi(23, 60),
    ...pi(24, 10),
    ...pi(25, install),
    ...pi(26, env.n('LaunchMillis') + 540),
    ...pi(27, install),
    ...pi(28, now),
    ...pi(29, 1),
    ...ps(30, q('device_type')),
    ...ps(31, q('device_brand')),
    ...ps(32, unset),
    ...ps(33, unset),
    ...ps(34, unset),
    ...ps(35, q('device_brand')),
    ...ps(36, unset),
    ...pi(38, 3),
    ...pi(40, env.n('LaunchMillis')),
  ];
}

List<int> _emulatorBlock(String deviceId, SigningEnvironment env) {
  final out = [...pi(1, 1), ...ps(3, '8662'), ...ps(4, deviceId)];
  for (var tag = 5; tag <= 40; tag++) {
    if ([
      5,
      6,
      11,
      12,
      13,
      15,
      22,
      30,
      31,
      32,
      33,
      34,
      35,
      36,
      37,
    ].contains(tag)) {
      out.addAll(ps(tag, '!notset!'));
    } else if ([7, 8, 9, 10, 14, 23, 24, 25, 27, 29, 38].contains(tag)) {
      out.addAll(pi(tag, -999999));
    } else if (tag >= 16 && tag <= 21) {
      out.addAll(pf(tag, -999999));
    } else if ([26, 28, 40].contains(tag)) {
      out.addAll(pi(tag, env.n('LaunchMillis')));
    }
  }
  return out;
}

// 2026-12-03: upstream issue #27 reports empty playback responses with the
// old device flags 04 05. Keep Medusa's message/envelope and Gorgon in sync.
// https://github.com/beilunyang/openhongguo/issues/27
List<int> medusaFlags(String query) =>
    Uri.splitQueryString(query)['device_type']?.isNotEmpty == true
    ? [0, 0, 0, 0, 0, 0, 0, 0]
    : [8, 0, 0, 0, 0, 0, 0, 0];

String medusa(
  String query,
  List<int> queryHash,
  List<int> digest,
  int ts,
  String deviceId,
  SigningEnvironment env, {
  required int messageRandom,
  required int keyRandom,
  required int packedRandom,
}) {
  final q = Uri.splitQueryString(query),
      device = q['device_type']?.isNotEmpty == true;
  final flags = medusaFlags(query), launch = env.n('LaunchMillis');
  final counters = [
    ...pi(1, device ? ++env.counter : 694367),
    ...pi(2, device ? 5 : 694367),
    ...pi(3, 694367),
    ...pi(5, 694367),
  ];
  final environment = [
    if (device) ...pi(1, max(1, ts - launch ~/ 1000)),
    ...ps(6, 'v04.10.03.04-bugfix'),
    ...pi(7, env.n('PID')),
    ...ps(8, env.s('Channel')),
    ...pb(
      12,
      device
          ? _deviceBlock(deviceId, q, env, ts * 1000 + messageRandom % 1000)
          : _emulatorBlock(deviceId, env),
    ),
    ...varint((13 << 3) | 2),
    0,
    ...ps(14, device ? (q['version_name'] ?? '!notset!') : '!notset!'),
    ...pi(15, env.n('PPID')),
    ...pi(18, ts + env.n('Clock18')),
    ...pi(19, ts + env.n('Clock19')),
    ...pi(20, ts + env.n('Clock20')),
  ];
  final metadata = jsonEncode({
    'cmr': 16777216,
    'cmr2': 16777216,
    'un_h': env.n('UnH'),
    'vpn': 0,
    'sts': env.n('Sts'),
    'kd': 0,
    'fkd': env.n('Fkd'),
    'pd': env.n('Pd'),
    'lp': env.s('Lp'),
    'fl': env.s('Fl'),
    'dyn': '',
    'do': 0,
    'tk': true,
  });
  final message = [
    ...pb(1, magic),
    ...pi(2, 5),
    ...pi(3, messageRandom),
    ...ps(4, '8662'),
    ...ps(5, deviceId),
    ...ps(6, '646637794'),
    if (device) ...ps(7, q['version_name'] ?? ''),
    ...ps(8, 'v04.10.03-ml-android'),
    ...pi(9, 0x040a0300),
    ...pb(10, flags),
    ...pi(12, ts),
    ...pb(13, digest),
    ...pb(14, queryHash.sublist(0, 6)),
    ...pb(15, counters),
    ...pi(17, ts),
    ...ps(20, 'none'),
    ...pi(21, env.n('Status')),
    ...pb(23, environment),
    ...ps(24, metadata),
  ];
  return sealMedusa(
    message,
    queryHash,
    digest,
    ts,
    keyRandom,
    packedRandom,
    flags,
  );
}
