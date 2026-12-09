import 'dart:convert';
import 'dart:typed_data';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:test/test.dart';
import 'replies_test.dart' show Store;

List<int> payload() => utf8.encode(
  jsonEncode({
    'code': 0,
    'data': {
      'common_list_info': {
        'cursor': '{"end_offset_time":60000}',
        'has_more': true,
      },
      'extra': {'next_query_danmaku_list_time': '60000'},
      'data_list': [
        for (final offset in ['31000', '0', null, '-1', 'bad'])
          {
            'comment': {
              'comment_id': '1234567890123456789',
              'common': {
                'content': {'text': ' 测试弹幕 '},
              },
              'expand': {'offset_time': offset},
            },
          },
      ],
    },
  }),
);

class Transport implements ApiTransport {
  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    expect(method, 'POST');
    expect(uri.path, '/novel/commentapi/comment/list/7000000000000002/v1/');
    expect(headers['x-ss-stub'], isNotEmpty);
    final data = jsonDecode(utf8.decode(body!)) as Map;
    expect(data['comment_source'], 601);
    expect(data['server_channel'], 1000);
    expect(data['comment_type'], 20);
    expect(data['cursor'], 'opaque');
    expect(data['business_param']['start_offset_time'], 30000);
    expect(data['business_param']['playlet_item_duration'], 135000);
    expect(data['business_param']['book_id'], '7000000000000001');
    return ApiResponse(200, Uint8List.fromList(payload()));
  }
}

void main() {
  test('danmaku parser validates time, sorts and preserves window cursor', () {
    final page = parseDanmaku(payload());
    expect(page.items.map((item) => item.offsetMs), [0, 31000]);
    expect(page.items.first.text, '测试弹幕');
    expect(page.items.first.id, '1234567890123456789');
    expect(page.nextMs, 60000);
    expect(page.hasMore, true);
    expect(page.cursor, '{"end_offset_time":60000}');
    expect(
      () => parseDanmaku(utf8.encode('{"code":0,"data":{}}')),
      throwsA(isA<ApiException>()),
    );
  });
  test('danmaku request signs the timed POST body', () async {
    final client = HongguoClient(transport: Transport(), store: Store());
    expect(
      (await client.getDanmaku(
        '7000000000000001',
        '7000000000000002',
        startMs: 30000,
        durationMs: 135000,
        cursor: 'opaque',
      )).items.length,
      2,
    );
  });
}
