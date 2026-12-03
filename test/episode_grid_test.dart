import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/episode_grid.dart';

void main() {
  testWidgets('restored recent episode is visible in a compact full grid', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 500,
            height: 400,
            child: EpisodeGrid(
              compact: true,
              episodes: List.generate(
                530,
                (i) => Episode(
                  id: '${i + 1}',
                  number: i + 1,
                  title: '',
                  duration: Duration.zero,
                  disabled: false,
                  vertical: false,
                ),
              ),
              currentId: '500',
              played: const {'2', '500'},
              busy: false,
              onSelected: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('500')).hitTestable(), findsOneWidget);
    expect(find.byTooltip('当前 / 最近播放'), findsOneWidget);
  });
  testWidgets(
    '530 episodes form one vertical grid and retain scroll on selection',
    (tester) async {
      String? selected = '1';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 400,
                child: StatefulBuilder(
                  builder: (context, update) => EpisodeGrid(
                    episodes: List.generate(
                      530,
                      (i) => Episode(
                        id: '${i + 1}',
                        number: i + 1,
                        title: '',
                        duration: Duration.zero,
                        disabled: false,
                        vertical: false,
                      ),
                    ),
                    currentId: selected,
                    played: const {'1'},
                    busy: false,
                    onSelected: (episode) =>
                        update(() => selected = episode.id),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(ChoiceChip), findsNothing);
      final grid = tester.widget<GridView>(find.byType(GridView));
      expect(grid.scrollDirection, Axis.vertical);
      expect(grid.childrenDelegate.estimatedChildCount, 530);
      expect(
        tester.widget<Scrollbar>(find.byType(Scrollbar)).thumbVisibility,
        isTrue,
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('31')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const ValueKey('31')));
      await tester.pump();
      expect(selected, '31');
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('530')),
        500,
        scrollable: find.byType(Scrollable).first,
        maxScrolls: 30,
      );
      final offset = grid.controller!.offset;
      await tester.tap(find.byKey(const ValueKey('530')));
      await tester.pump();
      expect(selected, '530');
      expect(grid.controller!.offset, offset);
      expect(find.byKey(const ValueKey('530')).hitTestable(), findsOneWidget);
    },
  );
}
