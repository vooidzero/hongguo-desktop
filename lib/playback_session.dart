import 'package:flutter/foundation.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';
import 'playback_prefetch.dart';

abstract interface class PlaybackEngine {
  Duration get position;
  bool get playing;
  Future<void> open(
    PreparedMedia media, {
    required Duration start,
    required bool play,
  });
  Future<void> stop();
  Future<void> setRate(double rate);
  Future<void> close();
}

/// Serializes native mutations; pending network results are ignored after close.
class PlaybackSession extends ChangeNotifier {
  PlaybackSession(this.engine, this.resolve, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now {
    prefetch = PlaybackPrefetch(resolve, this.clock);
  }
  final DateTime Function() clock;
  late final PlaybackPrefetch prefetch;
  DateTime? _sampleAt;
  Duration _samplePosition = Duration.zero, _watched = Duration.zero;
  bool _prefetchAttempted = false;
  final PlaybackEngine engine;
  final Future<Playback> Function(String) resolve;
  Episode? episode;
  List<PreparedMedia> choices = [];
  PreparedMedia? selected;
  bool busy = false, _closed = false;
  String? error;
  double rate = 1;
  final played = <String>{};
  Future<void>? _operation;
  bool _started = false;

  Future<void> selectEpisode(Episode value) => _run(() async {
    _started = false;
    _sampleAt = null;
    _watched = Duration.zero;
    _prefetchAttempted = false;
    await engine.stop();
    episode = value;
    selected = null;
    choices = [];
    _notify();
    final prefetched = await prefetch.take(value.id);
    if (_closed) return;
    final playback = prefetched == null ? await resolve(value.id) : null;
    if (_closed) return;
    choices =
        prefetched ??
        [for (final stream in playback!.streams) ..._supported(stream)];
    if (choices.isEmpty) {
      throw const MediaException(MediaFailure.unsupportedFormat);
    }
    await _open(choices.first, Duration.zero, true);
  });

  Iterable<PreparedMedia> _supported(VideoStream stream) {
    try {
      return [prepareMedia(stream)];
    } on MediaException {
      return [];
    }
  }

  Future<void> selectQuality(PreparedMedia value) => _run(() async {
    if (!choices.contains(value)) return;
    final position = engine.position, playing = engine.playing;
    await _open(value, position, playing);
  });

  Future<void> changeRate(double value) => _run(() async {
    if (!value.isFinite || value < 0.25 || value > 5) {
      throw ArgumentError('Invalid rate');
    }
    await engine.setRate(value);
    rate = value;
  });

  Future<void> _open(PreparedMedia value, Duration start, bool play) async {
    await engine.open(value, start: start, play: play);
    if (_closed) return;
    await engine.setRate(rate);
    selected = value;
  }

  void markStarted() {
    if (!_closed &&
        !busy &&
        episode != null &&
        selected != null &&
        engine.playing &&
        engine.position > Duration.zero) {
      _started = true;
      if (played.add(episode!.id)) _notify();
    }
  }

  /// Called at short intervals. Count advancing playback time, not seek distance,
  /// pause time, buffering time or time spent resolving/opening media.
  void observePlayback(
    List<Episode> episodes,
    Duration duration, {
    required bool buffering,
  }) {
    final now = clock(), position = engine.position;
    final previous = _sampleAt;
    final delta = position - _samplePosition;
    _sampleAt = now;
    _samplePosition = position;
    if (_closed ||
        busy ||
        buffering ||
        !engine.playing ||
        selected == null ||
        error != null) {
      _sampleAt = null;
      return;
    }
    if (previous != null) {
      final elapsed = now.difference(previous);
      if (elapsed > Duration.zero &&
          elapsed <= const Duration(seconds: 1) &&
          delta > Duration.zero &&
          delta.inMilliseconds <= elapsed.inMilliseconds * rate + 1000) {
        _watched += elapsed;
      }
    }
    if (_prefetchAttempted ||
        _watched < const Duration(seconds: 5) ||
        duration <= Duration.zero ||
        position >= duration ||
        (duration - position).inMilliseconds / rate > 60000) {
      return;
    }
    final index = episodes.indexWhere((e) => e.id == episode?.id);
    if (index < 0) return;
    final next = episodes.skip(index + 1).where((e) => !e.disabled).firstOrNull;
    if (next == null) return;
    _prefetchAttempted = true;
    prefetch.start(next.id);
  }

  /// Only a started, successfully opened episode may advance on native EOF.
  Future<void> completeEpisode(List<Episode> episodes) async {
    if (_closed || busy || !_started || selected == null || error != null) {
      return;
    }
    _started = false;
    final index = episodes.indexWhere((value) => value.id == episode?.id);
    if (index < 0) return;
    for (final next in episodes.skip(index + 1)) {
      if (!next.disabled) {
        await selectEpisode(next);
        return;
      }
    }
  }

  void reportDecoderError() {
    if (!_closed) {
      error = '播放失败，请重试或切换清晰度。';
      _notify();
    }
  }

  Future<void> _run(Future<void> Function() action) {
    if (_closed || busy) return Future.value();
    busy = true;
    error = null;
    _notify();
    final future = () async {
      try {
        await action();
      } catch (e) {
        if (!_closed) error = friendlyError(e);
      } finally {
        busy = false;
        _notify();
      }
    }();
    _operation = future;
    return future;
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    prefetch.discard();
    // Stop immediately, then wait for any in-flight mutation before disposal.
    try {
      await engine.stop();
    } catch (_) {
      /* Still release native resources. */
    }
    await _operation;
    try {
      await engine.close();
    } finally {
      super.dispose();
    }
  }
}
