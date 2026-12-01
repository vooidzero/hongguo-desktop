import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/detail_page.dart';
import 'package:hongguo_desktop/episode_grid.dart';

SeriesDetail detail(int season, {bool empty = false}) => SeriesDetail(
  summary: SeriesSummary(
    id: '$season',
    title: '测试剧 第$season季',
    description: '完整简介',
    episodeCount: empty ? 0 : 99,
  ),
  episodes: [
    if (!empty)
      for (var i = 1; i <= 99; i++)
        Episode(
          id: '$season-$i',
          number: i,
          title: '$i',
          duration: Duration.zero,
          disabled: false,
          vertical: false,
        ),
  ],
  status: 0,
  heat: 0,
  rightText: '',
  infoLabels: ['玄幻'],
  seasonIndex: season,
  albumId: null,
);

void main() {
  testWidgets(
    'season failures preserve current detail, retry and empty season work',
    (tester) async {
      var failList = true, failDetail = true;
      final loads = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: DetailPage(
            initial: detail(1),
            loadSeasons: (_) async {
              if (failList) throw const ApiException(ApiErrorKind.timeout);
              return [
                for (var i = 1; i <= 3; i++)
                  Season(
                    seriesId: '$i',
                    index: i,
                    title: '第$i季',
                    episodeCount: i == 3 ? 0 : 99,
                  ),
              ];
            },
            loadSeries: (id) async {
              loads.add(id);
              if (failDetail) throw const ApiException(ApiErrorKind.timeout);
              return detail(int.parse(id), empty: id == '3');
            },
            resolve: (_) => throw UnimplementedError(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('完整简介'), findsOneWidget);
      expect(
        tester.widget<EpisodeGrid>(find.byType(EpisodeGrid)).episodes.length,
        99,
      );
      failList = false;
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('第 2 季'));
      await tester.pumpAndSettle();
      expect(find.text('测试剧 第1季'), findsOneWidget);
      expect(find.textContaining('切换失败'), findsOneWidget);
      failDetail = false;
      await tester.tap(find.text('第 2 季'));
      await tester.pumpAndSettle();
      expect(find.text('测试剧 第2季'), findsOneWidget);
      expect(
        tester.widget<EpisodeGrid>(find.byType(EpisodeGrid)).episodes.first.id,
        '2-1',
      );
      await tester.tap(find.text('第 1 季'));
      await tester.pumpAndSettle();
      expect(loads, ['2', '2']);
      await tester.tap(find.text('第 3 季'));
      await tester.pumpAndSettle();
      expect(find.text('本季暂无分集'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '开始播放'))
            .onPressed,
        isNull,
      );
    },
  );
}
