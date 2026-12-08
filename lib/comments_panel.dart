import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';
import 'cover_image.dart';

typedef CommentLoader =
    Future<CommentPage> Function(String episodeId, String cursor);

/// Created only when the user opens comments. Disposal ignores late responses.
class CommentsPanel extends StatefulWidget {
  const CommentsPanel({super.key, required this.episode, required this.load});
  final Episode episode;
  final CommentLoader load;
  @override
  State<CommentsPanel> createState() => _CommentsPanelState();
}

class _CommentsPanelState extends State<CommentsPanel> {
  final scroll = ScrollController();
  final items = <EpisodeComment>[];
  final seen = <String>{};
  final cursors = <String>{};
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
              final metadataColor = Theme.of(context).colorScheme.outline;
              final metadataStyle = Theme.of(context).textTheme.bodySmall
                  ?.copyWith(
                    fontSize: 12,
                    fontWeight: FontWeight.normal,
                    color: metadataColor,
                  );
              return Padding(
                padding: const EdgeInsets.only(right: 12, bottom: 16),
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
                            Icon(
                              Icons.thumb_up_outlined,
                              size: 12,
                              color: metadataColor,
                            ),
                            const SizedBox(width: 4),
                            Text('${item.likes}', style: metadataStyle),
                          ],
                        ),
                      ],
                    ),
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
