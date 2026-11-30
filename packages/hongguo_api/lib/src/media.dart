import 'dart:convert';
import 'dart:typed_data';

import 'models.dart';

enum MediaFailure {
  unsupportedCodec,
  unsupportedFormat,
  unsupportedEncryption,
  invalidKey,
}

class MediaException implements Exception {
  const MediaException(this.reason);
  final MediaFailure reason;
  @override
  String toString() => 'MediaException(${reason.name})';
}

/// In-memory only. Never serialize this object or include it in diagnostics.
class ContentKey {
  ContentKey._(this.hex, this.version);
  final String hex, version;
  @override
  String toString() => 'ContentKey(redacted)';
}

/// Independent Dart port of the public spade envelope (upstream internal/drm).
ContentKey deriveContentKey(String material) {
  const failure = MediaException(MediaFailure.invalidKey);
  if (material.length > 4096) throw failure;
  Uint8List raw;
  try {
    raw = base64.decode(material.trim());
  } catch (_) {
    throw failure;
  }
  if (raw.length < 4) throw failure;
  final marker = raw[0] ^ raw[1] ^ raw[2];
  final prefixLength = marker - 0x30;
  final length = raw.length - marker + 0x2f;
  final tail = raw.length - prefixLength;
  if (prefixLength < 1 ||
      prefixLength > raw.length ||
      length < 2 ||
      1 + length > raw.length ||
      tail < 2) {
    throw failure;
  }
  final bytes = Uint8List.fromList(raw.sublist(1, 1 + length));
  final tag = String.fromCharCodes([
    for (var i = tail; i < raw.length; i++)
      raw[tail - 1] ^ raw[tail - 2] ^ raw[i],
  ]);
  final v2 = tag.startsWith('app_v2') || tag.startsWith('web_v2');
  if (v2) {
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      final temp = bytes[i];
      bytes[i] = bytes[i + 1];
      bytes[i + 1] = temp;
    }
  }
  var previous = 0x55, current = 0xfa;
  for (var i = 0; i < bytes.length; i++) {
    var bits = i, count = 0;
    while (bits != 0) {
      bits &= bits - 1;
      count++;
    }
    final b = bytes[i], term = -(0x15 + count);
    bytes[i] =
        ((i.isEven ? current : previous) ^ b) - (v2 ? previous : 0) + term;
    if (i.isEven) {
      current = b;
    } else {
      previous = b;
    }
  }
  final versionLength =
      int.tryParse(String.fromCharCode(bytes[0]), radix: 16) ?? -1;
  if (versionLength < 1 || versionLength >= length) throw failure;
  final split = length - versionLength;
  final hex = String.fromCharCodes(bytes.sublist(1, split)).toLowerCase();
  // This adapter handles AES-128 CENC only; do not accept arbitrary hex blobs.
  if (!RegExp(r'^[a-f0-9]{32}$').hasMatch(hex)) throw failure;
  return ContentKey._(hex, String.fromCharCodes(bytes.sublist(split)));
}

class PreparedMedia {
  const PreparedMedia._(this.stream, this.key);
  final VideoStream stream;
  final ContentKey? key;
  @override
  String toString() =>
      'PreparedMedia(${stream.definition}, encrypted=${key != null})';
}

/// Explicit selection: never silently feed encrypted bytes to a clear decoder.
PreparedMedia prepareMedia(VideoStream stream) {
  if (!stream.codecSupported) {
    throw const MediaException(MediaFailure.unsupportedCodec);
  }
  if (stream.dash || stream.hls) {
    throw const MediaException(MediaFailure.unsupportedFormat);
  }
  if (!stream.protected) return PreparedMedia._(stream, null);
  if (stream.encryption.toLowerCase() != 'cenc-aes-ctr') {
    throw const MediaException(MediaFailure.unsupportedEncryption);
  }
  return PreparedMedia._(stream, deriveContentKey(stream.keyMaterial));
}
