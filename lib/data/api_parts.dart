import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiProblem implements Exception {
  ApiProblem({
    required this.status,
    required this.code,
    Map<String, String> fields = const <String, String>{},
    this.retryAfter,
  }) : fields = Map<String, String>.unmodifiable(fields);

  final int status;
  final String code;
  final Map<String, String> fields;
  final int? retryAfter;

  bool get isOffline => status == 0 || code == 'unavailable';

  @override
  String toString() => 'ApiProblem($status, $code)';
}

ApiProblem parseApiProblem(
  int statusCode,
  String text,
  Map<String, String> headers,
) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    return ApiProblem(status: statusCode, code: 'unavailable');
  }

  if (decoded is! Map<String, Object?>) {
    return ApiProblem(status: statusCode, code: 'unavailable');
  }
  final code = decoded['code'];
  if (code is! String || code.isEmpty) {
    return ApiProblem(status: statusCode, code: 'unavailable');
  }
  final bodyStatus = decoded['status'];
  final status = bodyStatus is int ? bodyStatus : statusCode;
  final fields = _parseFields(decoded['fields']);
  final rawRetry = decoded['retryAfter'];
  final retryAfter = rawRetry is int
      ? rawRetry
      : int.tryParse(_header(headers, 'retry-after') ?? '');

  return ApiProblem(
    status: status,
    code: code,
    fields: fields,
    retryAfter: retryAfter,
  );
}

Map<String, String> _parseFields(Object? raw) {
  if (raw is! Map<String, Object?>) {
    return const <String, String>{};
  }
  final result = <String, String>{};
  for (final entry in raw.entries) {
    final value = entry.value;
    if (value is String) {
      result[entry.key] = value;
    }
  }
  return result;
}

String? _header(Map<String, String> headers, String name) {
  final target = name.toLowerCase();
  for (final entry in headers.entries) {
    if (entry.key.toLowerCase() == target) {
      return entry.value;
    }
  }
  return null;
}

class ProgressMultipartRequest extends http.MultipartRequest {
  ProgressMultipartRequest(super.method, super.url, {this.onProgress});

  final void Function(double progress)? onProgress;

  @override
  http.ByteStream finalize() {
    final stream = super.finalize();
    final callback = onProgress;
    if (callback == null) {
      return stream;
    }
    final total = contentLength;
    var sent = 0;
    return http.ByteStream(
      stream.transform(
        StreamTransformer<List<int>, List<int>>.fromHandlers(
          handleData: (List<int> data, EventSink<List<int>> sink) {
            sent += data.length;
            if (total > 0) {
              callback((sent / total).clamp(0.0, 1.0));
            }
            sink.add(data);
          },
        ),
      ),
    );
  }
}
