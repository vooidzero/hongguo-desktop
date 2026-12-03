import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:hongguo_desktop/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('system decoder renders real search and detail covers', (
    tester,
  ) async {
    MediaKit.ensureInitialized();
    await tester.pumpWidget(const HongguoApp());
    Future<void> until(bool Function() check, String reason) async {
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      while (!check() && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(check(), isTrue, reason: reason);
    }

    bool hasCover() => tester
        .widgetList<RawImage>(find.byType(RawImage))
        .any((image) => (image.image?.width ?? 0) > 0);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '全球死考');
    await tester.tap(find.byTooltip('搜索'));
    await until(
      () => find.byType(ListTile).evaluate().isNotEmpty,
      'search results',
    );
    await until(hasCover, 'decoded search cover');
    await tester.tap(find.byType(ListTile).first);
    await until(() => find.text('开始播放').evaluate().isNotEmpty, 'detail page');
    await until(hasCover, 'decoded detail cover');
  });
}
