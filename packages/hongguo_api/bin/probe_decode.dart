import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:hongguo_api/hongguo_api.dart';

/// A bounded decoder check, not a UI playback test. No media file is saved.
Future<void> main(List<String> args) async {
  if (args.length != 3) {
    stderr.writeln(
      'Usage: probe_decode <profile-path> <keyword> <ffmpeg-path>',
    );
    exitCode = 64;
    return;
  }
  final transport = HttpApiTransport();
  var stage = 'catalog';
  Process? process;
  try {
    final client = HongguoClient(
      transport: transport,
      store: FileProfileStore(File(args[0])),
    );
    final page = await client.search(args[1]);
    final detail = await client.getSeries(page.items.first.id);
    final episode = detail.episodes.firstWhere((e) => !e.disabled);
    stage = 'resolve';
    final playback = await client.resolvePlayback(episode.id);
    stage = 'prepare';
    final media = prepareMedia(playback.streams.first);
    stdout.writeln(
      jsonEncode({
        'stage': stage,
        'definition': media.stream.definition,
        'codec': media.stream.codec,
        'encrypted': media.key != null,
      }),
    );
    stage = 'decode';
    process = await Process.start(args[2], [
      '-hide_banner',
      '-loglevel',
      'error',
      '-nostdin',
      '-nostats',
      '-xerror',
      '-progress',
      'pipe:1',
      '-rw_timeout',
      '15000000',
      if (media.key != null) ...['-decryption_key', media.key!.hex],
      '-err_detect',
      'explode',
      '-i',
      media.stream.url.toString(),
      '-map',
      '0:v:0',
      '-map',
      '0:a:0',
      '-t',
      '5',
      '-f',
      'null',
      '-',
    ]);
    // Decoder diagnostics may echo signed URLs: consume but never print them.
    final errorsDone = process.stderr.drain<void>();
    var frames = 0, micros = 0, ended = false;
    final progressDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) {
          if (line.startsWith('frame=')) {
            frames = int.tryParse(line.substring(6).trim()) ?? frames;
          }
          if (line.startsWith('out_time_us=')) {
            micros = int.tryParse(line.substring(12).trim()) ?? micros;
          }
          if (line == 'progress=end') ended = true;
        });
    final code = await process.exitCode.timeout(
      const Duration(seconds: 90),
      onTimeout: () {
        process!.kill();
        throw const MediaException(MediaFailure.unsupportedFormat);
      },
    );
    await Future.wait([errorsDone, progressDone]);
    final passed = code == 0 && frames > 0 && micros >= 4500000 && ended;
    stdout.writeln(
      jsonEncode({
        'stage': stage,
        'passed': passed,
        'frames': frames,
        'decodedSeconds': micros / 1000000,
        'exitCode': code,
      }),
    );
    if (!passed) exitCode = 1;
  } on MediaException catch (e) {
    stderr.writeln('$stage: $e');
    exitCode = 1;
  } on ApiException catch (e) {
    stderr.writeln('$stage: $e');
    exitCode = 1;
  } catch (e) {
    stderr.writeln('$stage failed (${e.runtimeType})');
    exitCode = 1;
  } finally {
    process?.kill();
    transport.close();
  }
}
