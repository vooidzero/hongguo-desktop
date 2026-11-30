import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_api/src/signing/digest.dart';
import 'package:hongguo_api/src/signing/primitives.dart';
import 'package:test/test.dart';

class _Store implements ProfileStore {
  final profile = DeviceProfile.generate().registered(
    '7100000000000001',
    '7100000000000002',
    {'ttreq': 'synthetic'},
  );
  @override
  Future<DeviceProfile?> load() async => profile;
  @override
  Future<void> save(DeviceProfile p) async =>
      throw StateError('Unexpected registration');
}

class _Transport implements ApiTransport {
  int calls = 0;
  int status = 200;
  int? v5Status;
  bool emptyPlayback = false;
  String? lastQuery;
  List<int>? lastBody;
  Map<String, String>? lastHeaders;
  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    calls++;
    lastQuery = uri.query;
    lastBody = body;
    lastHeaders = headers;
    final timestamp = int.parse(headers['x-khronos']!);
    final bodyHash = body == null ? Uint8List(16) : md5Bytes(body);
    expect(digestVariant(sm3(utf8.encode(uri.query)), bodyHash, timestamp), 5);
    if (body != null) {
      expect(headers['x-ss-stub'], toHex(bodyHash).toUpperCase());
    }
    final g = headers['x-gorgon'];
    if (g != null) {
      final bytes = fromHex(g);
      expect(
        gorgon(
          uri.query,
          body,
          timestamp,
          bytes[2] | bytes[3] << 8,
          flags: [4, 5, 0, 0, 0, 0, 0, 0],
        ),
        g,
      );
    }
    final file = switch (uri.path) {
      Protocol.searchPath => 'search-response',
      Protocol.seriesPath => 'series-response',
      Protocol.playbackPath => 'clear-playback',
      Protocol.legacyPlaybackPath => 'clear-playback',
      _ => throw StateError('Unexpected endpoint'),
    };
    expect(method, uri.path == Protocol.searchPath ? 'GET' : 'POST');
    return ApiResponse(
      uri.path == Protocol.playbackPath ? v5Status ?? status : status,
      emptyPlayback
          ? Uint8List(0)
          : await File('test/fixtures/$file.json').readAsBytes(),
    );
  }
}

void main() {
  late _Transport transport;
  late HongguoClient client;
  setUp(() {
    transport = _Transport();
    client = HongguoClient(
      transport: transport,
      store: _Store(),
      clock: () => DateTime.fromMillisecondsSinceEpoch(1795440816123),
    );
  });
  test(
    'search sends exact signed query, preserves filter and offset',
    () async {
      final page = await client.search(
        '仙盆 空格',
        kind: DramaKind.liveAction,
        offset: 20,
      );
      expect(page.items.single.id, '7100000000000101');
      expect(transport.lastQuery, contains('%20'));
      final query = Uri.splitQueryString(transport.lastQuery!);
      expect(query['selected_items'], DramaKind.liveAction.filter);
      expect(query['offset'], '20');
      expect(transport.lastHeaders!['Cookie'], contains('ttreq=synthetic'));
      expect(transport.calls, 1);
    },
  );
  test(
    'detail keeps body bytes bound to signature and preserves episode flags',
    () async {
      final detail = await client.getSeries('7100000000000101');
      expect(detail.episodes.last.disabled, isTrue);
      expect(
        jsonDecode(utf8.decode(transport.lastBody!))['series_id'],
        '7100000000000101',
      );
    },
  );
  test(
    'V5 signs gzip bytes, keeps ticket slot, and has no added ts parameter',
    () async {
      expect(Protocol.playbackPath, '/novel/player/multi_video_model/v1/');
      final playback = await client.resolvePlayback('7100000000000201');
      expect(playback.streams.length, 2);
      expect(transport.calls, 1);
      expect(transport.lastHeaders!['Content-Encoding'], 'gzip');
      final query = Uri.splitQueryString(transport.lastQuery!);
      expect(query.containsKey('ts'), isFalse);
      expect(
        transport.lastQuery,
        startsWith('device_platform=android&os=android&ssmix=a&_rticket='),
      );
      expect(query['version_name'], '7.4.3.32');
      expect(
        jsonDecode(
          utf8.decode(gzip.decode(transport.lastBody!)),
        )['biz_param']['device_level'],
        1,
      );
    },
  );
  test(
    'rate limiting propagates without request loops or device replacement',
    () async {
      transport.status = 429;
      await expectLater(
        client.search('仙盆'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.rateLimited,
          ),
        ),
      );
      expect(transport.calls, 1);
    },
  );
  test(
    'invalid user input does not cause registration or network calls',
    () async {
      await expectLater(client.search(' '), throwsArgumentError);
      await expectLater(client.getSeries('invalid'), throwsArgumentError);
      await expectLater(client.resolvePlayback('invalid'), throwsArgumentError);
      expect(transport.calls, 0);
    },
  );
  test(
    'missing V5 route falls back once with legacy headers and JSON',
    () async {
      transport.v5Status = 404;
      final result = await client.resolvePlayback('7100000000000201');
      expect(result.streams.length, 2);
      expect(transport.calls, 2);
      expect(transport.lastHeaders!['x-medusa'], isNotEmpty);
      expect(transport.lastHeaders!.containsKey('Content-Encoding'), isFalse);
      expect(
        base64.decode(transport.lastHeaders!['x-argus']!).length,
        greaterThan(100),
      );
      expect(
        jsonDecode(utf8.decode(transport.lastBody!))['video_id'],
        '7100000000000201',
      );
    },
  );
  test(
    'empty playback responses stop after one compatibility attempt',
    () async {
      transport.emptyPlayback = true;
      await expectLater(
        client.resolvePlayback('7100000000000201'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.emptyResponse,
          ),
        ),
      );
      expect(transport.calls, 2);
    },
  );
  test(
    'playback authentication, limits and server failures never fall back',
    () async {
      for (final status in [401, 403, 429, 500]) {
        transport.status = status;
        final before = transport.calls;
        await expectLater(
          client.resolvePlayback('7100000000000201'),
          throwsA(isA<ApiException>()),
        );
        expect(transport.calls - before, 1);
      }
    },
  );
}
