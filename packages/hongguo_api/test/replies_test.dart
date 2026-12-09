import 'dart:convert';
import 'dart:typed_data';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:test/test.dart';

Map<String, dynamic> reply(String id, {bool image = false}) => {
  'reply_id': id,
  'Common': {
    'content': {
      'text': image ? '' : '回复正文',
      if (image)
        'image_data_list': {
          'image_data': [
            {'web_url': 'https://example.com/image.heic'},
          ],
        },
    },
    'create_timestamp': 1790000000,
    'user_info': {
      'base_info': {'user_name': '回复者'},
    },
  },
  'stat': {'digg_count': '3'},
};
List<int> payload() => utf8.encode(
  jsonEncode({
    'code': 0,
    'data': {
      'comment_list_info': {'cursor': 'next', 'has_more': true},
      'reply_list': [
        reply('1234567890123456789'),
        {'reply': reply('2', image: true)},
        {'reply_id': '3'},
      ],
    },
  }),
);

class Store implements ProfileStore {
  @override
  Future<DeviceProfile?> load() async => DeviceProfile.generate().registered(
    '7100000000000001',
    '7100000000000002',
    {},
  );
  @override
  Future<void> save(DeviceProfile p) async =>
      throw StateError('No registration expected');
}

class Transport implements ApiTransport {
  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    expect(method, 'POST');
    expect(uri.path, '/novel/commentapi/reply/list/1234567890123456789/v1/');
    expect(headers['comment-source'], '504');
    expect(headers['server-channel'], '18');
    expect(headers['x-ss-stub'], isNotEmpty);
    final data = jsonDecode(utf8.decode(body!)) as Map;
    expect(data['comment_source'], 504);
    expect(data['count'], 10);
    expect(data['cursor'], 'opaque');
    expect(data['group_id'], '7000000000000002');
    expect(data['business_param']['book_id'], '7000000000000001');
    return ApiResponse(200, Uint8List.fromList(payload()));
  }
}

void main() {
  test('reply parser supports Common, wrapped and image-only replies', () {
    final page = parseReplies(payload());
    expect(page.items.length, 2);
    expect(page.items.first.id, '1234567890123456789');
    expect(page.items.first.nickname, '回复者');
    expect(page.items.first.likes, 3);
    expect(page.items.last.images.length, 1);
    expect(page.hasMore, true);
    expect(parseReplies(payload(), currentCursor: 'next').hasMore, false);
    expect(
      () => parseReplies(utf8.encode('{"code":0,"data":{}}')),
      throwsA(isA<ApiException>()),
    );
  });
  test('reply read signs POST body and preserves IDs and cursor', () async {
    final client = HongguoClient(transport: Transport(), store: Store());
    expect(
      (await client.getReplies(
        '7000000000000001',
        '7000000000000002',
        '1234567890123456789',
        cursor: 'opaque',
      )).items.length,
      2,
    );
  });
}
