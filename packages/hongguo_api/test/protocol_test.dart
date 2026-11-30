import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:hongguo_api/hongguo_api.dart';
import 'package:test/test.dart';

List<int> fixture(String name) =>
    File('test/fixtures/$name.json').readAsBytesSync();
List<int> encoded(Object value) => utf8.encode(jsonEncode(value));
Map<String, dynamic> document(String name) =>
    jsonDecode(utf8.decode(fixture(name))) as Map<String, dynamic>;
Matcher errorKind(ApiErrorKind kind) =>
    isA<ApiException>().having((e) => e.kind, 'kind', kind);

class MemoryStore implements ProfileStore {
  DeviceProfile? value;
  int saves = 0;
  @override
  Future<DeviceProfile?> load() async => value;
  @override
  Future<void> save(DeviceProfile profile) async {
    saves++;
    value = profile;
  }
}

class FakeTransport implements ApiTransport {
  int calls = 0;
  int status = 200;
  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    calls++;
    expect(method, 'POST');
    expect(uri.host, Protocol.registerHost);
    expect(body!.take(6), [0x74, 0x63, 5, 16, 0, 0]);
    expect(headers['X-SS-STUB'], matches(r'^[A-F0-9]{32}$'));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    return ApiResponse(
      status,
      Uint8List.fromList(fixture('register-response')),
      cookies: {'ttreq': 'synthetic-ticket'},
    );
  }
}

void main() {
  group('anonymous registration', () {
    test('envelope matches independently computed .NET AES/SHA512 vector', () {
      // Input bytes 00 01 02 03. Cross-checked with .NET SHA512 and AES-CBC/PKCS7.
      final hex = encodeRegistrationEnvelope([
        0,
        1,
        2,
        3,
      ]).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(
        hex,
        '7463051000003176c9b6d71579d7e82179c9e7cbde787b54d541bad3b15f2e8fed92293fa25a8f6c3c7ac996ae3ea83990780a566b92b573e2329f9026a628fb8cf13b9a81f0c277753746dfbadc6622af5a8b6e067324c5c482560ce0b0dcc0d4890b444a71ebd46d05132ba1cfc1b8d89f1e72fd89',
      );
    });
    test(
      'generates independent UUIDv4 identities without machine identifiers',
      () {
        final first = DeviceProfile.generate();
        final second = DeviceProfile.generate();
        expect(
          first.cdid,
          matches(
            r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          ),
        );
        expect(first.openUdid, matches(r'^[0-9a-f]{16}$'));
        expect(first.cdid, isNot(second.cdid));
        expect(first.isRegistered, isFalse);
        expect(first.toString(), isNot(contains(first.cdid)));
      },
    );
    test(
      'concurrent registration is coalesced and saved session is reused',
      () async {
        final transport = FakeTransport();
        final store = MemoryStore();
        final session = AnonymousSession(transport: transport, store: store);
        final profiles = await Future.wait(
          List.generate(8, (_) => session.ensureRegistered()),
        );
        expect(transport.calls, 1);
        expect(store.saves, 1);
        expect(profiles.every((p) => identical(p, profiles.first)), isTrue);
        await AnonymousSession(
          transport: transport,
          store: store,
        ).ensureRegistered();
        expect(transport.calls, 1);
      },
    );
    test(
      'failure does not save invalid state or poison subsequent retry',
      () async {
        final transport = FakeTransport()..status = 429;
        final store = MemoryStore();
        final session = AnonymousSession(transport: transport, store: store);
        await expectLater(
          session.ensureRegistered(),
          throwsA(errorKind(ApiErrorKind.rateLimited)),
        );
        expect(store.saves, 0);
        transport.status = 200;
        expect((await session.ensureRegistered()).isRegistered, isTrue);
        expect(transport.calls, 2);
      },
    );
    test(
      'file store survives recreation and replacement without printing secrets',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'hongguo-profile-test-',
        );
        addTearDown(() => dir.delete(recursive: true));
        final file = File('${dir.path}/profile.json');
        final store = FileProfileStore(file);
        expect(await store.load(), isNull);
        final profile = DeviceProfile.generate().registered(
          '7100000000000001',
          '7100000000000002',
          {'ttreq': 'secret'},
        );
        await store.save(profile);
        await store.save(profile);
        expect(
          (await FileProfileStore(file).load())!.deviceId,
          profile.deviceId,
        );
        await file.writeAsString('{secret');
        await expectLater(
          store.load(),
          throwsA(
            isA<FormatException>().having(
              (e) => e.toString(),
              'sanitized',
              isNot(contains('secret')),
            ),
          ),
        );
      },
    );
  });

  group('request contracts', () {
    final profile = DeviceProfile.generate().registered('100', '200', {});
    test('comic default and live-action filter persist across pages', () {
      expect(
        Map.fromEntries(
          searchQuery(profile, '仙盆').map((p) => MapEntry(p.$1, p.$2)),
        )['selected_items'],
        DramaKind.comic.filter,
      );
      final next = searchQuery(
        profile,
        '仙盆',
        kind: DramaKind.liveAction,
        offset: 20,
      );
      expect(next, contains(('selected_items', DramaKind.liveAction.filter)));
      expect(next, contains(('offset', '20')));
      expect(() => searchQuery(profile, '  '), throwsArgumentError);
      expect(() => searchQuery(profile, 'a', offset: -1), throwsArgumentError);
    });
    test(
      'encoding preserves ordered fields and encodes spaces as percent20',
      () {
        expect(
          encodeQuery([('z', '中文 空格'), ('a', "!*'()")]),
          'z=%E4%B8%AD%E6%96%87%20%E7%A9%BA%E6%A0%BC&a=!*\'()',
        );
      },
    );
    test('playback asks for all definitions with compatible device level', () {
      final body = jsonDecode(utf8.decode(gzip.decode(playbackBody('123'))));
      expect(body['biz_param']['device_level'], 1);
      expect(body['biz_param']['need_all_video_definition'], isTrue);
      expect(body['mixed_video_id_map']['1004'], ['123']);
    });
  });

  group('response models', () {
    test('search returns only series cards and removes duplicates', () {
      final data = document('search-response');
      final tab = data['search_tabs'][0];
      tab['data'][0]['video_data'][0]['video_detail']['series_cover'] =
          'https://media.invalid/cover.jpg';
      tab['data'].add(tab['data'][0]);
      tab['data'].add({
        'video_data': [
          {'title': 'Not a series'},
        ],
      });
      final page = parseSearch(encoded(data));
      expect(page.items.single.id, '7100000000000101');
      expect(page.items.single.episodeCount, 2);
      expect(
        page.items.single.coverUrl.toString(),
        'https://media.invalid/cover.jpg',
      );
      expect(page.hasMore, isFalse);
    });
    test(
      'empty results are valid but a missing tab and cursor loop are errors',
      () {
        final data = document('search-response');
        data['search_tabs'][0]['data'] = [];
        expect(parseSearch(encoded(data)).items, isEmpty);
        data['search_tabs'][0]['has_more'] = true;
        data['search_tabs'][0]['next_offset'] = 20;
        expect(parseSearch(encoded(data)).nextOffset, 20);
        expect(
          () => parseSearch(encoded(data), currentOffset: 20),
          throwsA(errorKind(ApiErrorKind.invalidResponse)),
        );
        expect(
          () => parseSearch(encoded({'code': 0})),
          throwsA(errorKind(ApiErrorKind.invalidResponse)),
        );
      },
    );
    test(
      'detail preserves 64-bit ids, explicit disabled state and info labels',
      () {
        final detail = parseSeries(fixture('series-response'));
        expect(detail.summary.id, '7100000000000101');
        expect(detail.episodes.map((e) => e.number), [1, 2]);
        expect(detail.episodes.last.disabled, isTrue);
        expect(detail.infoLabels, ['第1季', '古装']);
      },
    );
    test(
      'zero-based episodes are normalized and repeated synopsis titles replaced',
      () {
        final data = document('series-response');
        final rows = data['data']['video_data']['video_list'];
        for (var i = 0; i < rows.length; i++) {
          rows[i]['vid_index'] = i;
          rows[i]['title'] = 'Repeated description';
        }
        final detail = parseSeries(encoded(data));
        expect(detail.episodes.map((e) => e.title), ['第1集', '第2集']);
      },
    );
    test(
      'clear streams are sorted highest first and retain backup and expiry',
      () {
        final playback = parsePlayback(fixture('clear-playback'), '123');
        expect(playback.highestClearStream!.definition, '1080p');
        expect(playback.streams.last.backupUrl!.path, '/clear-360-backup.mp4');
        expect(playback.expiresAt!.year, 2030);
      },
    );
    test(
      'encrypted streams must not be selected as clear playable streams',
      () {
        final playback = parsePlayback(fixture('drm-playback'), '123');
        expect(playback.streams.single.protected, isTrue);
        expect(playback.highestClearStream, isNull);
        expect(playback.streams.single.encryption, 'cenc-aes-ctr');
      },
    );
    test('DASH keeps separate audio and rendition metadata', () {
      final playback = parsePlayback(fixture('dynamic-playback'), '123');
      expect(playback.streams.first.definition, '1080p');
      expect(playback.streams.every((s) => s.dash), isTrue);
      expect(playback.audioUrl!.path, '/movie-audio.mp4');
    });
    test(
      'V5 grouping and base64 URLs are parsed for the requested episode only',
      () {
        final model = jsonDecode(
          document('clear-playback')['data']['video_model'],
        );
        model['video_list'][0]['main_url'] = base64.encode(
          utf8.encode('https://media.invalid/encoded.mp4'),
        );
        final data = {
          'code': 0,
          'data': {
            '1004': {
              '123': {'video_model': model},
            },
          },
        };
        expect(
          parsePlayback(encoded(data), '123').streams.last.url.path,
          '/encoded.mp4',
        );
        expect(
          () => parsePlayback(encoded(data), '456'),
          throwsA(errorKind(ApiErrorKind.invalidResponse)),
        );
      },
    );
    test('bytevc2 remains visible but is not selected as compatible', () {
      final data = document('clear-playback');
      final model = jsonDecode(data['data']['video_model']);
      model['video_list'][1]['video_meta']['codec_type'] = 'bytevc2';
      data['data']['video_model'] = model;
      expect(
        parsePlayback(encoded(data), '123').highestClearStream!.definition,
        '360p',
      );
    });
    test('errors do not expose response payload, URL or cookies', () {
      expect(
        () => decodeResponse(ApiResponse(403, Uint8List(0))),
        throwsA(errorKind(ApiErrorKind.authenticationRequired)),
      );
      expect(
        () => decodeResponse(ApiResponse(200, Uint8List(0))),
        throwsA(errorKind(ApiErrorKind.emptyResponse)),
      );
      expect(
        () => parseSearch(utf8.encode('secret URL cookie')),
        throwsA(errorKind(ApiErrorKind.invalidResponse)),
      );
      expect(
        () => parseSearch(encoded({'code': 7, 'message': 'secret'})),
        throwsA(
          isA<ApiException>().having(
            (e) => e.toString(),
            'sanitized',
            isNot(contains('secret')),
          ),
        ),
      );
    });
  });

  group('HTTP transport on loopback', () {
    test('decodes gzip and retains only guest cookies', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.headers.set('content-encoding', 'gzip');
        request.response.cookies.add(Cookie('ttreq', 'guest'));
        request.response.cookies.add(Cookie('irrelevant', 'discard'));
        request.response.add(gzip.encode(encoded({'code': 0})));
        await request.response.close();
      });
      final client = HttpApiTransport();
      addTearDown(client.close);
      final response = await client.send(
        'GET',
        Uri.parse('http://127.0.0.1:${server.port}'),
      );
      expect(decodeResponse(response)['code'], 0);
      expect(response.cookies, {'ttreq': 'guest'});
    });
    test('enforces a total timeout and response size limit', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        if (request.uri.path == '/slow') return;
        request.response.add(List.filled(200, 65));
        await request.response.close();
      });
      final client = HttpApiTransport(
        timeout: const Duration(milliseconds: 100),
        maxBytes: 100,
      );
      addTearDown(client.close);
      await expectLater(
        client.send('GET', Uri.parse('http://127.0.0.1:${server.port}/slow')),
        throwsA(errorKind(ApiErrorKind.timeout)),
      );
      await expectLater(
        client.send('GET', Uri.parse('http://127.0.0.1:${server.port}/large')),
        throwsA(errorKind(ApiErrorKind.invalidResponse)),
      );
    });
  });
}
