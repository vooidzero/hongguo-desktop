import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'native_playback.dart';
import 'playback_session.dart';
import 'player_sidebar.dart';
import 'comments_panel.dart';
import 'danmaku_panel.dart';
import 'catalog_service.dart';
import 'playback_shortcuts.dart';
import 'library_store.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage({
    super.key,
    required this.detail,
    required this.resolve,
    this.initialEpisodeId,
    this.onStarted,
    this.onShowDetail,
    this.library,
    this.loadComments,
    this.loadReplies,
    this.loadDanmaku,
    this.playedEpisodes = const {},
  });
  final String? initialEpisodeId;
  final LibraryStore? library;
  final CommentLoader? loadComments;
  final ReplyLoader? loadReplies;
  final DanmakuLoader? loadDanmaku;
  final ValueChanged<Episode>? onStarted;
  final VoidCallback? onShowDetail;
  final Set<String> playedEpisodes;
  final SeriesDetail detail;
  final Future<Playback> Function(String) resolve;
  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  late final NativePlayback engine;
  late final PlaybackSession session;
  late final VideoController video;
  final subscriptions = <StreamSubscription<dynamic>>[];

  final commentService = CatalogService();
  double? dragging;
  bool leavingForDetail = false;
  String? lastStarted;
  Timer? prefetchTimer;
  @override
  void initState() {
    super.initState();
    engine = NativePlayback();
    video = VideoController(engine.player);
    session = PlaybackSession(engine, widget.resolve)..addListener(_refresh);
    prefetchTimer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      session.observePlayback(
        widget.detail.episodes,
        engine.player.state.duration,
        buffering: engine.player.state.buffering,
      );
    });
    widget.library?.addListener(_refresh);
    session.played.addAll(widget.playedEpisodes);
    session.played.addAll(
      widget.library?.record(widget.detail.summary.id)?.played ?? {},
    );
    subscriptions.add(
      engine.player.stream.position.listen((_) {
        session.markStarted();
        final episode = session.episode;
        if (!session.busy &&
            episode != null &&
            session.selected != null &&
            engine.playing &&
            engine.position > Duration.zero &&
            lastStarted != episode.id) {
          lastStarted = episode.id;
          final library = widget.library;
          if (library != null) {
            unawaited(library.markPlayed(widget.detail, episode));
          }
          widget.onStarted?.call(episode);
        }
        _refresh();
      }),
    );
    subscriptions.add(engine.player.stream.playing.listen((_) => _refresh()));
    subscriptions.add(engine.player.stream.buffering.listen((_) => _refresh()));
    subscriptions.add(
      engine.player.stream.completed.listen((completed) {
        if (completed) {
          unawaited(session.completeEpisode(widget.detail.episodes));
        }
      }),
    );
    subscriptions.add(
      engine.player.stream.error.listen((_) => session.reportDecoderError()),
    );
    final available = widget.detail.episodes.where((e) => !e.disabled);
    if (available.isNotEmpty) {
      final first =
          available.where((e) => e.id == widget.initialEpisodeId).firstOrNull ??
          available.first;

      unawaited(session.selectEpisode(first));
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    prefetchTimer?.cancel();
    commentService.close();
    session.removeListener(_refresh);
    widget.library?.removeListener(_refresh);
    for (final subscription in subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(session.close().catchError((Object _) {}));
    super.dispose();
  }

  Future<void> _command(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      session.reportDecoderError();
    }
  }

  Future<void> _customRate() async {
    var input = '${session.rate}';
    String? error;
    final value = await showDialog<double>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('自定义倍速'),
          content: TextFormField(
            initialValue: input,
            onChanged: (value) => input = value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: '0.25～5.0 倍',
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                final value = double.tryParse(input.trim());
                if (value == null ||
                    !value.isFinite ||
                    value < .25 ||
                    value > 5) {
                  update(() => error = '请输入 0.25 到 5 之间的数值');
                  return;
                }
                Navigator.pop(context, value);
              },
              child: const Text('应用'),
            ),
          ],
        ),
      ),
    );
    if (value != null && mounted) await session.changeRate(value);
  }

  String _time(Duration value) {
    final seconds = value.inSeconds.clamp(0, 360000);
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  Widget _controls() {
    final state = engine.player.state;
    final total = state.duration.inMilliseconds.toDouble();
    final enabled = !session.busy && session.selected != null;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(_time(state.position)),
              Expanded(
                child: Slider(
                  // Recreate when enabled state changes: Flutter #193706 can
                  // retain stale semantics while a popup route is closing.
                  key: ValueKey(enabled && total > 0),
                  value: (dragging ?? state.position.inMilliseconds.toDouble())
                      .clamp(0, total > 0 ? total : 1),
                  max: total > 0 ? total : 1,
                  onChanged: enabled && total > 0
                      ? (v) => setState(() => dragging = v)
                      : null,
                  onChangeEnd: (v) {
                    setState(() => dragging = null);
                    unawaited(
                      _command(
                        () => engine.player.seek(
                          Duration(milliseconds: v.round()),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Text(_time(state.duration)),
            ],
          ),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: state.playing ? '暂停（空格）' : '播放（空格）',
                onPressed: enabled
                    ? () => _command(engine.player.playOrPause)
                    : null,
                icon: Icon(state.playing ? Icons.pause : Icons.play_arrow),
              ),
              PopupMenuButton<double>(
                enabled: enabled,
                tooltip: '倍速',
                onSelected: (v) {
                  if (v == -1) {
                    _customRate();
                  } else {
                    session.changeRate(v);
                  }
                },
                itemBuilder: (_) => [
                  for (final v in [.75, 1.0, 1.5, 2.0, 3.0])
                    PopupMenuItem(value: v, child: Text('${v}x')),
                  const PopupMenuItem(value: -1, child: Text('自定义…')),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('${session.rate}x 倍速'),
                ),
              ),
              DropdownButton<PreparedMedia>(
                value: session.selected,
                hint: const Text('清晰度'),
                items: [
                  for (final choice in session.choices)
                    DropdownMenuItem(
                      value: choice,
                      child: Text(choice.stream.definition),
                    ),
                ],
                onChanged: enabled
                    ? (v) {
                        if (v != null) session.selectQuality(v);
                      }
                    : null,
              ),
              IconButton(
                tooltip: state.volume == 0 ? '取消静音' : '静音',
                onPressed: () => _command(() async {
                  await engine.player.setVolume(state.volume == 0 ? 100 : 0);
                  _refresh();
                }),
                icon: Icon(
                  state.volume == 0 ? Icons.volume_off : Icons.volume_up,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PlaybackShortcuts(
    onToggle: !session.busy && session.selected != null
        ? () => unawaited(_command(engine.player.playOrPause))
        : null,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          session.episode == null ? '播放' : '第 ${session.episode!.number} 集',
        ),
        actions: [
          if (widget.onShowDetail != null)
            TextButton.icon(
              onPressed: leavingForDetail
                  ? null
                  : () {
                      setState(() => leavingForDetail = true);
                      widget.onShowDetail!();
                    },
              icon: const Icon(Icons.info_outline),
              label: const Text('剧集详情'),
            ),
          if (widget.library != null)
            TextButton.icon(
              onPressed: widget.library!.ready
                  ? () => widget.library!.toggleFavorite(widget.detail)
                  : null,
              icon: Icon(
                widget.library!.record(widget.detail.summary.id)?.favoriteAt !=
                        null
                    ? Icons.bookmark
                    : Icons.bookmark_outline,
              ),
              label: Text(
                widget.library!.record(widget.detail.summary.id)?.favoriteAt !=
                        null
                    ? '取消收藏'
                    : '收藏本季',
              ),
            ),
          if (session.busy || engine.player.state.buffering)
            const Padding(
              padding: EdgeInsets.all(18),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
      body: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                Expanded(
                  child: ColoredBox(
                    color: Colors.black,
                    child: Video(
                      controller: video,
                      controls: NoVideoControls,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                if (session.error != null)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(child: Text(session.error!)),
                        TextButton(
                          onPressed: session.busy || session.episode == null
                              ? null
                              : () => session.selectEpisode(session.episode!),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ),
                _controls(),
              ],
            ),
          ),
          const VerticalDivider(width: 1),
          SizedBox(
            width: 340,
            child: PlayerSidebar(
              detail: widget.detail,
              episode: session.episode,
              played: session.played,
              busy: session.busy,
              onSelected: session.selectEpisode,
              position: engine.position,
              duration: engine.player.state.duration,
              loadDanmaku:
                  widget.loadDanmaku ??
                  (id, start, duration, cursor) async =>
                      (await commentService.client).getDanmaku(
                        widget.detail.summary.id,
                        id,
                        startMs: start,
                        durationMs: duration,
                        cursor: cursor,
                      ),
              loadReplies:
                  widget.loadReplies ??
                  (id, commentId, cursor) async =>
                      (await commentService.client).getReplies(
                        widget.detail.summary.id,
                        id,
                        commentId,
                        cursor: cursor,
                      ),
              loadComments:
                  widget.loadComments ??
                  (id, cursor) async =>
                      (await commentService.client).getComments(
                        widget.detail.summary.id,
                        id,
                        cursor: cursor,
                      ),
            ),
          ),
        ],
      ),
    ),
  );
}
