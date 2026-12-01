import 'dart:io';
import 'dart:convert';
import 'package:hongguo_api/hongguo_api.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2 || args.length > 3) {
    stderr.writeln(
      'Usage: dart run bin/probe_catalog.dart <profile-path> <keyword> [--playback]',
    );
    exitCode = 64;
    return;
  }
  final transport = _ProbeTransport();
  var stage = 'search';
  try {
    final client = HongguoClient(
      transport: transport,
      store: FileProfileStore(File(args[0])),
    );
    final page = await client.search(args[1]);
    stdout.writeln(
      jsonEncode({
        'stage': stage,
        'results': page.items.length,
        'hasMore': page.hasMore,
      }),
    );
    if (page.items.isEmpty) return;
    stage = 'detail';
    final detail = await client.getSeries(page.items.first.id);
    stdout.writeln(
      jsonEncode({
        'stage': stage,
        'title': detail.summary.title,
        'episodes': detail.episodes.length,
        'season': detail.seasonIndex,
      }),
    );
    stage = 'seasons';
    final seasons = await client.getSeasons(detail.summary.id);
    stdout.writeln(
      jsonEncode({
        'stage': stage,
        'seasons': [
          for (final season in seasons)
            {
              'index': season.index,
              'title': season.title,
              'episodes': season.episodeCount,
            },
        ],
      }),
    );
    if (seasons.length > 1) {
      final other = seasons.firstWhere((s) => s.seriesId != detail.summary.id);
      final otherDetail = await client.getSeries(other.seriesId);
      stdout.writeln(
        jsonEncode({
          'stage': 'other-season-detail',
          'season': otherDetail.seasonIndex,
          'episodes': otherDetail.episodes.length,
        }),
      );
    }
    if (args.length == 3 && args[2] == '--playback') {
      stage = 'playback';
      final episode = detail.episodes.firstWhere((e) => !e.disabled);
      final playback = await client.resolvePlayback(episode.id);
      stdout.writeln(
        jsonEncode({
          'stage': stage,
          'episode': episode.number,
          'streams': [
            for (final s in playback.streams)
              {
                'definition': s.definition,
                'codec': s.codec,
                'protected': s.protected,
              },
          ],
          'clearCandidate': playback.highestClearStream?.definition,
        }),
      );
    }
  } on ApiException catch (e) {
    stderr.writeln('$stage: $e');
    exitCode = 1;
  } catch (e) {
    // Raw URLs, signing headers and device profiles must not appear in logs.
    stderr.writeln('$stage failed (${e.runtimeType}).');
    exitCode = 1;
  } finally {
    transport.close();
  }
}

/// Log route outcomes only: never query strings, headers or response payloads.
class _ProbeTransport implements ApiTransport {
  final _inner = HttpApiTransport();

  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    final response = await _inner.send(
      method,
      uri,
      headers: headers,
      body: body,
    );
    if (uri.path == Protocol.playbackPath ||
        uri.path == Protocol.legacyPlaybackPath) {
      stdout.writeln(
        jsonEncode({
          'stage': 'playback-request',
          'route': uri.path == Protocol.playbackPath ? 'v5' : 'legacy',
          'status': response.statusCode,
          'bytes': response.body.length,
        }),
      );
    }
    return response;
  }

  void close() => _inner.close();
}
