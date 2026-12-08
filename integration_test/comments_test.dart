import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/catalog_service.dart';
import 'package:hongguo_desktop/comments_panel.dart';
import 'package:hongguo_desktop/player_page.dart';
import 'package:hongguo_desktop/player_sidebar.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real comments, autoplay closes panel, native image preview', (
    tester,
  ) async {
    MediaKit.ensureInitialized();
    final service = CatalogService();
    addTearDown(service.close);
    final client = await service.client;
    final results = await client.search('聚宝仙盆');
    final detail = await client.getSeries(results.items.first.id);
    final first = detail.episodes.firstWhere((e) => !e.disabled);
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerPage(
          detail: detail,
          resolve: client.resolvePlayback,
          initialEpisodeId: first.id,
          loadComments: (id, cursor) {
            calls++;
            return client.getComments(detail.summary.id, id, cursor: cursor);
          },
        ),
      ),
    );
    Future<void> until(bool Function() check, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (!check() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(check(), isTrue, reason: reason);
    }

    final player = tester.widget<Video>(find.byType(Video)).controller.player;
    await until(() => player.state.position.inSeconds >= 2, 'video starts');
    expect(calls, 0);
    await tester.tap(find.text('评论'));
    await until(
      () => find.byType(SelectableText).evaluate().isNotEmpty,
      'real comments render',
    );
    final loadedCalls = calls;
    await player.seek(player.state.duration - const Duration(seconds: 1));
    await until(
      () =>
          tester
              .widget<PlayerSidebar>(find.byType(PlayerSidebar))
              .episode
              ?.id !=
          first.id,
      'autoplay next episode',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(CommentsPanel), findsNothing);
    expect(calls, loadedCalls);

    // Locate an actual image comment, without keeping response data on disk.
    EpisodeComment? withImage;
    var cursor = '0';
    for (var i = 0; i < 5; i++) {
      final page = await client.getComments(
        detail.summary.id,
        first.id,
        cursor: cursor,
      );
      withImage = page.items.where((c) => c.images.isNotEmpty).firstOrNull;
      if (withImage != null || !page.hasMore) break;
      cursor = page.cursor;
    }
    expect(withImage, isNotNull, reason: 'live image sample');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: CommentsPanel(
              episode: first,
              load: (_, _) async =>
                  CommentPage(items: [withImage!], cursor: '', hasMore: false),
            ),
          ),
        ),
      ),
    );
    bool decoded() => tester
        .widgetList<RawImage>(find.byType(RawImage))
        .any((i) => (i.image?.width ?? 0) > 0);
    await until(decoded, 'native HEIC thumbnail decoded');
    await tester.tap(find.byType(CommentPicture).first);
    await until(
      () => find.byType(InteractiveViewer).evaluate().isNotEmpty,
      'large preview opens',
    );
    await until(
      () => tester
          .widgetList<RawImage>(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(RawImage),
            ),
          )
          .any((i) => (i.image?.width ?? 0) > 0),
      'original image decoded',
    );
    await tester.tap(find.byTooltip('关闭图片'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
