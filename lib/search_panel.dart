import 'package:material_ui/material_ui.dart';
import 'package:hongguo_api/hongguo_api.dart';
import 'catalog_service.dart';
import 'detail_page.dart';
import 'cover_image.dart';
import 'library_store.dart';

class SearchPanel extends StatefulWidget {
  const SearchPanel({super.key, required this.comic, this.library});
  final LibraryStore? library;
  final bool comic;
  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  final service = CatalogService(), input = TextEditingController();
  List<SeriesSummary> results = [];
  bool busy = false;
  String? error;
  int generation = 0;
  int? next;
  String query = '';
  @override
  void didUpdateWidget(covariant SearchPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comic != widget.comic) {
      generation++;
      busy = false;
      results = [];
      next = null;
      error = null;
    }
  }

  @override
  void dispose() {
    generation++;
    service.close();
    input.dispose();
    super.dispose();
  }

  Future<void> search({bool more = false}) async {
    if (busy || input.text.trim().isEmpty) return;
    final token = ++generation;
    if (!more) query = input.text.trim();
    setState(() {
      busy = true;
      error = null;
      if (!more) {
        results = [];
        next = null;
      }
    });
    try {
      final client = await service.client;
      final page = await client.search(
        query,
        kind: widget.comic ? DramaKind.comic : DramaKind.liveAction,
        offset: more ? next ?? 0 : 0,
      );
      if (!mounted || token != generation) return;
      setState(() {
        results = {
          for (final item in [...results, ...page.items]) item.id: item,
        }.values.toList();
        next = page.nextOffset;
      });
    } catch (e) {
      if (mounted && token == generation) {
        setState(() => error = friendlyError(e));
      }
    } finally {
      if (mounted && token == generation) setState(() => busy = false);
    }
  }

  Future<void> open(SeriesSummary item) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final client = await service.client;
      final detail = await client.getSeries(item.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DetailPage(
            library: widget.library,
            initial: detail,
            loadSeries: client.getSeries,
            loadSeasons: client.getSeasons,
            resolve: client.resolvePlayback,
          ),
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = friendlyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: input,
        onSubmitted: (_) => search(),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: '搜索短剧',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: '搜索',
            onPressed: busy ? null : search,
            icon: const Icon(Icons.arrow_forward),
          ),
        ),
      ),
      if (busy) const LinearProgressIndicator(),
      if (error != null)
        Padding(padding: const EdgeInsets.all(12), child: Text(error!)),
      if (!busy && query.isNotEmpty && results.isEmpty && error == null)
        const Padding(padding: EdgeInsets.all(12), child: Text('没有找到匹配的短剧。')),
      for (final item in results)
        Card(
          child: ListTile(
            leading: item.coverUrl == null
                ? const Icon(Icons.movie_outlined)
                : Image(
                    image: CoverImage(item.coverUrl!),
                    width: 44,
                    height: 60,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Icon(Icons.movie_outlined),
                  ),
            title: Text(item.title),
            subtitle: Text(
              item.episodeCount > 0 ? '共 ${item.episodeCount} 集' : '查看分集',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: busy ? null : () => open(item),
          ),
        ),
      if (next != null)
        TextButton(
          onPressed: busy ? null : () => search(more: true),
          child: const Text('加载更多'),
        ),
    ],
  );
}
