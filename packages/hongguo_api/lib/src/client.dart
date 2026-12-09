import 'dart:math';
import 'dart:convert';
import 'device.dart';
import 'models.dart';
import 'parser.dart';
import 'registration.dart';
import 'requests.dart';
import 'transport.dart';
import 'signing/signer.dart';
import 'signing/legacy.dart';
import 'signing/primitives.dart' show helios;
import 'errors.dart';

/// Owned by the caller; close the supplied HTTP transport when no longer needed.
class HongguoClient {
  HongguoClient({
    required this.transport,
    required ProfileStore store,
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now,
       session = AnonymousSession(
         transport: transport,
         store: store,
         clock: clock,
       ),
       signer = RequestSigner(clock: clock);
  final ApiTransport transport;
  final AnonymousSession session;
  final RequestSigner signer;
  final DateTime Function() clock;
  final Random _random = Random.secure();

  Future<SearchPage> search(
    String keyword, {
    DramaKind kind = DramaKind.comic,
    int offset = 0,
    int count = 20,
  }) async {
    if (keyword.trim().isEmpty || offset < 0 || count < 1 || count > 100) {
      throw ArgumentError('Invalid search options');
    }
    final profile = await session.ensureRegistered();
    final response = await _send(
      profile,
      Protocol.searchPath,
      searchQuery(profile, keyword, kind: kind, offset: offset, count: count),
    );
    return parseSearch(response.body, currentOffset: offset);
  }

  Future<SeriesDetail> getSeries(String seriesId) async {
    final body = seriesBody(seriesId);
    final profile = await session.ensureRegistered();
    final response = await _send(
      profile,
      Protocol.seriesPath,
      deviceQuery(profile),
      body: body,
    );
    return parseSeries(response.body);
  }

  Future<Playback> resolvePlayback(String episodeId) async {
    final body = playbackBody(episodeId);
    final profile = await session.ensureRegistered();
    ApiResponse response;
    try {
      response = await _send(
        profile,
        Protocol.playbackPath,
        playbackQuery(profile),
        body: body,
        playback: true,
      );
    } on ApiException catch (error) {
      final routeUnavailable =
          error.kind == ApiErrorKind.http &&
          (error.statusCode == 404 || error.statusCode == 405);
      if (error.kind != ApiErrorKind.emptyResponse && !routeUnavailable) {
        rethrow;
      }
      // One compatibility fallback, same session. Never replace devices or
      // retry rate limits/authentication/challenge failures automatically.
      final legacyBody = utf8.encode(
        jsonEncode({
          'video_id': episodeId,
          'biz_param': {
            'video_id_type': 0,
            'need_all_video_definition': true,
            'video_platform': 3,
          },
        }),
      );
      response = await _send(
        profile,
        Protocol.legacyPlaybackPath,
        deviceQuery(profile),
        body: legacyBody,
        legacy: true,
      );
    }
    return parsePlayback(response.body, episodeId);
  }

  Future<List<Season>> getSeasons(String seriesId) async {
    seriesBody(seriesId); // Same ID validation as detail requests.
    final profile = await session.ensureRegistered();
    final response = await _send(profile, '/reading/bookapi/plan/v1/', [
      ...deviceQuery(profile),
      ('book_id', seriesId),
      ('from', 'single_col_same_ip_series'),
      ('scene', '10'),
      ('session_uuid', profile.requestId),
      ('user_is_login', '0'),
      ('filter_ids', seriesId),
    ]);
    return parseSeasons(response.body);
  }

  Future<CommentPage> getComments(
    String seriesId,
    String episodeId, {
    String cursor = '0',
  }) async {
    seriesBody(seriesId);
    playbackBody(episodeId);
    if (cursor.length > 4000) throw ArgumentError('Invalid comment cursor');
    final profile = await session.ensureRegistered();
    final response = await _send(
      profile,
      '/novel/commentapi/comment/list/$episodeId/v1/',
      [
        ...deviceQuery(profile),
        ('comment_source', '4'),
        ('server_channel', '18'),
        ('group_id', episodeId),
        ('group_type', '30'),
        ('comment_type', '4'),
        ('sort', '1'),
        ('need_count', 'true'),
        ('book_id', seriesId),
        ('req_type', '0'),
        (
          'business_param',
          jsonEncode({'need_count': true, 'book_id': seriesId, 'req_type': 0}),
        ),
        ('count', '20'),
        ('cursor', cursor),
        ('compliance_status', '0'),
      ],
    );
    return parseComments(response.body, currentCursor: cursor);
  }

  Future<CommentPage> getReplies(
    String seriesId,
    String episodeId,
    String commentId, {
    String cursor = '0',
  }) async {
    seriesBody(seriesId);
    if (!RegExp(r'^[1-9][0-9]{0,24}$').hasMatch(episodeId) ||
        !RegExp(r'^[1-9][0-9]{0,24}$').hasMatch(commentId) ||
        cursor.length > 4000) {
      throw ArgumentError('Invalid reply parameters');
    }
    final profile = await session.ensureRegistered();
    final response = await _send(
      profile,
      '/novel/commentapi/reply/list/$commentId/v1/',
      deviceQuery(profile),
      body: utf8.encode(
        jsonEncode({
          'comment_source': 504,
          'server_channel': 18,
          'comment_id': commentId,
          'comment_type': 4,
          'group_id': episodeId,
          'group_type': 30,
          'business_param': {'need_count': true, 'book_id': seriesId},
          'count': 10,
          'cursor': cursor,
          'aid': 8662,
          'compliance_status': 0,
        }),
      ),
      extraHeaders: {'comment-source': '504', 'server-channel': '18'},
    );
    return parseReplies(response.body, currentCursor: cursor);
  }

  Future<DanmakuPage> getDanmaku(
    String seriesId,
    String episodeId, {
    required int startMs,
    required int durationMs,
    String cursor = '',
  }) async {
    seriesBody(seriesId);
    playbackBody(episodeId);
    if (startMs < 0 || durationMs < 0 || cursor.length > 4000) {
      throw ArgumentError('Invalid danmaku window');
    }
    final profile = await session.ensureRegistered();
    final response = await _send(
      profile,
      '/novel/commentapi/comment/list/$episodeId/v1/',
      deviceQuery(profile),
      body: utf8.encode(
        jsonEncode({
          'aid': 8662,
          'comment_source': 601,
          'server_channel': 1000,
          'comment_type': 20,
          'compliance_status': 0,
          'count': 90,
          'cursor': cursor,
          'group_id': episodeId,
          'group_type': 30,
          'sort': 1,
          'business_param': {
            'book_id': seriesId,
            'start_offset_time': startMs,
            'playlet_item_duration': durationMs > 0 ? durationMs : 3600000,
            'need_danmaku_guide_type': [1, 3, 4, 2],
          },
        }),
      ),
      extraHeaders: {'comment-source': '601', 'server-channel': '1000'},
    );
    return parseDanmaku(response.body);
  }

  Future<ApiResponse> _send(
    DeviceProfile p,
    String path,
    List<QueryPair> query, {
    List<int>? body,
    bool playback = false,
    bool legacy = false,
    Map<String, String> extraHeaders = const {},
  }) async {
    final signed = signer.sign(query, body: body, playback: playback);
    final now = clock().millisecondsSinceEpoch;
    final headers = <String, String>{
      ...signed.headers,
      ...extraHeaders,
      'User-Agent': playback
          ? Protocol.userAgent.replaceFirst('/73932', '/74332')
          : Protocol.userAgent,
      'x-ss-dp': '8662',
      'lc': '101',
      'x-reading-request': '$now-${_random.nextInt(1 << 31)}',
      if (p.cookies['ttreq']?.isNotEmpty == true)
        'Cookie':
            'passport_csrf_token=; passport_csrf_token_default=; store-region=${p.cookies['store-region'] ?? ''}; store-region-src=${p.cookies['store-region-src'] ?? ''}; install_id=${p.installId}; ttreq=${p.cookies['ttreq']}',
      if (playback) ...{
        'Accept': 'application/json; charset=utf-8,application/x-protobuf',
        'x-xs-from-web': '0',
        'Content-Encoding': 'gzip',
      },
    };
    if (legacy) {
      final timestamp = int.parse(headers['x-khronos']!);
      // Upstream PR #25 reports that the legacy route now requires Medusa.
      // Keep the same device-shaped signature (status 369) as catalog requests.
      headers['x-argus'] = argus(
        signed.query,
        body,
        timestamp,
        _random.nextInt(1 << 32),
      );
      headers['x-ladon'] = helios(
        timestamp,
        _random.nextInt(1 << 32),
        license: '1611921764',
      );
    }
    // Do not run the signed query through queryParameters: field order and
    // percent encoding are part of the signature.
    final uri = Uri.parse('https://${Protocol.apiHost}$path?${signed.query}');
    final response = await transport.send(
      body == null ? 'GET' : 'POST',
      uri,
      headers: headers,
      body: body,
    );
    decodeResponse(response);
    return response;
  }
}
