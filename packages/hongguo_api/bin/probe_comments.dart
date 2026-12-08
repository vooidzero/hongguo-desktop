import 'dart:convert';
import 'dart:io';
import 'package:hongguo_api/hongguo_api.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Usage: dart run bin/probe_comments.dart <profile-path> [keyword]',
    );
    exitCode = 64;
    return;
  }
  final transport = HttpApiTransport();
  try {
    final client = HongguoClient(
      transport: transport,
      store: FileProfileStore(File(args[0])),
    );
    final search = await client.search(args.length > 1 ? args[1] : '全球死考');
    if (search.items.isEmpty) throw StateError('No matching series');
    final detail = await client.getSeries(search.items.first.id);
    var cursor = '0';
    for (var i = 0; i < 3; i++) {
      final page = await client.getComments(
        detail.summary.id,
        detail.episodes.first.id,
        cursor: cursor,
      );
      stdout.writeln(
        jsonEncode({
          'page': i + 1,
          'items': page.items.length,
          'images': page.items.fold<int>(0, (n, c) => n + c.images.length),
          'hasMore': page.hasMore,
        }),
      );
      if (!page.hasMore) break;
      cursor = page.cursor;
    }
  } catch (e) {
    stderr.writeln('Comments probe failed (${e.runtimeType})');
    exitCode = 1;
  } finally {
    transport.close();
  }
}
