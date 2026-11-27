enum ApiErrorKind {
  network,
  timeout,
  http,
  rateLimited,
  authenticationRequired,
  emptyResponse,
  invalidResponse,
  business,
}

/// Never carries URLs, cookies, response bodies or device identifiers.
class ApiException implements Exception {
  const ApiException(this.kind, {this.statusCode, this.businessCode});
  final ApiErrorKind kind;
  final int? statusCode;
  final String? businessCode;

  @override
  String toString() =>
      'ApiException(${kind.name}, status=$statusCode, code=$businessCode)';
}
