import 'dart:convert';
import 'dart:typed_data';

import 'errors.dart';
import 'models.dart';
import 'transport.dart';

Map<String, dynamic> _object(Object? value) {
  if (value is Map<String, dynamic>) return value;
  throw const ApiException(ApiErrorKind.invalidResponse);
}

Map<String, dynamic> _optionalObject(Object? value) =>
    value == null ? {} : _object(value);
String _text(Object? value) => value is String
    ? value.trim()
    : value is num
    ? '$value'
    : '';
int _int(Object? value) =>
    value is num ? value.toInt() : int.tryParse(_text(value)) ?? 0;
bool _bool(Object? value) =>
    value == true || value == 1 || value == '1' || value == 'true';
List<dynamic> _list(Object? value) {
  if (value == null) return [];
  if (value is List) return value;
  if (value is Map<String, dynamic>) return [value];
  throw const ApiException(ApiErrorKind.invalidResponse);
}

String _first(Iterable<Object?> values) =>
    values.map(_text).firstWhere((s) => s.isNotEmpty, orElse: () => '');
Uri? _url(Object? input) {
  var text = _text(input);
  if (text.isEmpty) return null;
  if (!text.startsWith('https://') && !text.startsWith('http://')) {
    try {
      text = utf8.decode(base64.decode(base64.normalize(text)));
    } catch (_) {
      return null;
    }
  }
  final uri = Uri.tryParse(text.trim());
  return uri != null &&
          const ['http', 'https'].contains(uri.scheme) &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}

Map<String, dynamic> _envelope(List<int> bytes) =>
    decodeResponse(ApiResponse(200, Uint8List.fromList(bytes)));

CommentPage parseComments(List<int> bytes, {String currentCursor = '0'}) =>
    _parseDiscussion(bytes, currentCursor: currentCursor, replies: false);

DanmakuPage parseDanmaku(List<int> bytes) {
  final data = _object(_envelope(bytes)['data']);
  final info = _object(data['common_list_info']);
  final rows = data['data_list'];
  if (rows is! List) throw const ApiException(ApiErrorKind.invalidResponse);
  final items = <Danmaku>[];
  for (final row in rows) {
    final comment = _optionalObject(_object(row)['comment']);
    final offset = _optionalObject(comment['expand'])['offset_time'];
    final ms = int.tryParse(_text(offset));
    final content = _optionalObject(
      _optionalObject(comment['common'])['content'],
    );
    final text = _text(content['text']);
    if (ms == null || ms < 0 || text.isEmpty) continue;
    items.add(
      Danmaku(id: _text(comment['comment_id']), text: text, offsetMs: ms),
    );
  }
  items.sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
  return DanmakuPage(
    items: items,
    nextMs: _int(
      _optionalObject(data['extra'])['next_query_danmaku_list_time'],
    ),
    cursor: _text(info['cursor']),
    hasMore: _bool(info['has_more']),
  );
}

CommentPage parseReplies(List<int> bytes, {String currentCursor = '0'}) =>
    _parseDiscussion(bytes, currentCursor: currentCursor, replies: true);

CommentPage _parseDiscussion(
  List<int> bytes, {
  required String currentCursor,
  required bool replies,
}) {
  final data = _object(_envelope(bytes)['data']);
  final info = _object(
    data[replies ? 'comment_list_info' : 'common_list_info'],
  );
  final rows = data[replies ? 'reply_list' : 'data_list'];
  if (rows is! List) {
    throw const ApiException(ApiErrorKind.invalidResponse);
  }
  final items = <EpisodeComment>[];
  for (final row in rows) {
    final object = _object(row);
    final comment = replies
        ? _object(object['reply'] ?? object)
        : _optionalObject(object['comment']);
    final common = _optionalObject(comment['common'] ?? comment['Common']);
    final content = _optionalObject(common['content']);
    final base = _optionalObject(
      _optionalObject(common['user_info'])['base_info'],
    );
    final id = _text(comment[replies ? 'reply_id' : 'comment_id']);
    final text = _text(content['text']);
    final images = <CommentImage>[];
    for (final value in _list(
      _optionalObject(content['image_data_list'])['image_data'],
    )) {
      final image = _object(value);
      final original =
          _url(image['expand_web_url']) ??
          _url(image['web_url']) ??
          _url(image['web_uri']);
      if (original != null) {
        images.add(
          CommentImage(
            thumbnail: _url(image['web_uri']) ?? original,
            original: original,
          ),
        );
      }
    }
    if (id.isEmpty || (text.isEmpty && images.isEmpty)) continue;
    final timestamp = _int(common['create_timestamp']);
    items.add(
      EpisodeComment(
        id: id,
        text: text,
        nickname: _text(base['user_name']),
        createdAt: timestamp > 0 && timestamp < 8640000000000
            ? DateTime.fromMillisecondsSinceEpoch(timestamp * 1000, isUtc: true)
            : null,
        likes: _int(_optionalObject(comment['stat'])['digg_count']),
        replyCount: replies
            ? 0
            : _int(_optionalObject(comment['stat'])['reply_count']),
        images: images,
      ),
    );
  }
  final cursor = _text(info['cursor']);
  return CommentPage(
    items: items,
    cursor: cursor,
    hasMore:
        _bool(info['has_more']) && cursor.isNotEmpty && cursor != currentCursor,
  );
}

SeriesSummary _summary(Map<String, dynamic> value, {String? id}) =>
    SeriesSummary(
      id: id ?? _first([value['series_id_str'], value['series_id']]),
      title: _text(value['series_title']),
      description: _text(value['series_intro']),
      coverUrl: _url(value['series_cover']),
      episodeCount: _int(value['episode_cnt']),
    );

SearchPage parseSearch(List<int> bytes, {int currentOffset = 0}) {
  final root = _envelope(bytes);
  final tabs = root['search_tabs'];
  if (tabs is! List) throw const ApiException(ApiErrorKind.invalidResponse);
  for (final tabValue in tabs) {
    final tab = _object(tabValue);
    if (_int(tab['tab_type']) != 11) continue;
    final results = <String, SeriesSummary>{};
    for (final rowValue in _list(tab['data'])) {
      for (final cardValue in _list(_object(rowValue)['video_data'])) {
        final card = _object(cardValue);
        final detail = _optionalObject(card['video_detail']);
        final id = _first([card['series_id_str'], card['series_id']]);
        final summary = _summary(detail, id: id);
        if (summary.id.isNotEmpty && summary.title.isNotEmpty) {
          results.putIfAbsent(summary.id, () => summary);
        }
        for (final nested in _list(detail['video_detail_list'])) {
          final summary = _summary(_object(nested));
          if (summary.id.isNotEmpty && summary.title.isNotEmpty) {
            results.putIfAbsent(summary.id, () => summary);
          }
        }
      }
    }
    final more = _bool(tab['has_more']);
    final offset = _int(tab['next_offset']);
    if (more && offset <= currentOffset) {
      // Refuse a cursor loop instead of continuously requesting the same page.
      throw const ApiException(ApiErrorKind.invalidResponse);
    }
    return SearchPage(
      results.values,
      hasMore: more,
      nextOffset: more ? offset : null,
    );
  }
  throw const ApiException(ApiErrorKind.invalidResponse);
}

List<Season> parseSeasons(List<int> bytes) {
  final root = _envelope(bytes);
  if (root['data'] is! List) {
    throw const ApiException(ApiErrorKind.invalidResponse);
  }
  final seasons = <String, Season>{};
  for (final cell in _list(root['data']).map(_object)) {
    if (_int(cell['show_type']) != 547) continue;
    for (final row in _list(cell['video_data']).map(_object)) {
      final id = _first([row['series_id_str'], row['series_id']]);
      if (id.isEmpty) continue;
      seasons.putIfAbsent(
        id,
        () => Season(
          seriesId: id,
          index: _int(row['season_index']),
          title: _text(row['title']),
          episodeCount: _int(row['episode_cnt']),
        ),
      );
    }
  }
  return seasons.values.toList()..sort((a, b) => a.index.compareTo(b.index));
}

SeriesDetail parseSeries(List<int> bytes) {
  final value = _object(_object(_envelope(bytes)['data'])['video_data']);
  var summary = _summary(value);
  if (summary.id.isEmpty || summary.title.isEmpty) {
    throw const ApiException(ApiErrorKind.invalidResponse);
  }
  final rows = _list(value['video_list']).map(_object).toList();
  final shift =
      rows.any((e) => e.containsKey('vid_index') && _int(e['vid_index']) == 0)
      ? 1
      : 0;
  final episodes = <String, Episode>{};
  final sharedTitle =
      rows.length > 1 && rows.map((e) => _text(e['title'])).toSet().length == 1;
  for (final row in rows) {
    final id = _text(row['vid']);
    final number = _int(row['vid_index']) + shift;
    if (id.isEmpty || number < 1 || !row.containsKey('vid_index')) {
      throw const ApiException(ApiErrorKind.invalidResponse);
    }
    var title = _text(row['title']);
    if (title.isEmpty || title == summary.description || sharedTitle) {
      title = '第$number集';
    }
    episodes.putIfAbsent(
      id,
      () => Episode(
        id: id,
        number: number,
        title: title,
        duration: Duration(seconds: _int(row['duration'])),
        disabled: _bool(row['disable_play']),
        vertical: _bool(row['vertical']),
      ),
    );
  }
  final sorted = episodes.values.toList()
    ..sort((a, b) => a.number.compareTo(b.number));
  if (summary.episodeCount == 0) {
    summary = SeriesSummary(
      id: summary.id,
      title: summary.title,
      description: summary.description,
      coverUrl: summary.coverUrl,
      episodeCount: sorted.length,
    );
  }
  final album = _text(value['related_album_id']);
  return SeriesDetail(
    summary: summary,
    episodes: sorted,
    status: _int(value['series_status']),
    heat: _int(value['hot_score']),
    rightText: _text(value['episode_right_text']),
    seasonIndex: _int(value['season_index']),
    albumId: album.isEmpty ? null : album,
    infoLabels: _list(
      value['secondary_infos'],
    ).map((e) => _text(_object(e)['content'])).where((s) => s.isNotEmpty),
  );
}

Playback parsePlayback(List<int> bytes, String episodeId) {
  final data = _object(_envelope(bytes)['data']);
  var entry = data.containsKey('1004') ? _object(data['1004']) : data;
  if (!entry.containsKey('video_model')) entry = _object(entry[episodeId]);
  var rawModel = entry['video_model'];
  if (rawModel is String) {
    try {
      rawModel = jsonDecode(rawModel);
    } catch (_) {
      throw const ApiException(ApiErrorKind.invalidResponse);
    }
  }
  final model = _object(rawModel);
  final representations = <Map<String, dynamic>>[];
  final videoList = model['video_list'];
  if (videoList is Map<String, dynamic>) {
    for (final entry in videoList.entries) {
      representations.add({'definition': entry.key, ..._object(entry.value)});
    }
  } else {
    representations.addAll(_list(videoList).map(_object));
  }
  Uri? audio;
  if (representations.isEmpty) {
    final dynamicVideo = _optionalObject(model['dynamic_video']);
    representations.addAll(
      _list(dynamicVideo['dynamic_video_list']).map(_object),
    );
    final audioTracks = _list(dynamicVideo['dynamic_audio_list']);
    if (audioTracks.isNotEmpty) {
      audio = _url(_object(audioTracks.first)['main_url']);
    }
  }
  final streams = <VideoStream>[];
  for (final item in representations) {
    final meta = {...item, ..._optionalObject(item['video_meta'])};
    final urls = [
      item['main_url'],
      item['backup_url'],
      item['backup_url_1'],
      item['backup_url_2'],
    ].map(_url).whereType<Uri>().toSet().toList();
    if (urls.isEmpty) continue;
    final infoValue = item['encrypt_info'];
    final info = infoValue is Map<String, dynamic>
        ? infoValue
        : <String, dynamic>{};
    final method = _first([
      info['encryption_method'],
      item['encryption_method'],
    ]);
    final protected =
        _bool(item['encrypt']) ||
        _bool(info['encrypt']) ||
        method.isNotEmpty ||
        [
          item['spade_a'],
          item['kid'],
          item['gear_des_key'],
          info['kid'],
          info['spade_a'],
        ].any((v) => _text(v).isNotEmpty) ||
        (infoValue != null &&
            infoValue is! Map &&
            infoValue != false &&
            infoValue != '') ||
        (item['check_info'] != null && item['check_info'] != false);
    streams.add(
      VideoStream(
        url: urls.first,
        backupUrl: urls.length > 1 ? urls[1] : null,
        definition: _text(meta['definition']),
        codec: _text(meta['codec_type']),
        width: _int(meta['vwidth']),
        height: _int(meta['vheight']),
        bitrate: _int(meta['bitrate']),
        protected: protected,
        encryption: method,
        keyMaterial: _first([info['spade_a'], item['spade_a']]),
        dash: _text(meta['vtype']).toLowerCase() == 'dash',
        hls:
            _bool(item['hls']) ||
            _text(item['m3u8']).isNotEmpty ||
            _text(meta['vtype']) == 'm3u8',
      ),
    );
  }
  if (streams.isEmpty) throw const ApiException(ApiErrorKind.invalidResponse);
  streams.sort((a, b) {
    final pixels = (b.width * b.height).compareTo(a.width * a.height);
    return pixels == 0 ? b.bitrate.compareTo(a.bitrate) : pixels;
  });
  final expiry = [
    model['url_expire'],
    model['expire_time'],
    entry['url_expire'],
    entry['expire_time'],
    data['expire_time'],
  ].map(_int).firstWhere((v) => v > 0, orElse: () => 0);
  return Playback(
    episodeId: episodeId,
    duration: Duration(
      milliseconds: ((num.tryParse(_text(model['video_duration'])) ?? 0) * 1000)
          .round(),
    ),
    streams: streams,
    expiresAt: expiry == 0
        ? null
        : DateTime.fromMillisecondsSinceEpoch(expiry * 1000, isUtc: true),
    audioUrl: audio,
  );
}
