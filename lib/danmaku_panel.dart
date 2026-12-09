import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';

typedef DanmakuLoader =
    Future<DanmakuPage> Function(
      String episodeId,
      int startMs,
      int durationMs,
      String cursor,
    );

class DanmakuPanel extends StatefulWidget {
  const DanmakuPanel({
    super.key,
    required this.episode,
    required this.position,
    required this.duration,
    required this.load,
  });
  final Episode episode;
  final Duration position, duration;
  final DanmakuLoader load;
  @override
  State<DanmakuPanel> createState() => _DanmakuPanelState();
}

class _DanmakuPanelState extends State<DanmakuPanel> {
  final pages = <int, DanmakuPage>{};
  final scroll = ScrollController();
  bool busy = false;
  String? error;
  int generation = 0;
  int get bucket => widget.position.inMilliseconds ~/ 30000;
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant DanmakuPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.position - widget.position).abs() >
            const Duration(seconds: 5) &&
        scroll.hasClients) {
      scroll.jumpTo(0);
    }
    if (oldWidget.episode.id != widget.episode.id) {
      pages.clear();
      unawaited(_load());
    } else if (oldWidget.position.inMilliseconds ~/ 30000 != bucket) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final token = ++generation;
    final end = (bucket + 2) * 30000;
    var start = ((bucket - 1) * 30000).clamp(0, end);
    final duration = widget.duration > Duration.zero
        ? widget.duration.inMilliseconds
        : widget.episode.duration.inMilliseconds;
    var cursor = '';
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Bound malformed server pagination; never scan the whole episode.
      for (var count = 0; count < 12 && start < end; count++) {
        if (duration > 0 && start >= duration) break;
        final page =
            pages[start] ??
            await widget.load(widget.episode.id, start, duration, cursor);
        if (!mounted || token != generation) return;
        pages[start] = page;
        if (!page.hasMore) break;
        if (page.nextMs <= start) {
          throw StateError('Invalid danmaku pagination');
        }
        start = page.nextMs;
        cursor = page.cursor;
        if (count == 11 && start < end) {
          throw StateError('Too many danmaku pages');
        }
      }
      // Keep only nearby in-memory pages while this panel is open.
      pages.removeWhere(
        (start, _) => start < (bucket - 3) * 30000 || start > end,
      );
    } catch (e) {
      if (mounted && token == generation) error = friendlyError(e);
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    generation++;
    scroll.dispose();
    super.dispose();
  }

  String time(int ms) {
    final seconds = ms ~/ 1000;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.position.inMilliseconds;
    final unique = <String, Danmaku>{};
    for (final page in pages.values) {
      for (final item in page.items) {
        if ((item.offsetMs - now).abs() <= 30000) {
          unique[item.id.isEmpty ? '${item.offsetMs}:${item.text}' : item.id] =
              item;
        }
      }
    }
    final items = unique.values.toList()
      ..sort((a, b) => a.offsetMs.compareTo(b.offsetMs));
    final muted = TextStyle(
      fontSize: 12,
      color: Theme.of(context).colorScheme.outline,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text('${time(now)} · 前后 30 秒的弹幕', style: muted),
        ),
        Row(
          children: [
            SizedBox(width: 56, child: Text('时间', style: muted)),
            Text('弹幕内容', style: muted),
          ],
        ),
        const SizedBox(height: 8),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Row(
            children: [
              Expanded(child: Text(error!, style: muted)),
              TextButton(
                onPressed: busy ? null : _load,
                child: const Text('重试弹幕'),
              ),
            ],
          ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(busy ? '正在加载弹幕…' : '当前时间附近暂无弹幕', style: muted),
                )
              : ListView.builder(
                  controller: scroll,
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 56,
                            child: Text(time(item.offsetMs), style: muted),
                          ),
                          Expanded(
                            child: Text(
                              item.text,
                              style: const TextStyle(fontSize: 14, height: 1.5),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
