import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';
import 'cover_image.dart';

typedef CommentLoader =
    Future<CommentPage> Function(String episodeId, String cursor);
typedef ReplyLoader =
    Future<CommentPage> Function(
      String episodeId,
      String commentId,
      String cursor,
    );

class _ReplyThread {
  bool expanded = false, busy = false, loaded = false, more = true;
  String cursor = '0';
  String? error;
  final items = <EpisodeComment>[];
  final ids = <String>{}, cursors = <String>{};
}

/// Created only when the user opens comments. Disposal ignores late responses.
class CommentsPanel extends StatefulWidget {
  const CommentsPanel({
    super.key,
    required this.episode,
    required this.load,
    this.loadReplies,
  });
  final Episode episode;
  final CommentLoader load;
  final ReplyLoader? loadReplies;
  @override
  State<CommentsPanel> createState() => _CommentsPanelState();
}

class _CommentsPanelState extends State<CommentsPanel> {
  final scroll = ScrollController();
  final items = <EpisodeComment>[];
  final seen = <String>{};
  final cursors = <String>{};
  final threads = <String, _ReplyThread>{};
  String cursor = '0';
  bool busy = false, more = true;
  String? error;
  DialogRoute<void>? preview;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_scroll);
    unawaited(_load());
  }

  void _scroll() {
    if (scroll.position.extentAfter < 200 && error == null) unawaited(_load());
  }

  Future<void> _loadReplies(EpisodeComment comment, _ReplyThread thread) async {
    if (thread.busy || !thread.more || widget.loadReplies == null) return;
    setState(() {
      thread.busy = true;
      thread.error = null;
    });
    try {
      final page = await widget.loadReplies!(
        widget.episode.id,
        comment.id,
        thread.cursor,
      );
      if (!mounted) return;
      setState(() {
        thread.loaded = true;
        thread.cursors.add(thread.cursor);
        thread.items.addAll(
          page.items.where((item) => thread.ids.add(item.id)),
        );
        thread.more =
            page.hasMore &&
            page.cursor.isNotEmpty &&
            !thread.cursors.contains(page.cursor);
        thread.cursor = page.cursor;
      });
    } catch (e) {
      if (mounted) setState(() => thread.error = friendlyError(e));
    } finally {
      if (mounted) setState(() => thread.busy = false);
    }
  }

  Widget _replies(EpisodeComment comment) {
    final thread = threads.putIfAbsent(comment.id, _ReplyThread.new);
    final color = Theme.of(context).colorScheme.outline;
    Widget toggle() => TextButton(
      style: TextButton.styleFrom(
        foregroundColor: color,
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
      ),
      onPressed: () {
        setState(() => thread.expanded = !thread.expanded);
        if (thread.expanded && !thread.loaded) {
          unawaited(_loadReplies(comment, thread));
        }
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!thread.expanded) ...[
            SizedBox(
              width: 24,
              child: Divider(color: color.withValues(alpha: .4)),
            ),
            const SizedBox(width: 8),
          ],
          Text(thread.expanded ? '收起' : '展开${comment.replyCount}条回复'),
          Icon(
            thread.expanded ? Icons.expand_less : Icons.expand_more,
            size: 18,
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!thread.expanded)
            toggle()
          else ...[
            Padding(
              padding: const EdgeInsets.only(left: 16, top: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final reply in thread.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _content(reply),
                    ),
                  if (thread.busy)
                    const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else if (thread.error != null) ...[
                    Text(
                      thread.error!,
                      style: TextStyle(color: color, fontSize: 12),
                    ),
                    TextButton(
                      onPressed: () => _loadReplies(comment, thread),
                      child: const Text('重试回复'),
                    ),
                  ] else if (thread.more)
                    TextButton(
                      onPressed: () => _loadReplies(comment, thread),
                      child: const Text('加载更多回复'),
                    )
                  else if (thread.items.isEmpty)
                    Text(
                      '暂无可展示的回复',
                      style: TextStyle(color: color, fontSize: 12),
                    ),
                  toggle(),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _load() async {
    if (busy || !more) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final page = await widget.load(widget.episode.id, cursor);
      if (!mounted) return;
      setState(() {
        cursors.add(cursor);
        items.addAll(page.items.where((item) => seen.add(item.id)));
        more =
            page.hasMore &&
            !cursors.contains(page.cursor) &&
            page.cursor.isNotEmpty;
        cursor = page.cursor;
      });
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    final route = preview;
    // A new episode may dispose this panel while the large image is open.
    if (route != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (route.isActive) route.navigator?.removeRoute(route);
      });
    }
    super.dispose();
  }

  Future<void> _preview(CommentImage image) async {
    final route = DialogRoute<void>(
      context: context,
      builder: (context) => Dialog(
        child: SizedBox(
          width: 900,
          height: MediaQuery.sizeOf(context).height * .85,
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: 20),
                  const Expanded(child: Text('评论图片 · 滚轮缩放，拖动查看')),
                  IconButton(
                    tooltip: '关闭图片',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Expanded(
                child: InteractiveViewer(
                  minScale: .5,
                  maxScale: 6,
                  child: Center(
                    child: CommentPicture(
                      uri: image.original,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    preview = route;
    await Navigator.of(context).push(route);
    if (preview == route) preview = null;
  }

  Widget _content(EpisodeComment item) {
    final metadataColor = Theme.of(context).colorScheme.outline;
    final metadataStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.normal,
      color: metadataColor,
    );
    return Padding(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.text.isNotEmpty) SelectableText(item.text),
          if (item.images.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final image in item.images)
                    InkWell(
                      onTap: () => _preview(image),
                      child: SizedBox(
                        width: 84,
                        height: 100,
                        child: CommentPicture(
                          uri: image.thumbnail,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                item.nickname.isEmpty ? '匿名用户' : item.nickname,
                style: metadataStyle,
              ),
              Text(_time(item.createdAt), style: metadataStyle),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.thumb_up_outlined, size: 12, color: metadataColor),
                  const SizedBox(width: 4),
                  Text('${item.likes}', style: metadataStyle),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _time(DateTime? date) {
    if (date == null) return '时间未知';
    final d = date.toLocal();
    String pad(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${pad(d.month)}-${pad(d.day)} ${pad(d.hour)}:${pad(d.minute)}';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text('第 ${widget.episode.number} 集 · 评论'),
      ),
      Expanded(
        child: Scrollbar(
          controller: scroll,
          thumbVisibility: true,
          child: ListView.builder(
            controller: scroll,
            itemCount: items.length + 1,
            itemBuilder: (context, index) {
              if (index == items.length) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Column(
                    children: [
                      if (busy)
                        const CircularProgressIndicator()
                      else if (error != null) ...[
                        Text(error!),
                        TextButton(onPressed: _load, child: const Text('重试')),
                      ] else if (more)
                        TextButton(onPressed: _load, child: const Text('加载更多'))
                      else
                        Text(items.isEmpty ? '暂无评论' : '已加载全部评论'),
                    ],
                  ),
                );
              }
              final item = items[index];
              return Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _content(item),
                    if (item.replyCount > 0 && widget.loadReplies != null)
                      _replies(item),
                    const Divider(height: 24),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ],
  );
}

class CommentPicture extends StatefulWidget {
  const CommentPicture({super.key, required this.uri, required this.fit});
  final Uri uri;
  final BoxFit fit;
  @override
  State<CommentPicture> createState() => _CommentPictureState();
}

class _CommentPictureState extends State<CommentPicture> {
  int attempt = 0;
  @override
  Widget build(BuildContext context) => Image(
    key: ValueKey(attempt),
    image: CoverImage(widget.uri),
    fit: widget.fit,
    frameBuilder: (context, child, frame, synchronous) =>
        frame != null || synchronous
        ? child
        : const Center(child: CircularProgressIndicator(strokeWidth: 2)),
    errorBuilder: (context, error, stack) => IconButton(
      tooltip: '图片加载失败，点击重试',
      icon: const Icon(Icons.broken_image_outlined),
      onPressed: () async {
        await CoverImage(widget.uri).evict();
        if (mounted) setState(() => attempt++);
      },
    ),
  );
}
