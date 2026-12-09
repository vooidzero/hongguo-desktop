import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'comments_panel.dart';
import 'danmaku_panel.dart';
import 'episode_grid.dart';

class PlayerSidebar extends StatefulWidget {
  const PlayerSidebar({
    super.key,
    required this.detail,
    required this.episode,
    required this.played,
    required this.busy,
    required this.onSelected,
    required this.loadComments,
    this.loadReplies,
    this.loadDanmaku,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });
  final SeriesDetail detail;
  final Episode? episode;
  final Set<String> played;
  final bool busy;
  final ValueChanged<Episode> onSelected;
  final CommentLoader loadComments;
  final ReplyLoader? loadReplies;
  final DanmakuLoader? loadDanmaku;
  final Duration position, duration;
  @override
  State<PlayerSidebar> createState() => _PlayerSidebarState();
}

class _PlayerSidebarState extends State<PlayerSidebar> {
  String tab = 'episodes';
  @override
  void didUpdateWidget(covariant PlayerSidebar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.episode?.id != widget.episode?.id) tab = 'episodes';
  }

  @override
  Widget build(BuildContext context) => Container(
    color: Theme.of(context).colorScheme.surface,
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.detail.summary.title,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        Text(
          '第 ${widget.detail.seasonIndex > 0 ? widget.detail.seasonIndex : 1} 季 · 共 ${widget.detail.episodes.length} 集',
        ),
        const SizedBox(height: 16),
        SegmentedButton<String>(
          segments: [
            const ButtonSegment(value: 'episodes', label: Text('选集')),
            ButtonSegment(
              value: 'comments',
              label: const Text('评论'),
              enabled: widget.episode != null && !widget.busy,
            ),
            ButtonSegment(
              value: 'danmaku',
              label: const Text('弹幕'),
              enabled:
                  widget.episode != null &&
                  !widget.busy &&
                  widget.loadDanmaku != null,
            ),
          ],
          showSelectedIcon: false,
          selected: {tab},
          onSelectionChanged: (value) => setState(() => tab = value.single),
        ),
        if (tab == 'comments' && widget.episode != null)
          Expanded(
            child: CommentsPanel(
              key: ValueKey(widget.episode!.id),
              episode: widget.episode!,
              load: widget.loadComments,
              loadReplies: widget.loadReplies,
            ),
          )
        else if (tab == 'danmaku' && widget.episode != null)
          Expanded(
            child: DanmakuPanel(
              key: ValueKey(widget.episode!.id),
              episode: widget.episode!,
              position: widget.position,
              duration: widget.duration,
              load: widget.loadDanmaku!,
            ),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('浅色：已播放 · 青色：当前集', style: TextStyle(fontSize: 12)),
          ),
          Expanded(
            child: EpisodeGrid(
              episodes: widget.detail.episodes,
              currentId: widget.episode?.id,
              played: widget.played,
              busy: widget.busy,
              onSelected: widget.onSelected,
            ),
          ),
        ],
      ],
    ),
  );
}
