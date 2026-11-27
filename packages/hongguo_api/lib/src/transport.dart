import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'errors.dart';

class ApiResponse {
  ApiResponse(
    this.statusCode,
    this.body, {
    Map<String, String> cookies = const {},
  }) : cookies = Map.unmodifiable(cookies);
  final int statusCode;
  final Uint8List body;
  final Map<String, String> cookies;
}

abstract interface class ApiTransport {
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers,
    List<int>? body,
  });
}

class HttpApiTransport implements ApiTransport {
  HttpApiTransport({
    this.timeout = const Duration(seconds: 30),
    this.maxBytes = 8 * 1024 * 1024,
  }) {
    _client.connectionTimeout = timeout;
  }
  final Duration timeout;
  final int maxBytes;
  final HttpClient _client = HttpClient();

  void close() => _client.close(force: true);

  @override
  Future<ApiResponse> send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    List<int>? body,
  }) async {
    HttpClientRequest? request;
    var expired = false;
    Future<ApiResponse> perform() async {
      request = await _client.openUrl(method, uri);
      if (expired) {
        request!.abort();
        throw const ApiException(ApiErrorKind.timeout);
      }
      request!.followRedirects = false;
      headers.forEach((name, value) => request!.headers.set(name, value));
      if (body != null) request!.add(body);
      final response = await request!.close();
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        if (builder.length + chunk.length > maxBytes) {
          request!.abort();
          throw const ApiException(ApiErrorKind.invalidResponse);
        }
        builder.add(chunk);
      }
      final cookies = <String, String>{};
      for (final cookie in response.cookies) {
        if (const [
          'ttreq',
          'store-region',
          'store-region-src',
        ].contains(cookie.name)) {
          cookies[cookie.name] = cookie.value;
        }
      }
      return ApiResponse(
        response.statusCode,
        builder.takeBytes(),
        cookies: cookies,
      );
    }

    try {
      return await perform().timeout(
        timeout,
        onTimeout: () {
          expired = true;
          request?.abort();
          throw const ApiException(ApiErrorKind.timeout);
        },
      );
    } on ApiException {
      rethrow;
    } catch (_) {
      throw const ApiException(ApiErrorKind.network);
    }
  }
}

Map<String, dynamic> decodeResponse(ApiResponse response) {
  final status = response.statusCode;
  if (status == 401 || status == 403) {
    throw ApiException(ApiErrorKind.authenticationRequired, statusCode: status);
  }
  if (status == 429) {
    throw ApiException(ApiErrorKind.rateLimited, statusCode: status);
  }
  if (status < 200 || status >= 300) {
    throw ApiException(ApiErrorKind.http, statusCode: status);
  }
  if (response.body.isEmpty) {
    throw const ApiException(ApiErrorKind.emptyResponse);
  }
  Map<String, dynamic> data;
  try {
    final text = utf8.decode(response.body);
    if (text.trim().isEmpty) {
      throw const ApiException(ApiErrorKind.emptyResponse);
    }
    data = jsonDecode(text) as Map<String, dynamic>;
  } on ApiException {
    rethrow;
  } catch (_) {
    throw const ApiException(ApiErrorKind.invalidResponse);
  }
  final code = data['code']?.toString();
  if (code != null && code != '0') {
    throw ApiException(
      ApiErrorKind.business,
      businessCode: RegExp(r'^-?[0-9]{1,10}$').hasMatch(code) ? code : null,
    );
  }
  return data;
}
