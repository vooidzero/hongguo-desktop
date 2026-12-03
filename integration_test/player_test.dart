import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:hongguo_desktop/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('live search and encrypted playback controls', (tester) async {
    MediaKit.ensureInitialized();
    await tester.pumpWidget(const HongguoApp());
    Future<void> until(bool Function() check, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (!check() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(check(), isTrue, reason: reason);
    }

    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '全球死考');
    await tester.tap(find.byTooltip('搜索'));
    await until(
      () => find.byType(ListTile).evaluate().isNotEmpty,
      'real search results',
    );
    await until(
      () => tester
          .widgetList<RawImage>(find.byType(RawImage))
          .any((image) => (image.image?.width ?? 0) > 0),
      'decoded search cover',
    );
    await tester.tap(find.byType(ListTile).first);
    await until(() => find.text('开始播放').evaluate().isNotEmpty, 'detail route');
    await until(
      () => tester
          .widgetList<RawImage>(find.byType(RawImage))
          .any((image) => (image.image?.width ?? 0) > 0),
      'decoded detail cover',
    );
    await tester.tap(find.text('开始播放'));
    await until(() => find.byType(Video).evaluate().isNotEmpty, 'player route');
    final video = tester.widget<Video>(find.byType(Video));
    final player = video.controller.player;
    await until(
      () =>
          player.state.position.inSeconds >= 3 && (player.state.width ?? 0) > 0,
      'decoded frames and advancing position',
    );
    await video.controller.waitUntilFirstFrameRendered.timeout(
      const Duration(seconds: 20),
    );
    await tester.tap(find.byTooltip('暂停（空格）'));
    await until(() => !player.state.playing, 'pause');
    final before = player.state.position;
    await tester.tap(find.text('1.0x 倍速'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5x').last);
    await until(() => player.state.rate == 1.5, 'rate selection');
    await tester.pumpAndSettle();
    await tester.tap(find.text('1080p').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('720p').last);
    await tester.pumpAndSettle();
    await until(
      () =>
          (player.state.position - before).inMilliseconds.abs() < 2500 &&
          player.state.duration > Duration.zero &&
          find.text('720p').evaluate().isNotEmpty,
      'quality resume',
    );
    expect(player.state.playing, isFalse);
    await tester.tap(find.byTooltip('播放（空格）'));
    await until(
      () => player.state.position > before + const Duration(seconds: 1),
      'resume after quality switch',
    );
    await tester.tap(find.widgetWithText(FilledButton, '2'));
    await until(
      () =>
          find.text('第 2 集').evaluate().isNotEmpty &&
          player.state.position.inSeconds >= 2 &&
          player.state.position.inSeconds < 15,
      'next episode starts from beginning',
    );
    expect(player.state.rate, 1.5);
    final output = const String.fromEnvironment('SMOKE_REPORT');
    if (output.isNotEmpty) {
      await File(output).writeAsString(
        'search=true\nrendered=true\npause=true\nrate=1.5\nquality=720p\nepisode=2\n',
      );
    }
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('剧集详情'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsWidgets);
  });
}
