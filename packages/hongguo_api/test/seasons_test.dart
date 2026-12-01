import 'dart:convert';
import 'package:test/test.dart';
import 'package:hongguo_api/hongguo_api.dart';

void main() {
  test(
    'season parser filters recommendations, deduplicates and sorts seasons',
    () {
      final seasons = parseSeasons(
        utf8.encode(
          jsonEncode({
            'code': 0,
            'data': [
              {
                'show_type': 1,
                'video_data': [
                  {'series_id': '9999'},
                ],
              },
              {
                'show_type': 547,
                'video_data': [
                  {
                    'series_id': 1002,
                    'season_index': 2,
                    'title': '第二季',
                    'episode_cnt': 0,
                  },
                  {
                    'series_id': '1001',
                    'season_index': '1',
                    'title': '第一季',
                    'episode_cnt': '99',
                  },
                  {'series_id': '1001', 'season_index': 1},
                  {'title': '无标识'},
                ],
              },
            ],
          }),
        ),
      );
      expect(seasons.map((s) => s.seriesId), ['1001', '1002']);
      expect(seasons.first.episodeCount, 99);
      expect(seasons.last.episodeCount, 0);
    },
  );
  test('empty season list is valid but malformed responses fail', () {
    expect(parseSeasons(utf8.encode('{"code":0,"data":[]}')), isEmpty);
    expect(
      () => parseSeasons(utf8.encode('{"code":0,"data":{}}')),
      throwsA(isA<ApiException>()),
    );
  });
}
