import 'dart:async';
import 'package:hongguo_api/hongguo_api.dart';

/// A single in-memory next-episode request. No media downloads or persistence.
class PlaybackPrefetch {
  PlaybackPrefetch(this.resolve, this.clock);
  final Future<Playback> Function(String) resolve;
  final DateTime Function() clock;
  String? _id;
  Future<_Prefetched?>? _pending;
  Timer? _expiry;
  int _generation = 0;

  void start(String id) {
    discard();
    final generation = _generation;
    _id = id;
    final requestedAt = clock();
    _pending = () async {
      try {
        final playback = await resolve(id);
        if (generation != _generation || playback.episodeId != id) return null;
        var expires = requestedAt.add(const Duration(minutes: 3));
        if (playback.expiresAt != null &&
            playback.expiresAt!.isBefore(expires)) {
          expires = playback.expiresAt!;
        }
        final media = <PreparedMedia>[];
        for (final stream in playback.streams) {
          try {
            media.add(prepareMedia(stream));
          } on MediaException {
            /* Unsupported rendition. */
          }
        }
        if (media.isEmpty || !expires.isAfter(clock())) return null;
        _expiry = Timer(expires.difference(clock()), discard);
        return _Prefetched(media, expires);
      } catch (_) {
        // Speculative failures must never affect current playback.
        return null;
      }
    }();
  }

  Future<List<PreparedMedia>?> take(String id) async {
    if (_id != id) {
      discard();
      return null;
    }
    final generation = _generation;
    final result = await _pending;
    if (generation != _generation) return null;
    discard();
    if (result == null ||
        result.expires.difference(clock()) < const Duration(seconds: 15)) {
      return null;
    }
    return result.media;
  }

  void discard() {
    _generation++;
    _expiry?.cancel();
    _expiry = null;
    _id = null;
    _pending = null;
  }
}

class _Prefetched {
  const _Prefetched(this.media, this.expires);
  final List<PreparedMedia> media;
  final DateTime expires;
}
