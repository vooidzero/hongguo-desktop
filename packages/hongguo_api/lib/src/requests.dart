import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'device.dart';

abstract final class Protocol {
  static const version = '7.3.9.32';
  static const packageName = 'com.phoenix.read';
  static const channel = 'xiaomi_8662_64';
  static const apiHost = 'api5-normal-sinfonlinea.fqnovel.com';
  static const registerHost = 'log5-applog-lq.fqnovel.com';
  static const searchPath = '/reading/bookapi/search/tab/v';
  static const seriesPath = '/novel/player/video_detail/v1/';
  static const playbackPath = '/novel/player/multi_video_model/player/v1';
  static const legacyPlaybackPath = '/novel/player/video_model/v1/';
  static const userAgent =
      'com.phoenix.read/73932 (Linux; U; Android 14; zh_CN; 23127PN0CC; Build/UKQ1.230804.001; Cronet/TTNetVersion:8d40f833 2026-03-03 QuicVersion:21ac1950 2025-11-18)';
}

List<QueryPair> playbackQuery(DeviceProfile p) {
  if (!p.isRegistered) throw ArgumentError('Registered device required');
  final common = Map.fromEntries(
    deviceQuery(p).map((e) => MapEntry(e.$1, e.$2)),
  );
  common.addAll({
    'version_code': '74332',
    'version_name': '7.4.3.32',
    'manifest_version_code': '74332',
    'update_version_code': '74332',
    'pv_player': '74332',
    '_rticket': '',
  });
  return [
    for (final key in const [
      'device_platform',
      'os',
      'ssmix',
      '_rticket',
      'cdid',
      'channel',
      'aid',
      'app_name',
      'version_code',
      'version_name',
      'manifest_version_code',
      'update_version_code',
      'resolution',
      'dpi',
      'device_type',
      'device_brand',
      'language',
      'os_api',
      'os_version',
      'ac',
      'host_abi',
      'dragon_device_type',
      'pv_player',
      'compliance_status',
      'need_personal_recommend',
      'player_so_load',
      'is_android_pad_screen',
      'iid',
      'device_id',
    ])
      (key, common[key]!),
  ];
}

List<int> seriesBody(String seriesId) {
  if (!RegExp(r'^[1-9][0-9]{3,24}$').hasMatch(seriesId)) {
    throw ArgumentError('Invalid series id');
  }
  return utf8.encode(
    jsonEncode({
      'series_id': seriesId,
      'biz_param': {
        'caller_scene': 'single_col',
        'detail_page_version': 0,
        'from_video_id': '',
        'need_all_video_definition': false,
        'need_mp4_align': false,
        'source': 4,
        'video_id_type': 1,
      },
    }),
  );
}

enum DramaKind {
  comic('content_type_dynamic_comic'),
  liveAction('content_type_short_play');

  const DramaKind(this.filter);
  final String filter;
}

/// Ordered pairs: sign and send the SAME encoded string, without sorting it.
typedef QueryPair = (String, String);

String encodeQuery(Iterable<QueryPair> pairs) => pairs
    .map((p) => '${Uri.encodeComponent(p.$1)}=${Uri.encodeComponent(p.$2)}')
    .join('&');

List<QueryPair> deviceQuery(DeviceProfile p) {
  if (!p.isRegistered) throw ArgumentError('Registered device required');
  return [
    ('iid', p.installId),
    ('device_id', p.deviceId),
    ('ac', 'wifi'),
    ('channel', Protocol.channel),
    ('aid', '8662'),
    ('app_name', 'novelread'),
    ('cdid', p.cdid),
    ('version_code', '73932'),
    ('version_name', Protocol.version),
    ('device_platform', 'android'),
    ('os', 'android'),
    ('ssmix', 'a'),
    ('device_type', '23127PN0CC'),
    ('device_brand', 'Xiaomi'),
    ('language', 'zh'),
    ('os_api', '34'),
    ('os_version', '14'),
    ('manifest_version_code', '73932'),
    ('resolution', '1200*2670'),
    ('dpi', '460'),
    ('update_version_code', '73932'),
    ('host_abi', 'arm64-v8a'),
    ('dragon_device_type', 'phone'),
    ('pv_player', '73932'),
    ('compliance_status', '0'),
    ('need_personal_recommend', '1'),
    ('player_so_load', '1'),
    ('is_android_pad_screen', '0'),
    ('openudid', p.openUdid),
  ];
}

List<QueryPair> searchQuery(
  DeviceProfile p,
  String keyword, {
  DramaKind kind = DramaKind.comic,
  int offset = 0,
  int count = 20,
}) {
  if (keyword.trim().isEmpty || offset < 0 || count < 1 || count > 100) {
    throw ArgumentError('Invalid search options');
  }
  return [
    ...deviceQuery(p),
    ('query', keyword.trim()),
    ('tab_type', '11'),
    ('count', '$count'),
    ('offset', '$offset'),
    ('use_correct', 'true'),
    ('bookshelf_search_plan', '4'),
    ('search_source', '1'),
    ('tab_name', 'feed'),
    ('bookstore_tab', '16'),
    ('user_is_login', '0'),
    ('selected_items', kind.filter),
  ];
}

/// Codec negotiation matters: level 3 can yield bytevc2, unsupported by mpv.
/// This only builds the body; the V5 signer is a separate implementation step.
Uint8List playbackBody(String episodeId) {
  if (!RegExp(r'^[1-9][0-9]*$').hasMatch(episodeId)) {
    throw ArgumentError('Invalid episode id');
  }
  return Uint8List.fromList(
    gzip.encode(
      utf8.encode(
        jsonEncode({
          'biz_param': {
            'detail_page_version': 0,
            'device_level': 1,
            'disable_digg_stat': false,
            'disable_video_relate_book': false,
            'need_all_video_definition': true,
            'need_mp4_align': false,
            'use_os_player': false,
            'use_server_dns': false,
            'video_platform': 1024,
          },
          'mixed_video_id_map': {
            '1004': [episodeId],
          },
          'dr_scene': 'player',
        }),
      ),
    ),
  );
}
