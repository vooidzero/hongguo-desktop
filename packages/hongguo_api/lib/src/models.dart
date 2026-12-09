class SeriesSummary {
  const SeriesSummary({
    required this.id,
    required this.title,
    this.description = '',
    this.coverUrl,
    this.episodeCount = 0,
  });
  final String id, title, description;
  final Uri? coverUrl;
  final int episodeCount;
}

class SearchPage {
  SearchPage(
    Iterable<SeriesSummary> items, {
    required this.hasMore,
    required this.nextOffset,
  }) : items = List.unmodifiable(items);
  final List<SeriesSummary> items;
  final bool hasMore;
  final int? nextOffset;
}

class Episode {
  const Episode({
    required this.id,
    required this.number,
    required this.title,
    required this.duration,
    required this.disabled,
    required this.vertical,
  });
  final String id, title;
  final int number;
  final Duration duration;
  final bool disabled, vertical;
}

class Season {
  const Season({
    required this.seriesId,
    required this.index,
    required this.title,
    required this.episodeCount,
  });
  final String seriesId, title;
  final int index, episodeCount;
}

class SeriesDetail {
  SeriesDetail({
    required this.summary,
    required Iterable<Episode> episodes,
    required this.status,
    required this.heat,
    required this.rightText,
    required Iterable<String> infoLabels,
    required this.seasonIndex,
    required this.albumId,
  }) : episodes = List.unmodifiable(episodes),
       infoLabels = List.unmodifiable(infoLabels);
  final SeriesSummary summary;
  final List<Episode> episodes;
  final int status, heat, seasonIndex;
  final String rightText;
  final String? albumId;
  final List<String> infoLabels;
}

class VideoStream {
  const VideoStream({
    required this.url,
    required this.backupUrl,
    required this.definition,
    required this.codec,
    required this.width,
    required this.height,
    required this.bitrate,
    required this.protected,
    required this.dash,
    required this.hls,
    required this.encryption,
    this.keyMaterial = '',
  });
  final Uri url;
  final Uri? backupUrl;
  final String definition, codec, encryption;

  /// Wrapped per-rendition material; memory only, excluded from diagnostics.
  final String keyMaterial;
  final int width, height, bitrate;
  final bool protected, dash, hls;

  // This is a negotiation hint, not proof of successful hardware decoding.
  bool get codecSupported => const [
    'h264',
    'avc',
    'avc1',
    'h265',
    'hevc',
    'bytevc1',
  ].contains(codec.toLowerCase());
  @override
  String toString() => 'VideoStream($definition, $codec, protected=$protected)';
}

class Playback {
  Playback({
    required this.episodeId,
    required this.duration,
    required Iterable<VideoStream> streams,
    required this.expiresAt,
    required this.audioUrl,
  }) : streams = List.unmodifiable(streams);
  final String episodeId;
  final Duration duration;
  final List<VideoStream> streams;
  final DateTime? expiresAt;
  final Uri? audioUrl;

  /// Highest *clear* compatible stream. Protected streams require a later
  /// playback adapter and must never be silently treated as directly playable.
  VideoStream? get highestClearStream {
    for (final stream in streams) {
      if (!stream.protected && stream.codecSupported) return stream;
    }
    return null;
  }
}

class EpisodeComment {
  const EpisodeComment({
    required this.id,
    required this.text,
    required this.nickname,
    this.createdAt,
    this.likes = 0,
    this.replyCount = 0,
    this.images = const [],
  });
  final String id, text, nickname;
  final DateTime? createdAt;
  final int likes;
  final int replyCount;
  final List<CommentImage> images;
}

class CommentImage {
  const CommentImage({required this.thumbnail, required this.original});
  final Uri thumbnail, original;
}

class CommentPage {
  const CommentPage({
    required this.items,
    required this.cursor,
    required this.hasMore,
  });
  final List<EpisodeComment> items;
  final String cursor;
  final bool hasMore;
}

class Danmaku {
  const Danmaku({required this.id, required this.text, required this.offsetMs});
  final String id;
  final String text;
  final int offsetMs;
}

class DanmakuPage {
  const DanmakuPage({
    required this.items,
    required this.nextMs,
    required this.cursor,
    required this.hasMore,
  });
  final List<Danmaku> items;
  final int nextMs;
  final String cursor;
  final bool hasMore;
}
