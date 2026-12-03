import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongguo_desktop/cover_image.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hongguo/cover_image');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  test('ordinary images bypass the native bridge', () async {
    final bytes = Uint8List.fromList([137, 80, 78, 71]);
    expect(identical(await decodeCoverBytes(bytes), bytes), isTrue);
  });
  test('HEIF uses system decoder and propagates codec errors', () async {
    final bytes = Uint8List.fromList([
      0,
      0,
      0,
      24,
      102,
      116,
      121,
      112,
      104,
      101,
      105,
      99,
    ]);
    final png = Uint8List.fromList([137, 80, 78, 71]);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'decode');
      expect(call.arguments, bytes);
      return png;
    });
    expect(await decodeCoverBytes(bytes), png);
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'system_decode_failed');
    });
    await expectLater(
      decodeCoverBytes(bytes),
      throwsA(isA<PlatformException>()),
    );
  });
  test('cover cache keys retain signed URLs without logging them', () {
    final uri = Uri.parse(
      'https://example.invalid/cover.heic?signature=secret',
    );
    expect(CoverImage(uri), CoverImage(uri));
    expect(
      CoverImage(uri),
      isNot(CoverImage(uri.replace(query: 'signature=other'))),
    );
    expect(CoverImage(uri).toString(), isNot(contains('secret')));
  });
}
