import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/comments_panel.dart';
import 'package:hongguo_desktop/player_sidebar.dart';

Episode episode(int n) => Episode(
  id: '$n',
  number: n,
  title: '',
  duration: Duration.zero,
  disabled: false,
  vertical: false,
);
final detail = SeriesDetail(
  summary: const SeriesSummary(id: '10', title: '测试短剧'),
  episodes: [episode(1), episode(2)],
  status: 0,
  heat: 0,
  rightText: '',
  infoLabels: [],
  seasonIndex: 1,
  albumId: null,
);
CommentPage page(String text, {String cursor = '', bool more = false}) =>
    CommentPage(
      items: [
        EpisodeComment(
          id: text,
          text: text,
          nickname: '观众',
          likes: 12,
          createdAt: DateTime(2026, 12, 9),
        ),
      ],
      cursor: cursor,
      hasMore: more,
    );

void main() {
  testWidgets(
    'comments load only on click; episode change discards late results',
    (tester) async {
      var current = episode(1);
      late StateSetter update;
      var calls = 0;
      final pending = Completer<CommentPage>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: StatefulBuilder(
                builder: (context, set) {
                  update = set;
                  return PlayerSidebar(
                    detail: detail,
                    episode: current,
                    played: const {},
                    busy: false,
                    onSelected: (_) {},
                    loadComments: (id, cursor) {
                      calls++;
                      return pending.future;
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );
      expect(calls, 0);
      await tester.tap(find.text('评论'));
      await tester.pump();
      expect(calls, 1);
      update(() => current = episode(2));
      await tester.pumpAndSettle();
      pending.complete(page('旧集评论'));
      await tester.pumpAndSettle();
      expect(find.text('旧集评论'), findsNothing);
      expect(find.byType(CommentsPanel), findsNothing);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pagination retains comments, retries and deduplicates repeated IDs/cursors',
    (tester) async {
      final requested = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: CommentsPanel(
                episode: episode(1),
                load: (id, cursor) async {
                  requested.add(cursor);
                  if (requested.length == 1) {
                    return page('第一条', cursor: 'next', more: true);
                  }
                  if (requested.length == 2) throw StateError('offline');
                  return page('第一条', cursor: 'next', more: true);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('观众'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      await tester.tap(find.text('加载更多'));
      await tester.pumpAndSettle();
      expect(find.text('第一条'), findsOneWidget);
      await tester.tap(find.text('重试'));
      await tester.pumpAndSettle();
      expect(requested, ['0', 'next', 'next']);
      expect(find.text('第一条'), findsOneWidget);
      expect(find.text('已加载全部评论'), findsOneWidget);
    },
  );

  testWidgets('empty list and error are distinct', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommentsPanel(
            episode: episode(1),
            load: (_, _) async =>
                const CommentPage(items: [], cursor: '', hasMore: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('暂无评论'), findsOneWidget);
    expect(find.text('重试'), findsNothing);
  });
}
