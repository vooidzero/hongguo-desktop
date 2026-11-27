import 'dart:io';
import 'package:hongguo_api/hongguo_api.dart';

Future<void> main(List<String> args) async {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart run bin/probe_registration.dart <local-profile-path>',
    );
    exitCode = 64;
    return;
  }
  final transport = HttpApiTransport();
  try {
    final profile = await AnonymousSession(
      transport: transport,
      store: FileProfileStore(File(args.single)),
    ).ensureRegistered();
    stdout.writeln(
      'Registration ready: ${profile.isRegistered}; guest ticket present: ${profile.cookies['ttreq']?.isNotEmpty ?? false}',
    );
    // Deliberately do not print device IDs, cookies or the profile contents.
  } on ApiException catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  } catch (_) {
    stderr.writeln('Local profile or filesystem operation failed.');
    exitCode = 1;
  } finally {
    transport.close();
  }
}
