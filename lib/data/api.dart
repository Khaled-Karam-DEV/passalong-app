import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show Uint8List, kReleaseMode;
import 'package:http/http.dart' as http;

import 'api_parts.dart';
import 'models.dart';

export 'api_parts.dart' show ApiProblem;

const String configuredServerUrl = String.fromEnvironment('PASSALONG_SERVER');
const String debugDefaultServerUrl = 'http://10.0.2.2:47901';
const String defaultServerUrl = configuredServerUrl == ''
    ? debugDefaultServerUrl
    : configuredServerUrl;

String resolveServerUrl({
  String configured = configuredServerUrl,
  bool releaseMode = kReleaseMode,
}) {
  final trimmed = configured.trim();
  if (trimmed.isEmpty) {
    if (releaseMode) {
      throw StateError(
        'PASSALONG_SERVER must be set to an https:// URL in release builds.',
      );
    }
    return debugDefaultServerUrl;
  }
  return validateServerUrl(trimmed, releaseMode: releaseMode);
}

String validateServerUrl(String url, {bool releaseMode = kReleaseMode}) {
  final cleaned = Api._stripTrailingSlash(url.trim());
  final uri = Uri.tryParse(cleaned);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    throw ArgumentError.value(url, 'baseUrl', 'Server URL is not valid.');
  }
  if (releaseMode && uri.scheme != 'https') {
    throw ArgumentError.value(
      url,
      'baseUrl',
      'Release builds require an https:// server URL.',
    );
  }
  if (uri.scheme != 'http' && uri.scheme != 'https') {
    throw ArgumentError.value(
      url,
      'baseUrl',
      'Server URL must use http or https.',
    );
  }
  return cleaned;
}

class Api {
  Api({
    String? baseUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
    this.uploadTimeout = const Duration(seconds: 60),
    this.token,
    this.onUnauthorized,
    this.isInside = false,
    bool releaseMode = kReleaseMode,
  }) : baseUrl = baseUrl == null
           ? resolveServerUrl(releaseMode: releaseMode)
           : validateServerUrl(baseUrl, releaseMode: releaseMode),
       _client = client ?? http.Client(),
       _ownsClient = client == null;

  final String baseUrl;
  final http.Client _client;
  final bool _ownsClient;

  /// The answers come from inside the app, not over the net.
  final bool isInside;
  final Duration timeout;
  final Duration uploadTimeout;
  String? token;

  /// Told with the token the refused request was sent with.
  void Function(String? used)? onUnauthorized;

  String photoUrl(String photoId, int width) =>
      '$baseUrl/api/photos/$photoId/$width';

  Future<Object?> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, isChange: false, query: query);

  Future<Object?> post(
    String path, {
    Object? body,
    String? idempotencyKey,
    bool notifyUnauthorized = true,
  }) => _send(
    'POST',
    path,
    body: body,
    isChange: true,
    idempotencyKey: idempotencyKey,
    notifyUnauthorized: notifyUnauthorized,
  );

  Future<Object?> put(String path, {Object? body, String? idempotencyKey}) =>
      _send(
        'PUT',
        path,
        body: body,
        isChange: true,
        idempotencyKey: idempotencyKey,
      );

  Future<Object?> delete(
    String path, {
    Object? body,
    String? idempotencyKey,
    bool notifyUnauthorized = true,
  }) => _send(
    'DELETE',
    path,
    body: body,
    isChange: true,
    idempotencyKey: idempotencyKey,
    notifyUnauthorized: notifyUnauthorized,
  );

  Future<Object?> deleteWithToken(String path, {required String bearerToken}) =>
      _send(
        'DELETE',
        path,
        isChange: true,
        overrideToken: bearerToken,
        notifyUnauthorized: false,
      );

  Future<Object?> uploadMultipart(
    String path, {
    required String fieldName,
    required List<int> bytes,
    required String filename,
    required String idempotencyKey,
    void Function(double progress)? onProgress,
  }) async {
    final request = ProgressMultipartRequest(
      'POST',
      _uri(path),
      onProgress: onProgress,
    );
    request.headers['Accept'] = 'application/json';
    request.headers['X-Passalong'] = '1';
    request.headers['Idempotency-Key'] = idempotencyKey;
    final authToken = token;
    final hadToken = authToken != null && authToken.isNotEmpty;
    if (hadToken) {
      request.headers['Authorization'] = 'Bearer $authToken';
    }
    request.files.add(
      http.MultipartFile.fromBytes(fieldName, bytes, filename: filename),
    );
    return _finishRequest(
      request,
      used: hadToken ? authToken : null,
      notifyUnauthorized: true,
      requestTimeout: uploadTimeout,
    );
  }

  /// The bytes of a picture of this shop.
  Future<Uint8List> picture(String url) async {
    final request = http.Request('GET', Uri.parse(url));
    if (token case final String token) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    final response = await http.Response.fromStream(
      await _client.send(request).timeout(timeout),
    );
    if (response.statusCode != 200) {
      throw ApiProblem(status: response.statusCode, code: 'not_found');
    }
    return response.bodyBytes;
  }

  Future<Health> getHealth() async {
    final decoded = await get('/api/health');
    try {
      return Health.fromJson(decoded);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  Future<Rules> getRules() async {
    final decoded = await get('/api/rules');
    try {
      return Rules.fromJson(decoded);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  /// A line that stays open. Its bytes come as the server sends them.
  Future<Stream<List<int>>> openLine(String path) async {
    final used = token;
    final request = http.Request('GET', _uri(path));
    request.headers['Accept'] = 'text/event-stream';
    if (used != null && used.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $used';
    }
    final http.StreamedResponse response;
    try {
      response = await _client.send(request).timeout(timeout);
    } on Exception {
      throw ApiProblem(status: 0, code: 'unavailable');
    }
    if (response.statusCode == 200) {
      return response.stream;
    }
    unawaited(response.stream.drain<void>().catchError((Object _) {}));
    if (response.statusCode == 401) {
      onUnauthorized?.call(used);
      throw ApiProblem(status: 401, code: 'not_signed_in');
    }
    throw ApiProblem(status: response.statusCode, code: 'unavailable');
  }

  void close() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Future<Object?> _send(
    String method,
    String path, {
    required bool isChange,
    Map<String, String>? query,
    Object? body,
    String? idempotencyKey,
    String? overrideToken,
    bool notifyUnauthorized = true,
  }) async {
    final request = http.Request(method, _uri(path, query));
    request.headers['Accept'] = 'application/json';
    final authToken = overrideToken ?? token;
    final hadToken = authToken != null && authToken.isNotEmpty;
    if (hadToken) {
      request.headers['Authorization'] = 'Bearer $authToken';
    }
    if (isChange) {
      request.headers['X-Passalong'] = '1';
    }
    if (idempotencyKey != null && idempotencyKey.isNotEmpty) {
      request.headers['Idempotency-Key'] = idempotencyKey;
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    return _finishRequest(
      request,
      used: hadToken ? authToken : null,
      notifyUnauthorized: notifyUnauthorized,
    );
  }

  Future<Object?> _finishRequest(
    http.BaseRequest request, {
    required String? used,
    required bool notifyUnauthorized,
    Duration? requestTimeout,
  }) async {
    final limit = requestTimeout ?? timeout;
    final http.Response response;
    try {
      final streamed = await _client.send(request).timeout(limit);
      response = await http.Response.fromStream(streamed).timeout(limit);
    } on Exception {
      throw ApiProblem(status: 0, code: 'unavailable');
    }

    final String text;
    try {
      text = utf8.decode(response.bodyBytes, allowMalformed: false);
    } on FormatException {
      throw ApiProblem(status: response.statusCode, code: 'unavailable');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.statusCode == 204) {
        return null;
      }
      try {
        return jsonDecode(text);
      } on FormatException {
        throw ApiProblem(status: response.statusCode, code: 'unavailable');
      }
    }

    final problem = parseApiProblem(
      response.statusCode,
      text,
      response.headers,
    );
    if (notifyUnauthorized &&
        response.statusCode == 401 &&
        (used != null || problem.code == 'not_signed_in')) {
      onUnauthorized?.call(used);
    }
    throw problem;
  }

  Uri _uri(String path, [Map<String, String>? query]) {
    final clean = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$baseUrl$clean');
    if (query == null || query.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: query);
  }

  static String _stripTrailingSlash(String url) {
    var result = url;
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
