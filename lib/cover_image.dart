import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

/// Signed CDN URLs must stay intact: changing .heic to .jpg invalidates them.
/// Flutter's image cache coalesces requests and retains decoded covers.
class CoverImage extends ImageProvider<CoverImage> {
  const CoverImage(this.uri);
  final Uri uri;

  @override
  Future<CoverImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(CoverImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final bytes = await (() async {
        final request = await client.getUrl(uri);
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw StateError('Cover request failed (${response.statusCode})');
        }
        final data = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (data.length + chunk.length > 8 * 1024 * 1024) {
            throw StateError('Cover exceeds size limit');
          }
          data.add(chunk);
        }
        return data.takeBytes();
      })().timeout(const Duration(seconds: 25));
      final encoded = await decodeCoverBytes(bytes);
      return await decode(await ui.ImmutableBuffer.fromUint8List(encoded));
    } catch (_) {
      // Failed images must be retryable; never include signed URLs in errors.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      throw StateError('Cover unavailable');
    } finally {
      client.close(force: true);
    }
  }

  @override
  bool operator ==(Object other) => other is CoverImage && other.uri == uri;
  @override
  int get hashCode => uri.hashCode;
  @override
  String toString() => 'CoverImage';
}

/// HEIF uses the OS codec; ordinary JPEG/PNG/WebP use Flutter codecs.
Future<Uint8List> decodeCoverBytes(Uint8List bytes) async {
  if (bytes.length >= 12 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    final png = await const MethodChannel(
      'hongguo/cover_image',
    ).invokeMethod<Uint8List>('decode', bytes);
    if (png == null || png.isEmpty) {
      throw StateError('System image decoder returned no image');
    }
    return png;
  }
  return bytes;
}
