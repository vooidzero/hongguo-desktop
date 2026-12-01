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
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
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
          child: Text('${episode.number}'),
        );
      },
    ),
  );
}
