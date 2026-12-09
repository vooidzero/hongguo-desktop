import 'package:material_ui/material_ui.dart';
import 'catalog_service.dart';
import 'cover_image.dart';
import 'detail_page.dart';
import 'library_store.dart';
import 'player_page.dart';

class LibrarySection extends StatefulWidget {
  const LibrarySection({
    super.key,
    required this.library,
    required this.favorites,
    this.limit,
  });
  final LibraryStore library;
  final bool favorites;
  final int? limit;
  @override
  State<LibrarySection> createState() => _LibrarySectionState();
}

class _LibrarySectionState extends State<LibrarySection> {
  final service = CatalogService();
  String? opening, error;
  @override
  void dispose() {
    service.close();
    super.dispose();
  }

  Future<void> open(SeasonRecord record, {bool details = false}) async {
    if (opening != null) return;
    setState(() {
      opening = record.id;
      error = null;
    });
    try {
      final client = await service.client;
      final detail = await client.getSeries(record.id);
      if (!mounted) return;
      final lastId = widget.library.record(record.id)?.lastId;
      final target = lastId == null
          ? detail.episodes.where((e) => !e.disabled).firstOrNull
          : detail.episodes
                .where((e) => e.id == lastId && !e.disabled)
                .firstOrNull;
      final showDetail = details || target == null;
      if (!details && target == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('最近播放的分集已不可用或本季暂无可播放分集，请在详情页重新选择。')),
        );
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => showDetail
              ? DetailPage(
                  initial: detail,
                  loadSeries: client.getSeries,
                  loadSeasons: client.getSeasons,
                  resolve: client.resolvePlayback,
                  library: widget.library,
                )
              : PlayerPage(
                  onShowDetail: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => DetailPage(
                        initial: detail,
                        loadSeries: client.getSeries,
                        loadSeasons: client.getSeasons,
                        resolve: client.resolvePlayback,
                        library: widget.library,
                      ),
                    ),
                  ),
                  detail: detail,
                  resolve: client.resolvePlayback,
                  initialEpisodeId: target.id,
                  library: widget.library,
                ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => opening = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final records = widget.favorites
        ? widget.library.favorites
        : widget.library.history;
    final visible = records.take(widget.limit ?? records.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.favorites ? '我的收藏' : '最近观看',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 16),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(error!),
          ),
        if (records.isEmpty) Text(widget.favorites ? '暂无收藏' : '暂无观看记录'),
        Wrap(
          spacing: 16,
          runSpacing: 20,
          children: [
            for (final record in visible)
              SizedBox(
                width: 160,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      InkWell(
                        onTap: opening == null ? () => open(record) : null,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Stack(
                              children: [
                                SizedBox(
                                  width: 160,
                                  height: 210,
                                  child: record.cover == null
                                      ? const Icon(
                                          Icons.movie_outlined,
                                          size: 48,
                                        )
                                      : Image(
                                          image: CoverImage(
                                            Uri.parse(record.cover!),
                                          ),
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, _, _) => const Icon(
                                            Icons.movie_outlined,
                                            size: 48,
                                          ),
                                        ),
                                ),
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: Colors.black54,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      child: Text(
                                        '第 ${record.season > 0 ? record.season : 1} 季',
                                        style: const TextStyle(
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    record.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    record.lastNumber == null
                                        ? '未观看 / 共 ${record.total} 集'
                                        : '${record.lastNumber}集/${record.total}集',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (opening == record.id) const LinearProgressIndicator(),
                      TextButton(
                        onPressed: opening == null
                            ? () => open(record, details: true)
                            : null,
                        child: const Text('查看详情'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
