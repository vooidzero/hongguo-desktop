import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/catalog_service.dart';
import 'package:hongguo_desktop/comments_panel.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real reply pages expand, append and collapse', (tester) async {
    final service = CatalogService();
    addTearDown(service.close);
    final client = await service.client;
    final search = await client.search('全球死考');
    final detail = await client.getSeries(search.items.first.id);
    final episode = detail.episodes.first;
    final comments = await client.getComments(detail.summary.id, episode.id);
    final candidates = comments.items.where((c) => c.replyCount > 10).toList()
      ..sort((a, b) => b.replyCount.compareTo(a.replyCount));
    expect(candidates, isNotEmpty);
    final comment = candidates.first;
    var calls = 0, loaded = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: CommentsPanel(
              episode: episode,
              load: (_, _) async =>
                  CommentPage(items: [comment], cursor: '', hasMore: false),
              loadReplies: (id, root, cursor) async {
                calls++;
                final result = await client.getReplies(
                  detail.summary.id,
                  id,
                  root,
                  cursor: cursor,
                );
                loaded += result.items.length;
                return result;
              },
            ),
          ),
        ),
      ),
    );
    Future<void> until(bool Function() condition, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(condition(), true, reason: reason);
    }

    await until(
      () => find.text('展开${comment.replyCount}条回复').evaluate().isNotEmpty,
      'expand control',
    );
    expect(calls, 0);
    await tester.tap(find.text('展开${comment.replyCount}条回复'));
    await until(() => loaded > 0, 'first real reply page');
    expect(calls, 1);
    await tester.ensureVisible(find.text('加载更多回复'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('加载更多回复'));
    await until(() => loaded > 10, 'second reply page');
    expect(calls, 2);
    await tester.ensureVisible(find.text('收起'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('收起'));
    await tester.pumpAndSettle();
    expect(find.text('展开${comment.replyCount}条回复'), findsOneWidget);
    expect(find.byType(SelectableText), findsOneWidget);
    await tester.tap(find.text('展开${comment.replyCount}条回复'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });
}
