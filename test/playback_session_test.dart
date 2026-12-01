import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:hongguo_desktop/playback_session.dart';

class FakeEngine implements PlaybackEngine {
  @override
  Duration position = Duration.zero;
  @override
  bool playing = false;
  double rate = 1;
  bool closed = false;
  final opened = <(String, Duration, bool)>[];
  @override
  Future<void> open(
    PreparedMedia media, {
    required Duration start,
    required bool play,
  }) async {
    opened.add((media.stream.definition, start, play));
    position = start;
    playing = play;
  }

  @override
  Future<void> stop() async {
    playing = false;
    position = Duration.zero;
  }

  @override
  Future<void> setRate(double value) async {
    rate = value;
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

Episode episode(int n, {bool disabled = false}) => Episode(
  id: '$n',
  number: n,
  title: '$n',
  duration: const Duration(minutes: 2),
  disabled: disabled,
  vertical: false,
);
Playback playback(String id) => Playback(
  episodeId: id,
  duration: const Duration(minutes: 2),
  expiresAt: null,
  audioUrl: null,
  streams: [
    for (final height in [1080, 720])
      VideoStream(
        url: Uri.parse('https://media.invalid/$height.mp4'),
        backupUrl: null,
        definition: '${height}p',
        codec: 'h264',
        width: 1920,
        height: height,
        bitrate: 1000,
        protected: false,
        dash: false,
        hls: false,
        encryption: '',
      ),
  ],
);
void main() {
  test(
    'EOF advances once, skips disabled episodes and stops at season end',
    () async {
      final engine = FakeEngine();
      final session = PlaybackSession(engine, (id) async => playback(id));
      final episodes = [episode(1), episode(2, disabled: true), episode(3)];
      await session.selectEpisode(episodes.first);
      await session.changeRate(1.5);
      await session.completeEpisode(episodes);
      expect(session.episode?.id, '1');
      engine.position = const Duration(seconds: 1);
      session.markStarted();
      await Future.wait([
        session.completeEpisode(episodes),
        session.completeEpisode(episodes),
      ]);
      expect(session.episode?.id, '3');
      expect(engine.opened.length, 2);
      expect(engine.opened.last, ('1080p', Duration.zero, true));
      expect(engine.rate, 1.5);
      await session.completeEpisode(episodes);
      expect(engine.opened.length, 2);
      engine.position = const Duration(seconds: 1);
      session.markStarted();
      await session.completeEpisode(episodes);
      expect(engine.opened.length, 2);
      await session.close();
      await session.completeEpisode(episodes);
      expect(engine.opened.length, 2);
    },
  );
  test(
    'failed automatic next episode stays retryable without skipping ahead',
    () async {
      final engine = FakeEngine();
      var fail = true;
      final session = PlaybackSession(engine, (id) async {
        if (id == '2' && fail) throw const ApiException(ApiErrorKind.timeout);
        return playback(id);
      });
      final episodes = [episode(1), episode(2), episode(3)];
      await session.selectEpisode(episodes.first);
      engine.position = const Duration(seconds: 1);
      session.markStarted();
      await session.completeEpisode(episodes);
      expect(session.episode?.id, '2');
      expect(session.error, isNotNull);
      await session.completeEpisode(episodes);
      expect(session.episode?.id, '2');
      fail = false;
      await session.selectEpisode(session.episode!);
      expect(session.error, isNull);
      expect(engine.opened.length, 2);
      await session.close();
    },
  );
  test(
    'quality keeps position and pause; episodes restart and keep rate',
    () async {
      final engine = FakeEngine();
      final player = PlaybackSession(engine, (id) async => playback(id));
      await player.selectEpisode(episode(1));
      expect(engine.opened.single.$1, '1080p');
      expect(player.played, isEmpty);
      engine.position = const Duration(seconds: 12);
      player.markStarted();
      expect(player.played, {'1'});
      engine.playing = false;
      await player.changeRate(1.75);
      await player.selectQuality(player.choices.last);
      expect(engine.opened.last, ('720p', const Duration(seconds: 12), false));
      await player.selectEpisode(episode(2));
      expect(engine.opened.last, ('1080p', Duration.zero, true));
      expect(engine.rate, 1.75);
      await player.changeRate(double.nan);
      expect(engine.rate, 1.75);
      await player.close();
      expect(engine.closed, isTrue);
    },
  );
  test(
    'closing while resolving prevents late playback and disposes engine',
    () async {
      final engine = FakeEngine(), pending = Completer<Playback>();
      final session = PlaybackSession(engine, (_) => pending.future);
      final operation = session.selectEpisode(episode(1));
      await Future<void>.delayed(Duration.zero);
      await session.selectEpisode(episode(2));
      final closing = session.close();
      pending.complete(playback('1'));
      await operation;
      await closing;
      expect(engine.opened, isEmpty);
      expect(engine.closed, isTrue);
    },
  );
  test(
    'network errors do not mark episodes played and can be retried',
    () async {
      var fail = true;
      final session = PlaybackSession(FakeEngine(), (id) async {
        if (fail) throw const ApiException(ApiErrorKind.timeout);
        return playback(id);
      });
      await session.selectEpisode(episode(1));
      expect(session.error, isNotNull);
      expect(session.played, isEmpty);
      fail = false;
      await session.selectEpisode(episode(1));
      expect(session.error, isNull);
      expect(session.selected, isNotNull);
      await session.close();
    },
  );
}
