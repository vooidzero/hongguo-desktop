import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Protocol device description, not the user's physical computer identity.
class DeviceProfile {
  DeviceProfile({
    required this.cdid,
    required this.openUdid,
    required this.clientUdid,
    required this.oaid,
    required this.requestId,
    this.deviceId = '',
    this.installId = '',
    Map<String, String> cookies = const {},
  }) : cookies = Map.unmodifiable(cookies);

  factory DeviceProfile.generate() {
    final random = Random.secure();
    String hex(int count) => List.generate(
      count,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    String uuid() {
      final b = List.generate(16, (_) => random.nextInt(256));
      b[6] = (b[6] & 15) | 64;
      b[8] = (b[8] & 63) | 128;
      final s = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
    }

    return DeviceProfile(
      cdid: uuid(),
      openUdid: hex(8),
      clientUdid: uuid(),
      oaid: uuid(),
      requestId: uuid(),
    );
  }

  factory DeviceProfile.fromJson(Map<String, dynamic> json) {
    if (json['schema'] != 1) {
      throw const FormatException('Unsupported device profile');
    }
    String field(String key) {
      final value = json[key];
      if (value is! String ||
          value.isEmpty ||
          RegExp(r'[\r\n;]').hasMatch(value)) {
        throw const FormatException('Invalid device profile');
      }
      return value;
    }

    final cookieData = json['cookies'];
    if (cookieData is! Map) {
      throw const FormatException('Invalid device cookies');
    }
    final cookies = <String, String>{};
    for (final key in ['ttreq', 'store-region', 'store-region-src']) {
      final value = cookieData[key];
      if (value != null) {
        if (value is! String || RegExp(r'[\r\n;]').hasMatch(value)) {
          throw const FormatException('Invalid device cookies');
        }
        cookies[key] = value;
      }
    }
    return DeviceProfile(
      cdid: field('cdid'),
      openUdid: field('openudid'),
      clientUdid: field('clientudid'),
      oaid: field('oaid'),
      requestId: field('request_id'),
      deviceId: field('device_id'),
      installId: field('install_id'),
      cookies: cookies,
    );
  }

  final String cdid, openUdid, clientUdid, oaid, requestId;
  final String deviceId, installId;
  final Map<String, String> cookies;
  bool get isRegistered =>
      RegExp(r'^[1-9][0-9]*$').hasMatch(deviceId) &&
      RegExp(r'^[1-9][0-9]*$').hasMatch(installId);

  DeviceProfile registered(
    String deviceId,
    String installId,
    Map<String, String> cookies,
  ) => DeviceProfile(
    cdid: cdid,
    openUdid: openUdid,
    clientUdid: clientUdid,
    oaid: oaid,
    requestId: requestId,
    deviceId: deviceId,
    installId: installId,
    cookies: cookies,
  );

  Map<String, Object> toJson() => {
    'schema': 1,
    'cdid': cdid,
    'openudid': openUdid,
    'clientudid': clientUdid,
    'oaid': oaid,
    'request_id': requestId,
    'device_id': deviceId,
    'install_id': installId,
    'cookies': cookies,
  };

  @override
  String toString() => 'DeviceProfile(registered: $isRegistered)';
}

abstract interface class ProfileStore {
  Future<DeviceProfile?> load();
  Future<void> save(DeviceProfile profile);
}

class FileProfileStore implements ProfileStore {
  FileProfileStore(this.file);
  final File file;

  @override
  Future<DeviceProfile?> load() async {
    if (!await file.exists()) return null;
    if (await file.length() > 64 * 1024) {
      throw const FormatException('Profile too large');
    }
    try {
      return DeviceProfile.fromJson(
        jsonDecode(await file.readAsString()) as Map<String, dynamic>,
      );
    } catch (_) {
      // JSON exceptions can contain secrets from the original input.
      throw const FormatException('Invalid stored device profile');
    }
  }

  @override
  Future<void> save(DeviceProfile profile) async {
    if (!profile.isRegistered) {
      throw const FormatException('Unregistered profile');
    }
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(profile.toJson()), flush: true);
    await temp.rename(file.path);
  }
}
