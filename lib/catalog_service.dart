import 'dart:io';
import 'package:hongguo_api/hongguo_api.dart';
import 'package:path_provider/path_provider.dart';

class CatalogService {
  final _transport = HttpApiTransport();
  Future<HongguoClient>? _client;
  Future<HongguoClient> get client => _client ??= _create();
  Future<HongguoClient> _create() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return HongguoClient(
      transport: _transport,
      store: FileProfileStore(File('${dir.path}/device-profile.json')),
    );
  }

  void close() => _transport.close();
}

String friendlyError(Object error) {
  if (error is ApiException) {
    return switch (error.kind) {
      ApiErrorKind.rateLimited => '请求较频繁，请稍后再试。',
      ApiErrorKind.authenticationRequired => '当前设备无法访问该内容。',
      ApiErrorKind.timeout || ApiErrorKind.network => '网络连接失败，请检查网络后重试。',
      _ => '暂时无法获取内容，请稍后重试。',
    };
  }
  if (error is MediaException) return '暂不支持这档片源，请尝试其他清晰度。';
  return '加载失败，请重试。';
}
