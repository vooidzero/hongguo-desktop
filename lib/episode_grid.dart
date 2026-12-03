import 'package:hongguo_api/hongguo_api.dart';
import 'package:material_ui/material_ui.dart';

/// One continuous, lazily built grid for the entire season.
class EpisodeGrid extends StatefulWidget {
  const EpisodeGrid({
    super.key,
    required this.episodes,
    required this.currentId,
    required this.played,
    required this.busy,
    required this.onSelected,
    this.compact = false,
  });
  final List<Episode> episodes;
  final String? currentId;
  final Set<String> played;
  final bool busy;
  final bool compact;
  final ValueChanged<Episode> onSelected;
  @override
  State<EpisodeGrid> createState() => _EpisodeGridState();
}

class _EpisodeGridState extends State<EpisodeGrid> {
  final controller = ScrollController();
  String? located;
  void _locate(double width) {
    if (located == widget.currentId || widget.currentId == null) return;
    located = widget.currentId;
    final index = widget.episodes.indexWhere((e) => e.id == located);
    if (index < 0) return;
    final usable = width - 14;
    final columns = widget.compact ? (usable / 80).ceil().clamp(1, 100) : 5;
    final rowHeight = widget.compact
        ? 60.0
        : (usable - 8 * (columns - 1)) / columns + 8;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !controller.hasClients) return;
      final top = (index ~/ columns) * rowHeight;
      if (top < controller.offset ||
          top + rowHeight >
              controller.offset + controller.position.viewportDimension) {
        controller.jumpTo(top.clamp(0, controller.position.maxScrollExtent));
      }
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      _locate(constraints.maxWidth);
      return Scrollbar(
        controller: controller,
        thumbVisibility: true,
        interactive: true,
        child: GridView.builder(
          controller: controller,
          primary: false,
          padding: const EdgeInsets.only(right: 14, bottom: 12),
          gridDelegate: widget.compact
              ? const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 72,
                  mainAxisExtent: 52,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                )
              : const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 5,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
          itemCount: widget.episodes.length,
          itemBuilder: (context, i) {
            final episode = widget.episodes[i];
            final current = widget.currentId == episode.id;
            return FilledButton.tonal(
              key: ValueKey(episode.id),
              style: FilledButton.styleFrom(
                padding: EdgeInsets.zero,
                backgroundColor: current
                    ? Theme.of(context).colorScheme.primary
                    : widget.played.contains(episode.id)
                    ? const Color(0xFFE6F2EE)
                    : const Color(0xFFF1F3F2),
                foregroundColor: current ? Colors.white : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: widget.busy || episode.disabled
                  ? null
                  : () => widget.onSelected(episode),
              child: Tooltip(
                message: current
                    ? '当前 / 最近播放'
                    : widget.played.contains(episode.id)
                    ? '已播放'
                    : '未播放',
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Center(child: Text('${episode.number}')),
                    if (current || widget.played.contains(episode.id))
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Icon(
                          current ? Icons.play_arrow : Icons.check,
                          size: 12,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
