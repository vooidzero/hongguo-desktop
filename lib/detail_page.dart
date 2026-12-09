import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';
import 'episode_grid.dart';
import 'player_page.dart';
import 'cover_image.dart';
import 'library_store.dart';

class DetailPage extends StatefulWidget {
  const DetailPage({
    super.key,
    required this.initial,
    required this.loadSeries,
    required this.loadSeasons,
    required this.resolve,
    this.library,
  });
  final SeriesDetail initial;
  final LibraryStore? library;
  final Future<SeriesDetail> Function(String) loadSeries;
  final Future<List<Season>> Function(String) loadSeasons;
  final Future<Playback> Function(String) resolve;
  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  late SeriesDetail detail = widget.initial;
  final cache = <String, SeriesDetail>{};
  final played = <String>{};
  final recent = <String, String>{};
  List<Season> seasons = [];
  bool loadingSeasons = true, switching = false;
  String? seasonError, detailError;

  @override
  void initState() {
    super.initState();
    cache[detail.summary.id] = detail;
    widget.library?.addListener(_refresh);
    unawaited(_loadSeasons());
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.library?.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _loadSeasons() async {
    setState(() {
      loadingSeasons = true;
      seasonError = null;
    });
    try {
      final values = await widget.loadSeasons(widget.initial.summary.id);
      if (!mounted) return;
      final initial = widget.initial;
      final merged = {for (final value in values) value.seriesId: value};
      merged.putIfAbsent(
        initial.summary.id,
        () => Season(
          seriesId: initial.summary.id,
          index: initial.seasonIndex,
          title: initial.summary.title,
          episodeCount: initial.episodes.length,
        ),
      );
      setState(
        () =>
            seasons = merged.values.toList()
              ..sort((a, b) => a.index.compareTo(b.index)),
      );
    } catch (e) {
      if (mounted) setState(() => seasonError = friendlyError(e));
    } finally {
      if (mounted) setState(() => loadingSeasons = false);
    }
  }

  Future<void> _selectSeason(Season season) async {
    if (switching || detail.summary.id == season.seriesId) return;
    setState(() {
      switching = true;
      detailError = null;
    });
    try {
      final value =
          cache[season.seriesId] ?? await widget.loadSeries(season.seriesId);
      if (!mounted) return;
      cache[season.seriesId] = value;
      setState(() => detail = value);
    } catch (e) {
      if (mounted) setState(() => detailError = friendlyError(e));
    } finally {
      if (mounted) setState(() => switching = false);
    }
  }

  Future<void> _play(Episode episode) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerPage(
          onShowDetail: () => Navigator.of(context).pop(),
          library: widget.library,
          detail: detail,
          resolve: widget.resolve,
          initialEpisodeId: episode.id,
          playedEpisodes: played,
          onStarted: (value) {
            if (!mounted) return;
            setState(() {
              played.add(value.id);
              recent[detail.summary.id] = value.id;
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = detail.summary;
    final available = detail.episodes.where((e) => !e.disabled);
    final saved = widget.library?.record(summary.id);
    final lastId = saved?.lastId ?? recent[summary.id];
    final target =
        available.where((e) => e.id == lastId).firstOrNull ??
        available.firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('剧集详情'),
        actions: [
          if (widget.library != null)
            TextButton.icon(
              onPressed: switching || !widget.library!.ready
                  ? null
                  : () => widget.library!.toggleFavorite(detail),
              icon: Icon(
                saved?.favoriteAt != null
                    ? Icons.bookmark
                    : Icons.bookmark_outline,
              ),
              label: Text(saved?.favoriteAt != null ? '取消收藏' : '收藏本季'),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 24),
            child: FilledButton.icon(
              onPressed: switching || target == null
                  ? null
                  : () => _play(target),
              icon: const Icon(Icons.play_arrow),
              label: Text(
                lastId == null ? '开始播放' : '继续播放 第 ${target?.number ?? 1} 集',
              ),
            ),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 280,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        width: 180,
                        height: 240,
                        child: summary.coverUrl == null
                            ? const ColoredBox(
                                color: Color(0xFFE6F2EE),
                                child: Icon(Icons.movie_outlined, size: 60),
                              )
                            : Image(
                                image: CoverImage(summary.coverUrl!),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.movie_outlined, size: 60),
                              ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      summary.title,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '共 ${summary.episodeCount} 集${detail.rightText.isEmpty ? '' : ' · ${detail.rightText}'}',
                    ),
                    if (detail.heat > 0) Text('热度 ${detail.heat}'),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final label in detail.infoLabels)
                          Chip(label: Text(label)),
                      ],
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      '基本信息',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SelectableText(
                      summary.description.isEmpty
                          ? '暂无简介'
                          : summary.description,
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 32),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '选集',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  if (loadingSeasons) const LinearProgressIndicator(),
                  if (seasonError != null)
                    Row(
                      children: [
                        Expanded(child: Text('分季加载失败：$seasonError')),
                        TextButton(
                          onPressed: _loadSeasons,
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 140),
                    child: SingleChildScrollView(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (seasons.isEmpty)
                            Chip(
                              label: Text(
                                '第 ${detail.seasonIndex > 0 ? detail.seasonIndex : 1} 季',
                              ),
                            ),
                          for (final season in seasons)
                            ChoiceChip(
                              label: Text(
                                season.index > 0
                                    ? '第 ${season.index} 季'
                                    : season.title,
                              ),
                              selected: summary.id == season.seriesId,
                              onSelected: switching
                                  ? null
                                  : (_) => _selectSeason(season),
                            ),
                        ],
                      ),
                    ),
                  ),
                  if (switching) const LinearProgressIndicator(),
                  if (detailError != null) Text('切换失败：$detailError，请重新选择该季。'),
                  const SizedBox(height: 12),
                  const Text(
                    '浅色：已播放 · 青色：最近播放',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: detail.episodes.isEmpty
                        ? const Center(child: Text('本季暂无分集'))
                        : EpisodeGrid(
                            compact: true,
                            key: ValueKey(summary.id),
                            episodes: detail.episodes,
                            currentId: lastId,
                            played: {...played, ...?saved?.played},
                            busy: switching,
                            onSelected: _play,
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
