import 'dart:convert';
import 'package:test/test.dart';
import 'package:hongguo_api/hongguo_api.dart';

void main() {
  test(
    'parses metadata and image-only comments without avatars or replies',
    () {
      final result = parseComments(
        utf8.encode(
          jsonEncode({
            'code': 0,
            'data': {
              'common_list_info': {'cursor': 'p2', 'has_more': true},
              'data_list': [
                {
                  'comment': {
                    'comment_id': '1234567890123456789',
                    'common': {
                      'content': {
                        'text': '',
                        'image_data_list': {
                          'image_data': [
                            {
                              'web_uri': 'https://example.com/thumb.heic',
                              'expand_web_url': 'https://example.com/full.heic',
                            },
                            {'web_url': 'file:///private'},
                          ],
                        },
                      },
                      'user_info': {
                        'base_info': {
                          'user_name': '观众',
                          'user_avatar': 'https://example.com/avatar',
                        },
                      },
                      'create_timestamp': '1790000000',
                    },
                    'stat': {'digg_count': '42'},
                    'reply_list': [],
                  },
                },
                {'data_type': 9},
              ],
            },
          }),
        ),
      );
      expect(result.items.single.id, '1234567890123456789');
      expect(result.items.single.nickname, '观众');
      expect(result.items.single.likes, 42);
      expect(
        result.items.single.createdAt!.millisecondsSinceEpoch,
        1790000000000,
      );
      expect(result.items.single.images.single.original.path, '/full.heic');
      expect(result.hasMore, true);
    },
  );
  test('malformed response is not silently interpreted as empty', () {
    expect(
      () => parseComments(utf8.encode('{"code":0,"data":{}}')),
      throwsA(isA<ApiException>()),
    );
    final result = parseComments(
      utf8.encode(
        '{"code":0,"data":{"common_list_info":{"cursor":"same","has_more":true},"data_list":[]}}',
      ),
      currentCursor: 'same',
    );
    expect(result.hasMore, false);
  });
}
