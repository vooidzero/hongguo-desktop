import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_desktop/catalog_service.dart';
import 'package:hongguo_desktop/danmaku_panel.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('real timed danmaku renders near current playback', (
    tester,
  ) async {
    final service = CatalogService();
    addTearDown(service.close);
    final client = await service.client;
    final search = await client.search('全球死考');
    final detail = await client.getSeries(search.items.first.id);
    final episode = detail.episodes.first;
    var count = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: DanmakuPanel(
              episode: episode,
              position: const Duration(seconds: 30),
              duration: episode.duration,
              load: (id, start, duration, cursor) async {
                final page = await client.getDanmaku(
                  detail.summary.id,
                  id,
                  startMs: start,
                  durationMs: duration,
                  cursor: cursor,
                );
                count += page.items.length;
                return page;
              },
            ),
          ),
        ),
      ),
    );
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump(const Duration(milliseconds: 200));
      if (find.byType(LinearProgressIndicator).evaluate().isEmpty) break;
    }
    expect(find.text('重试弹幕'), findsNothing);
    expect(count, greaterThan(0));
    expect(find.byType(ListView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
