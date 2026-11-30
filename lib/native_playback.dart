import 'package:hongguo_api/hongguo_api.dart';
import 'package:media_kit/media_kit.dart';
import 'playback_session.dart';

class NativePlayback implements PlaybackEngine {
  final player = Player(
    configuration: const PlayerConfiguration(title: '红果桌面'),
  );
  @override
  Duration get position => player.state.position;
  @override
  bool get playing => player.state.playing;
  @override
  Future<void> open(
    PreparedMedia media, {
    required Duration start,
    required bool play,
  }) async {
    await player.stop();
    final native = player.platform as NativePlayer;
    // Always replace this property, including when switching back to clear media.
    await native.setProperty(
      'demuxer-lavf-o',
      media.key == null ? '' : 'decryption_key=${media.key!.hex}',
    );
    await native.setProperty('network-timeout', '20');
    await player.open(
      Media(media.stream.url.toString(), start: start),
      play: play,
    );
  }

  @override
  Future<void> stop() => player.stop();
  @override
  Future<void> setRate(double rate) => player.setRate(rate);
  @override
  Future<void> close() => player.dispose();
}
