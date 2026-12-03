import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/library_store.dart';

SeriesDetail season(String id, int index) => SeriesDetail(
  summary: SeriesSummary(id: id, title: '测试剧', episodeCount: 99),
  episodes: [],
  status: 0,
  heat: 0,
  rightText: '',
  infoLabels: [],
  seasonIndex: index,
  albumId: 'album',
);
Episode episode(int n) => Episode(
  id: '$n',
  number: n,
  title: '',
  duration: Duration.zero,
  disabled: false,
  vertical: false,
);
void main() {
  late Directory dir;
  late File file;
  late LibraryStore library;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('hongguo-library-test-');
    file = File('${dir.path}/library.json');
    library = LibraryStore(file: file);
    await library.load();
  });
  tearDown(() async {
    library.dispose();
    await dir.delete(recursive: true);
  });
  test(
    'seasons, favorite progress, replay and played markers survive restart',
    () async {
      final first = season('s1', 1), second = season('s2', 2);
      await library.toggleFavorite(first);
      expect(library.history, isEmpty);
      await library.markPlayed(first, episode(5));
      await library.markPlayed(first, episode(2));
      await library.markPlayed(second, episode(7));
      final restored = LibraryStore(file: file);
      await restored.load();
      expect(restored.history.map((r) => r.id), ['s2', 's1']);
      expect(restored.favorites.single.lastNumber, 2);
      expect(restored.record('s1')!.played, {'5', '2'});
      expect(restored.record('s2')!.lastNumber, 7);
      await restored.toggleFavorite(first);
      expect(restored.favorites, isEmpty);
      expect(restored.record('s1')!.lastNumber, 2);
      expect(await file.readAsString(), isNot(contains('position')));
      restored.dispose();
    },
  );
  test('queued writes retain all changes', () async {
    await Future.wait([
      library.markPlayed(season('a', 1), episode(3)),
      library.toggleFavorite(season('b', 2)),
      library.markPlayed(season('a', 1), episode(1)),
    ]);
    final restored = LibraryStore(file: file);
    await restored.load();
    expect(restored.record('a')!.played, {'3', '1'});
    expect(restored.record('a')!.lastNumber, 1);
    expect(restored.favorites.single.id, 'b');
    restored.dispose();
  });
  test('damaged library is preserved and cannot be overwritten', () async {
    await file.writeAsString('{broken');
    await library.load();
    expect(library.ready, isFalse);
    expect(library.error, isNotNull);
    await library.toggleFavorite(season('s1', 1));
    expect(await file.readAsString(), '{broken');
  });
  test(
    'write failure is visible and retry persists in-memory changes',
    () async {
      final blocker = File('${dir.path}/blocker');
      await blocker.writeAsString('x');
      library.file = File('${blocker.path}/library.json');
      await library.markPlayed(season('s1', 1), episode(2));
      expect(library.error, isNotNull);
      library.file = file;
      await library.retrySave();
      expect(library.error, isNull);
      expect(await file.exists(), isTrue);
    },
  );
}
