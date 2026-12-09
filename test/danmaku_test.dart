import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/danmaku_panel.dart';
import 'package:hongguo_desktop/player_sidebar.dart';
import 'comments_test.dart' show episode, detail, page;

DanmakuPage batch(int start) => DanmakuPage(
  items: [Danmaku(id: '$start', text: '弹幕 $start', offsetMs: start + 1000)],
  nextMs: start + 30000,
  cursor: '$start',
  hasMore: true,
);

void main() {
  testWidgets('lazy load, time window follows seek, episode resets tab', (
    tester,
  ) async {
    var position = Duration.zero;
    var current = episode(1);
    final requests = <int>[];
    late StateSetter update;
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
                  loadComments: (_, _) async => page('评论'),
                  position: position,
                  duration: const Duration(minutes: 5),
                  loadDanmaku: (id, start, duration, cursor) async {
                    requests.add(start);
                    return batch(start);
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
    expect(requests, isEmpty);
    await tester.tap(find.text('弹幕'));
    await tester.pumpAndSettle();
    expect(requests, [0, 30000]);
    expect(find.text('弹幕 0'), findsOneWidget);
    expect(find.text('弹幕 30000'), findsNothing);
    update(() => position = const Duration(seconds: 40));
    await tester.pumpAndSettle();
    expect(requests, [0, 30000, 60000]);
    expect(find.text('弹幕 0'), findsNothing);
    expect(find.text('弹幕 30000'), findsOneWidget);
    expect(find.text('弹幕 60000'), findsNothing);
    update(() => position = const Duration(seconds: 41));
    await tester.pumpAndSettle();
    expect(requests.length, 3);
    update(() => current = episode(2));
    await tester.pumpAndSettle();
    expect(find.byType(DanmakuPanel), findsNothing);
    expect(requests.length, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('late seek response ignored and failed window can retry', (
    tester,
  ) async {
    final pending = Completer<DanmakuPage>();
    var position = Duration.zero;
    var fail = true;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) {
              update = set;
              return DanmakuPanel(
                episode: episode(1),
                position: position,
                duration: const Duration(minutes: 5),
                load: (_, start, _, _) async {
                  if (start == 0) return pending.future;
                  if (fail) throw StateError('offline');
                  return batch(start);
                },
              );
            },
          ),
        ),
      ),
    );
    update(() => position = const Duration(seconds: 120));
    await tester.pumpAndSettle();
    expect(find.text('重试弹幕'), findsOneWidget);
    pending.complete(batch(0));
    await tester.pumpAndSettle();
    expect(find.text('弹幕 0'), findsNothing);
    fail = false;
    await tester.tap(find.text('重试弹幕'));
    await tester.pumpAndSettle();
    expect(find.text('弹幕 120000'), findsOneWidget);
    expect(find.text('重试弹幕'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
