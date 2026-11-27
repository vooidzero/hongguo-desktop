// Protocol constants and envelope specification derived from openhongguo.
// See THIRD_PARTY_NOTICES.md and licenses/openhongguo.txt.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';

import 'device.dart';
import 'errors.dart';
import 'requests.dart';
import 'transport.dart';

Uint8List _hex(String value) => Uint8List.fromList([
  for (var i = 0; i < value.length; i += 2)
    int.parse(value.substring(i, i + 2), radix: 16),
]);

/// Wire envelope: magic + public seed + AES-CBC(SHA512(payload) + payload).
/// The seed below is a protocol constant, never a saved user credential.
Uint8List encodeRegistrationEnvelope(List<int> compressed) {
  final seed = _hex(
    '3176c9b6d71579d7e82179c9e7cbde787b54d541bad3b15f2e8fed92293fa25a',
  );
  final salt = _hex(
    '4dd4c2e6b83162090e52b3c7a6733ba41cb2462b829ab58a196b39db57177524f49baf7f08e8d68d26a72e37c1a95a2f1f05a51892aef2949732b62a38aadd58',
  );
  final keyIv = sha512.convert([...sha512.convert(seed).bytes, ...salt]).bytes;
  final plain = [...sha512.convert(compressed).bytes, ...compressed];
  final padding = 16 - plain.length % 16;
  final padded = Uint8List.fromList([
    ...plain,
    ...List.filled(padding, padding),
  ]);
  final cipher = CBCBlockCipher(AESEngine())
    ..init(
      true,
      ParametersWithIV(
        KeyParameter(Uint8List.fromList(keyIv.sublist(0, 16))),
        Uint8List.fromList(keyIv.sublist(16, 32)),
      ),
    );
  final encrypted = Uint8List(padded.length);
  for (var offset = 0; offset < padded.length; offset += 16) {
    cipher.processBlock(padded, offset, encrypted, offset);
  }
  return Uint8List.fromList([0x74, 0x63, 5, 16, 0, 0, ...seed, ...encrypted]);
}

Map<String, Object> registrationPayload(DeviceProfile p, DateTime now) {
  final milliseconds = now.millisecondsSinceEpoch;
  return {
    'magic_tag': 'ss_app_log',
    'header': {
      'display_name': '红果免费短剧',
      'update_version_code': 73932,
      'manifest_version_code': 73932,
      'app_version_minor': Protocol.version,
      'aid': 8662,
      'channel': Protocol.channel,
      'package': Protocol.packageName,
      'app_version': Protocol.version,
      'version_code': 73932,
      'os': 'Android',
      'os_version': '14',
      'os_api': 34,
      'device_model': '23127PN0CC',
      'device_brand': 'Xiaomi',
      'device_manufacturer': 'Xiaomi',
      'cpu_abi': 'arm64-v8a',
      'language': 'zh',
      'timezone': 8,
      'access': 'wifi',
      'region': 'CN',
      'tz_name': 'Asia/Shanghai',
      'tz_offset': 28800,
      'cdid': p.cdid,
      'openudid': p.openUdid,
      'clientudid': p.clientUdid,
      'ipv6_list': <Object>[],
      'sim_serial_number': <Object>[],
      'oaid': {
        'req_id': p.oaid,
        'hw_id_version_code': '0',
        'take_ms': '6',
        'is_track_limited': 'false',
        'query_times': '1',
        'id': p.oaid,
        'time': '${milliseconds - 200}',
      },
      'oaid_may_support': true,
      'req_id': p.requestId,
      'device_platform': 'android',
      'guest_mode': 0,
      'is_system_app': 0,
      'sdk_flavor': 'china',
      'device_id': '0',
      'install_id': '0',
    },
    '_gen_time': milliseconds,
  };
}

Uint8List registrationBody(DeviceProfile profile, DateTime now) {
  final compressed = Uint8List.fromList(
    gzip.encode(utf8.encode(jsonEncode(registrationPayload(profile, now)))),
  );
  // Match the registration gzip header's timestamp; payload compression may
  // differ between implementations without changing its meaning.
  ByteData.sublistView(
    compressed,
  ).setUint32(4, now.millisecondsSinceEpoch ~/ 1000, Endian.little);
  compressed[9] = 255;
  return encodeRegistrationEnvelope(compressed);
}

class AnonymousSession {
  AnonymousSession({
    required this.transport,
    required this.store,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  final ApiTransport transport;
  final ProfileStore store;
  final DateTime Function() clock;
  Future<DeviceProfile>? _pending;
  DeviceProfile? _profile;

  /// Coalesces concurrent callers into one registration; no automatic device churn.
  Future<DeviceProfile> ensureRegistered() {
    if (_profile != null) return Future.value(_profile);
    return _pending ??= _loadOrRegister().whenComplete(() => _pending = null);
  }

  Future<DeviceProfile> _loadOrRegister() async {
    final saved = await store.load();
    if (saved != null && saved.isRegistered) return _profile = saved;
    final profile = DeviceProfile.generate();
    final body = registrationBody(profile, clock());
    final response = await transport.send(
      'POST',
      Uri.https(Protocol.registerHost, '/service/2/device_register/', {
        'req_id': profile.requestId,
        'tt_data': 'a',
      }),
      body: body,
      headers: {
        'Accept': 'application/json',
        'User-Agent': Protocol.userAgent,
        'Content-Type': 'application/octet-stream;tt-data=a',
        'log-encode-type': 'gzip',
        'sdk-version': '2',
        'passport-sdk-version': '5051452',
        'x-vc-bdturing-sdk-version': '4.0.3.cn',
        'x-ss-dp': '8662',
        'X-SS-STUB': md5.convert(body).toString().toUpperCase(),
      },
    );
    final data = decodeResponse(response);
    final registered = profile.registered(
      '${data['device_id_str'] ?? ''}',
      '${data['install_id_str'] ?? ''}',
      response.cookies,
    );
    if (!registered.isRegistered) {
      throw const ApiException(ApiErrorKind.invalidResponse);
    }
    await store.save(registered);
    return _profile = registered;
  }
}
