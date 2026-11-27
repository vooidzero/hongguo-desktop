import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongguo_desktop/main.dart';

void main() {
  testWidgets('Desktop shell defaults to comics and switches destinations', (
    tester,
  ) async {
    await tester.pumpWidget(const HongguoApp());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
          .selected,
      {true},
    );
    await tester.tap(find.text('真人剧'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
          .selected,
      {false},
    );
    await tester.tap(find.text('收藏'));
    await tester.pumpAndSettle();
    expect(find.text('暂无收藏'), findsOneWidget);
    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();
    expect(find.text('暂无观看记录'), findsOneWidget);
    await tester.tap(find.text('首页'));
    await tester.pumpAndSettle();
    expect(find.text('最近观看'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
