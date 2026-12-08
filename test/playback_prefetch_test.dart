import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/playback_session.dart';
import 'package:hongguo_desktop/playback_prefetch.dart';
import 'playback_session_test.dart' as fixtures;

void main() {
  late DateTime now;
  setUp(() => now = DateTime(2026, 12, 8));
  test(
    'trigger uses actual watched time, rate and next playable episode',
    () async {
      final calls = <String>[];
      final engine = fixtures.FakeEngine();
      final session = PlaybackSession(engine, (id) async {
        calls.add(id);
        return fixtures.playback(id);
      }, clock: () => now);
      final episodes = [
        fixtures.episode(1),
        fixtures.episode(2, disabled: true),
        fixtures.episode(3),
      ];
      await session.selectEpisode(episodes.first);
      void tick(int position, {bool buffering = false}) {
        now = now.add(const Duration(seconds: 1));
        engine.position = Duration(seconds: position);
        session.observePlayback(
          episodes,
          const Duration(seconds: 120),
          buffering: buffering,
        );
      }

      tick(1);
      tick(2);
      tick(3);
      tick(4);
      tick(5);
      tick(6);
      expect(calls, ['1']); // Watched enough, but too far from end.
      await session.changeRate(2);
      tick(8);
      expect(calls, ['1', '3']);
      tick(10);
      tick(12);
      expect(calls, ['1', '3']);
      await session.selectEpisode(episodes.last);
      expect(calls, ['1', '3']);
      expect(session.choices.length, 2);
      expect(engine.position, Duration.zero);
      expect(session.played, isEmpty); // Prefetch never creates history.
      await session.close();
    },
  );
  test(
    'pause, buffering and seeks do not satisfy five seconds of playback',
    () async {
      final calls = <String>[];
      final engine = fixtures.FakeEngine();
      final session = PlaybackSession(engine, (id) async {
        calls.add(id);
        return fixtures.playback(id);
      }, clock: () => now);
      final episodes = [fixtures.episode(1), fixtures.episode(2)];
      await session.selectEpisode(episodes.first);
      void tick(int position, {bool buffering = false}) {
        now = now.add(const Duration(seconds: 1));
        engine.position = Duration(seconds: position);
        session.observePlayback(
          episodes,
          const Duration(seconds: 50),
          buffering: buffering,
        );
      }

      tick(1);
      tick(40); // Seek near end is not forty seconds watched.
      engine.playing = false;
      for (var i = 0; i < 8; i++) {
        tick(40);
      }
      engine.playing = true;
      tick(40, buffering: true);
      tick(40, buffering: true);
      expect(calls, ['1']);
      tick(40);
      tick(41);
      tick(42);
      tick(43);
      tick(44);
      tick(45);
      expect(calls, ['1', '2']);
      await session.close();
    },
  );
  test('switch merges an in-flight request and reuses result', () async {
    final pending = Completer<Playback>(), calls = <String>[];
    final session = PlaybackSession(fixtures.FakeEngine(), (id) {
      calls.add(id);
      return id == '2' ? pending.future : Future.value(fixtures.playback(id));
    }, clock: () => now);
    await session.selectEpisode(fixtures.episode(1));
    session.prefetch.start('2');
    final switching = session.selectEpisode(fixtures.episode(2));
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['1', '2']);
    pending.complete(fixtures.playback('2'));
    await switching;
    expect(calls, ['1', '2']);
    expect(session.selected, isNotNull);
    await session.close();
  });
  test(
    'TTL starts at request time and requires fifteen seconds remaining',
    () async {
      for (final seconds in [165, 166, 181]) {
        final pending = Completer<Playback>();
        final cache = PlaybackPrefetch((_) => pending.future, () => now);
        cache.start('2');
        now = now.add(Duration(seconds: seconds));
        pending.complete(fixtures.playback('2'));
        expect(await cache.take('2'), seconds <= 165 ? isNotNull : isNull);
        cache.discard();
      }
    },
  );
  test('earlier server expiry overrides three minute window', () async {
    final p = fixtures.playback('2');
    final cache = PlaybackPrefetch(
      (_) async => Playback(
        episodeId: p.episodeId,
        duration: p.duration,
        streams: p.streams,
        expiresAt: now.add(const Duration(seconds: 10)),
        audioUrl: null,
      ),
      () => now,
    );
    cache.start('2');
    expect(await cache.take('2'), isNull);
    cache.discard();
  });
  test(
    'failed prefetch stays silent and selection performs normal resolution',
    () async {
      var attempts = 0;
      final engine = fixtures.FakeEngine();
      final session = PlaybackSession(engine, (id) async {
        if (id == '2' && ++attempts == 1) throw StateError('network');
        return fixtures.playback(id);
      }, clock: () => now);
      await session.selectEpisode(fixtures.episode(1));
      final episodes = [fixtures.episode(1), fixtures.episode(2)];
      for (var i = 1; i <= 15; i++) {
        now = now.add(const Duration(seconds: 1));
        engine.position = Duration(seconds: i);
        session.observePlayback(
          episodes,
          const Duration(seconds: 30),
          buffering: false,
        );
        await Future<void>.delayed(Duration.zero);
      }
      expect(attempts, 1);
      expect(session.error, isNull);
      await session.selectEpisode(fixtures.episode(2));
      expect(attempts, 2);
      expect(session.error, isNull);
      await session.close();
    },
  );
  test('jumping elsewhere or closing discards late prefetch results', () async {
    final pending = Completer<Playback>();
    final cache = PlaybackPrefetch((_) => pending.future, () => now);
    cache.start('2');
    expect(await cache.take('3'), isNull);
    pending.complete(fixtures.playback('2'));
    expect(await cache.take('2'), isNull);
    cache.start('2');
    cache.discard();
    expect(await cache.take('2'), isNull);
  });
}
