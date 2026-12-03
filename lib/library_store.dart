import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:path_provider/path_provider.dart';

class SeasonRecord {
  SeasonRecord({
    required this.id,
    required this.title,
    required this.season,
    required this.total,
    this.cover,
    this.favoriteAt,
    this.watchedAt,
    this.lastId,
    this.lastNumber,
    Set<String>? played,
  }) : played = played ?? {};
  final String id;
  String title;
  int season, total;
  String? cover, lastId;
  int? favoriteAt, watchedAt, lastNumber;
  final Set<String> played;
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'season': season,
    'total': total,
    'cover': cover,
    'favoriteAt': favoriteAt,
    'watchedAt': watchedAt,
    'lastId': lastId,
    'lastNumber': lastNumber,
    'played': played.toList(),
  };
  factory SeasonRecord.fromJson(Map<String, dynamic> j) => SeasonRecord(
    id: j['id'] as String,
    title: j['title'] as String,
    season: j['season'] as int,
    total: j['total'] as int,
    cover: j['cover'] as String?,
    favoriteAt: j['favoriteAt'] as int?,
    watchedAt: j['watchedAt'] as int?,
    lastId: j['lastId'] as String?,
    lastNumber: j['lastNumber'] as int?,
    played: (j['played'] as List).cast<String>().toSet(),
  );
}

/// Small personal library; no media, playback URLs, keys or second offsets.
/// Writes are serialized and replaced via a flushed temporary file.
class LibraryStore extends ChangeNotifier {
  LibraryStore({this.file});
  File? file;
  final _records = <String, SeasonRecord>{};
  bool ready = false;
  String? error;
  Future<void> _writes = Future.value();
  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  SeasonRecord? record(String id) => _records[id];
  List<SeasonRecord> get history =>
      _records.values.where((r) => r.watchedAt != null).toList()
        ..sort((a, b) => b.watchedAt!.compareTo(a.watchedAt!));
  List<SeasonRecord> get favorites =>
      _records.values.where((r) => r.favoriteAt != null).toList()
        ..sort((a, b) => b.favoriteAt!.compareTo(a.favoriteAt!));
  Future<void> load() async {
    try {
      file ??= File(
        '${(await getApplicationSupportDirectory()).path}/library.json',
      );
      final loaded = <String, SeasonRecord>{};
      if (await file!.exists()) {
        final json =
            jsonDecode(await file!.readAsString()) as Map<String, dynamic>;
        if (json['version'] != 1) {
          throw const FormatException('Unsupported library');
        }
        for (final value in json['seasons'] as List) {
          final record = SeasonRecord.fromJson(value as Map<String, dynamic>);
          loaded[record.id] = record;
        }
      }
      _records
        ..clear()
        ..addAll(loaded);
      ready = true;
      error = null;
    } catch (_) {
      ready = false;
      error = '无法读取收藏和历史，原文件已保留。请检查存储目录后重试。';
    }
    _notify();
  }

  SeasonRecord _update(SeriesDetail detail) {
    final s = detail.summary;
    final record = _records.putIfAbsent(
      s.id,
      () => SeasonRecord(
        id: s.id,
        title: s.title,
        season: detail.seasonIndex,
        total: s.episodeCount,
      ),
    );
    record
      ..title = s.title
      ..season = detail.seasonIndex
      ..total = s.episodeCount > 0 ? s.episodeCount : detail.episodes.length
      ..cover = s.coverUrl?.toString();
    return record;
  }

  Future<void> toggleFavorite(SeriesDetail detail) async {
    if (!ready) return;
    final record = _update(detail);
    record.favoriteAt = record.favoriteAt == null
        ? DateTime.now().microsecondsSinceEpoch
        : null;
    await _save();
  }

  Future<void> markPlayed(SeriesDetail detail, Episode episode) async {
    if (!ready) return;
    final record = _update(detail);
    record
      ..lastId = episode.id
      ..lastNumber = episode.number
      ..watchedAt = DateTime.now().microsecondsSinceEpoch;
    record.played.add(episode.id);
    await _save();
  }

  Future<void> retrySave() => ready ? _save() : load();
  Future<void> _save() {
    final snapshot = jsonEncode({
      'version': 1,
      'seasons': _records.values.map((r) => r.toJson()).toList(),
    });
    _notify();
    _writes = _writes.then((_) async {
      try {
        await file!.parent.create(recursive: true);
        final temp = File('${file!.path}.tmp');
        await temp.writeAsString(snapshot, flush: true);
        await temp.rename(file!.path);
        error = null;
      } catch (_) {
        error = '收藏和历史尚未保存到磁盘，请检查可用空间或目录权限后重试。';
      }
      _notify();
    });
    return _writes;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
