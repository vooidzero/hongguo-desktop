import 'dart:convert';
import 'dart:math';
import '../requests.dart';
import 'primitives.dart';
import 'digest.dart';
import 'medusa.dart';

class SignedRequest {
  SignedRequest(this.query, Map<String, String> headers)
    : headers = Map.unmodifiable(headers);
  final String query;
  final Map<String, String> headers;
  @override
  String toString() => 'SignedRequest(redacted)';
}

class RequestSigner {
  RequestSigner({DateTime Function()? clock}) : clock = clock ?? DateTime.now {
    final now = this.clock().millisecondsSinceEpoch;
    environment = SigningEnvironment(
      now,
      overrides: {
        'PID': 3000 + _random.nextInt(25000),
        'PPID': 500 + _random.nextInt(700),
      },
    );
  }
  final DateTime Function() clock;
  final Random _random = Random.secure();
  late final SigningEnvironment environment;

  SignedRequest sign(
    List<QueryPair> pairs, {
    List<int>? body,
    bool playback = false,
  }) {
    final now = clock().millisecondsSinceEpoch;
    final bh = body == null ? List.filled(16, 0) : md5Bytes(body);
    final deviceId = pairs.firstWhere((p) => p.$1 == 'device_id').$2;
    // One verified field-13 branch, bounded ticket search; never send an
    // unverified/zero signature if a suitable branch cannot be found.
    for (var offset = 0; offset < 1024; offset++) {
      final ticket = now + offset, ts = (playback ? now : ticket) ~/ 1000;
      final withTime = playback
          ? [
              for (final p in pairs)
                if (p.$1 != '_rticket') p else ('_rticket', '$ticket'),
              if (!pairs.any((p) => p.$1 == '_rticket'))
                ('_rticket', '$ticket'),
            ]
          : [...pairs, ('ts', '$ts'), ('_rticket', '$ticket')];
      final query = encodeQuery(withTime), qh = sm3(utf8.encode(query));
      if (digestVariant(qh, bh, ts) != 5) continue;
      final digest = digest5(qh, bh, ts);
      final headers = <String, String>{
        'x-khronos': '$ts',
        'x-helios': helios(ts, _random.nextInt(1 << 32)),
        'x-medusa': medusa(
          query,
          qh,
          digest,
          ts,
          deviceId,
          environment,
          messageRandom: _random.nextInt(1 << 31),
          keyRandom: _random.nextInt(1 << 31),
          packedRandom: _random.nextInt(1 << 31),
        ),
        if (!playback) ...{
          'Accept': 'application/json; charset=utf-8,application/x-protobuf',
          'x-xs-from-web': '0',
          'x-ss-req-ticket': '$ticket',
          'x-tt-request-tag': 't=0;n=0',
          'sdk-version': '2',
          'passport-sdk-version': '50561',
          'x-vc-bdturing-sdk-version': '3.7.2.cn',
          'x-ladon': base64.encode(be32(ts)),
          'x-argus': base64.encode(le32(ts)),
          'x-gorgon': gorgon(
            query,
            body,
            ts,
            _random.nextInt(65536),
            flags: medusaFlags(query),
          ),
          'x-tt-dt': '',
        },
        if (body != null) ...{
          'Content-Type': 'application/json; charset=utf-8',
          'x-ss-stub': toHex(bh).toUpperCase(),
        },
      };
      return SignedRequest(query, headers);
    }
    throw StateError('No verified signature branch in ticket window');
  }
}
