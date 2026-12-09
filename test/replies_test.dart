import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/comments_panel.dart';
import 'comments_test.dart' show episode, page;

const root = EpisodeComment(
  id: 'root',
  text: '主评论',
  nickname: '昵称',
  replyCount: 12,
);
Widget panel(ReplyLoader loader) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 340,
      child: CommentsPanel(
        episode: episode(1),
        load: (_, _) async =>
            const CommentPage(items: [root], cursor: '', hasMore: false),
        loadReplies: loader,
      ),
    ),
  ),
);

void main() {
  testWidgets(
    'lazy replies stay collapsed after late success, reopening reuses page',
    (tester) async {
      var calls = 0;
      final pending = Completer<CommentPage>();
      await tester.pumpWidget(
        panel((id, comment, cursor) {
          calls++;
          expect([id, comment, cursor], ['1', 'root', '0']);
          return pending.future;
        }),
      );
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.tap(find.text('展开12条回复'));
      await tester.pump();
      expect(calls, 1);
      await tester.tap(find.text('收起'));
      await tester.pump();
      pending.complete(page('回复正文'));
      await tester.pumpAndSettle();
      expect(find.text('回复正文'), findsNothing);
      await tester.tap(find.text('展开12条回复'));
      await tester.pumpAndSettle();
      expect(find.text('回复正文'), findsOneWidget);
      expect(calls, 1);
      await tester.tap(find.text('收起'));
      await tester.pumpAndSettle();
      expect(find.text('主评论'), findsOneWidget);
    },
  );

  testWidgets(
    'reply pagination retries same cursor, deduplicates and stops loops',
    (tester) async {
      final cursors = <String>[];
      await tester.pumpWidget(
        panel((_, _, cursor) async {
          cursors.add(cursor);
          if (cursors.length == 1) {
            return page('回复A', cursor: 'next', more: true);
          }
          if (cursors.length == 2) throw StateError('offline');
          return CommentPage(
            items: [...page('回复A').items, ...page('回复B').items],
            cursor: 'next',
            hasMore: true,
          );
        }),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('展开12条回复'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('加载更多回复'));
      await tester.pumpAndSettle();
      expect(find.text('回复A'), findsOneWidget);
      await tester.tap(find.text('重试回复'));
      await tester.pumpAndSettle();
      expect(cursors, ['0', 'next', 'next']);
      expect(find.text('回复A'), findsOneWidget);
      expect(find.text('回复B'), findsOneWidget);
      expect(find.text('加载更多回复'), findsNothing);
    },
  );

  testWidgets('disposed reply panel ignores in-flight failure', (tester) async {
    final pending = Completer<CommentPage>();
    await tester.pumpWidget(panel((_, _, _) => pending.future));
    await tester.pumpAndSettle();
    await tester.tap(find.text('展开12条回复'));
    await tester.pump();
    await tester.pumpWidget(const MaterialApp(home: Text('新集')));
    pending.completeError(StateError('late'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('新集'), findsOneWidget);
  });
}
