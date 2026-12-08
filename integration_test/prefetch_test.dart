import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:hongguo_desktop/catalog_service.dart';
import 'package:hongguo_desktop/player_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('next episode reuses real prefetched link and key', (
    tester,
  ) async {
    MediaKit.ensureInitialized();
    final service = CatalogService();
    addTearDown(service.close);
    final client = await service.client;
    final search = await client.search('全球死考');
    final detail = await client.getSeries(search.items.first.id);
    final episodes = detail.episodes.where((e) => !e.disabled).take(2).toList();
    expect(episodes.length, 2);
    final calls = <String, int>{};
    final prefetched = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerPage(
          detail: detail,
          initialEpisodeId: episodes.first.id,
          resolve: (id) async {
            calls.update(id, (n) => n + 1, ifAbsent: () => 1);
            final result = await client.resolvePlayback(id);
            if (id == episodes.last.id && !prefetched.isCompleted) {
              prefetched.complete();
            }
            return result;
          },
        ),
      ),
    );
    final player = tester.widget<Video>(find.byType(Video)).controller.player;
    Future<void> until(bool Function() condition, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (!condition() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(condition(), isTrue, reason: reason);
    }

    await until(
      () => player.state.position.inSeconds >= 7,
      'current episode plays',
    );
    await player.seek(player.state.duration - const Duration(seconds: 25));
    await until(
      () => prefetched.isCompleted,
      'next model requested before switching',
    );
    await tester.tap(
      find.widgetWithText(FilledButton, '${episodes.last.number}'),
    );
    await until(
      () =>
          find.text('第 ${episodes.last.number} 集').evaluate().isNotEmpty &&
          player.state.position.inSeconds >= 2 &&
          player.state.position.inSeconds < 15 &&
          (player.state.width ?? 0) > 0,
      'prefetched encrypted media plays',
    );
    expect(calls[episodes.last.id], 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
