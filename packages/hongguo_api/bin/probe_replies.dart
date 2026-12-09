import 'dart:io';
import 'package:hongguo_api/hongguo_api.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln('Usage: dart run bin/probe_replies.dart <profile-path>');
    exitCode = 64;
    return;
  }
  final transport = HttpApiTransport();
  try {
    final client = HongguoClient(
      transport: transport,
      store: FileProfileStore(File(args[0])),
    );
    final search = await client.search('全球死考');
    final detail = await client.getSeries(search.items.first.id);
    final episode = detail.episodes.first.id;
    final comments = await client.getComments(detail.summary.id, episode);
    final candidates = comments.items.where((c) => c.replyCount > 0).toList()
      ..sort((a, b) => b.replyCount.compareTo(a.replyCount));
    final comment = candidates.first;
    var cursor = '0';
    for (var i = 0; i < 2; i++) {
      final page = await client.getReplies(
        detail.summary.id,
        episode,
        comment.id,
        cursor: cursor,
      );
      stdout.writeln(
        'Reply page ${i + 1}: ${page.items.length} items, hasMore=${page.hasMore}',
      );
      if (!page.hasMore) break;
      cursor = page.cursor;
    }
  } catch (e) {
    stderr.writeln('Replies probe failed (${e.runtimeType})');
    exitCode = 1;
  } finally {
    transport.close();
  }
}
