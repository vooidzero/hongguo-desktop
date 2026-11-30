import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:test/test.dart';

// Public upstream spade_test.go reference vector, not a user's credential.
const wrapped = 'nLwSxG6JI85zhT//c7AK4HauO+lzrg7TdZwO0XWrP+J0pDypqQ==';
Map<String, dynamic> fixture() =>
    jsonDecode(File('test/fixtures/drm-playback.json').readAsStringSync());

void main() {
  test('synthetic app_v1, app_v2 and web_v2 match upstream Go derivation', () {
    // Independently wrapped locally, cross-checked with upstream Derive.
    for (final material in [
      'mbwT+lu9EvRZvRL2X7oR9EG5DvZfpibfXaYm3VuhJd+lo+0vPj4ROH8=',
      'mc5h2HX5ar0otS63LrItsC1P0O9Oh3GFcYWPh4+CjICMSHBZSEhnTgo=',
      'mc5h2HX5ar0otS63LrItsC1P0O9Oh3GFcYWPh4+CjICMSHBPXVpnTgo=',
    ]) {
      final key = deriveContentKey(material);
      expect(key.hex, '00112233445566778899aabbccddeeff');
      expect(key.version, '1');
    }
  });
  test(
    'clear MP4 works while unsupported codecs and containers are rejected',
    () {
      VideoStream stream({
        String codec = 'h264',
        bool hls = false,
        bool dash = false,
      }) => VideoStream(
        url: Uri.parse('https://media.invalid/clear.mp4'),
        backupUrl: null,
        definition: '1080p',
        codec: codec,
        width: 1920,
        height: 1080,
        bitrate: 1000000,
        protected: false,
        dash: dash,
        hls: hls,
        encryption: '',
      );
      expect(prepareMedia(stream()).key, isNull);
      for (final item in [
        stream(codec: 'bytevc2'),
        stream(hls: true),
        stream(dash: true),
      ]) {
        expect(() => prepareMedia(item), throwsA(isA<MediaException>()));
      }
    },
  );
  test('public upstream key vector matches and diagnostics redact it', () {
    final key = deriveContentKey(wrapped);
    expect(key.hex, '1be760855c48a8c86000eeb8c5bb1010');
    expect(key.version, '1');
    expect(key.toString(), 'ContentKey(redacted)');
  });
  test('malformed key inputs only produce sanitized domain errors', () {
    final random = Random(42);
    final inputs = [
      '',
      'not base64 !!',
      'AAAA',
      'MTIzNDU2Nzg5MDEyMzQ1Ng==',
      'x' * 4097,
      for (var size = 0; size < 128; size++)
        base64.encode(List.generate(size, (_) => random.nextInt(256))),
    ];
    for (final input in inputs) {
      expect(
        () => deriveContentKey(input),
        throwsA(
          isA<MediaException>().having(
            (e) => e.reason,
            'reason',
            MediaFailure.invalidKey,
          ),
        ),
      );
    }
  });
  test(
    'per-rendition keys remain separate and unsupported schemes fail closed',
    () {
      final root = fixture();
      final model = jsonDecode(root['data']['video_model']);
      final item = model['video_list'][0];
      item['encrypt_info']['spade_a'] = wrapped;
      final second = jsonDecode(jsonEncode(item));
      second['encrypt_info']['spade_a'] = 'invalid';
      second['video_meta']['vwidth'] = 360;
      model['video_list'].add(second);
      root['data']['video_model'] = model;
      var playback = parsePlayback(utf8.encode(jsonEncode(root)), 'fixture');
      final media = prepareMedia(playback.streams.first);
      expect(media.key!.hex.length, 32);
      expect(media.toString(), isNot(contains(wrapped)));
      expect(playback.streams.first.toString(), isNot(contains(wrapped)));
      expect(playback.highestClearStream, isNull);
      expect(
        () => prepareMedia(playback.streams.last),
        throwsA(isA<MediaException>()),
      );
      item['encrypt_info']['encryption_method'] = 'unknown';
      playback = parsePlayback(utf8.encode(jsonEncode(root)), 'fixture');
      expect(
        () => prepareMedia(playback.streams.first),
        throwsA(
          isA<MediaException>().having(
            (e) => e.reason,
            'reason',
            MediaFailure.unsupportedEncryption,
          ),
        ),
      );
    },
  );
}
