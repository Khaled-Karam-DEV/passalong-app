import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'call.dart';
import 'market.dart';
import 'problem.dart';

/// An http client that never touches the net. The app talks to it as it talks
/// to the server, so there is only one app.
class MarketClient extends http.BaseClient {
  MarketClient(
    this._market, {
    required this.loadPicture,
    this.heartbeat = const Duration(seconds: 20),
  });

  final Market _market;

  /// Loads a picture that comes with the app.
  final Future<Uint8List> Function(String name) loadPicture;
  final Duration heartbeat;
  final Set<StreamController<List<int>>> _lines = {};

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final bytes = await request.finalize().toBytes();
    final token = _token(request.headers);
    if (request.url.path == '/api/me/live') {
      return _openLine(token);
    }
    final Answer answer;
    try {
      answer = _market.answer(_read(request, bytes, token));
    } on FormatException {
      return _json(400, Problem.field('body', 'format').toJson());
    }
    return switch (answer.picture) {
      null => _json(answer.status, answer.json),
      final Uint8List picture => _picture(picture),
      final Object name => _picture(await loadPicture(name as String)),
    };
  }

  static String? _token(Map<String, String> headers) {
    final value = _header(headers, 'authorization');
    return value != null && value.startsWith('Bearer ')
        ? value.substring(7)
        : null;
  }

  static String? _header(Map<String, String> headers, String name) => headers
      .entries
      .where((entry) => entry.key.toLowerCase() == name)
      .firstOrNull
      ?.value;

  static Call _read(http.BaseRequest request, Uint8List bytes, String? token) {
    final type = _header(request.headers, 'content-type') ?? '';
    final isUpload = type.startsWith('multipart/form-data');
    return Call(
      request.method,
      request.url.path,
      query: request.url.queryParameters,
      token: token,
      key: _header(request.headers, 'idempotency-key'),
      body: isUpload || bytes.isEmpty ? null : jsonDecode(utf8.decode(bytes)),
      upload: isUpload ? _file(bytes, type) : null,
    );
  }

  /// The one file of an upload: what is between its head and the next border.
  static Upload? _file(Uint8List bytes, String type) {
    final border = RegExp('boundary="?([^";]+)').firstMatch(type)?[1];
    if (border == null) {
      return null;
    }
    final head = _indexOf(bytes, ascii.encode('\r\n\r\n'), 0);
    if (head < 0) {
      return null;
    }
    final end = _indexOf(bytes, ascii.encode('\r\n--$border'), head + 4);
    return end < 0
        ? null
        : Upload(Uint8List.fromList(bytes.sublist(head + 4, end)));
  }

  static int _indexOf(Uint8List bytes, List<int> wanted, int from) {
    for (var i = from; i + wanted.length <= bytes.length; i++) {
      var same = 0;
      while (same < wanted.length && bytes[i + same] == wanted[same]) {
        same++;
      }
      if (same == wanted.length) {
        return i;
      }
    }
    return -1;
  }

  http.StreamedResponse _openLine(String? token) {
    final Stream<Map<String, Object?>> events;
    try {
      events = _market.live(token);
    } on Problem catch (problem) {
      return _json(problem.status, problem.toJson());
    }
    late final StreamController<List<int>> line;
    StreamSubscription<Map<String, Object?>>? listening;
    Timer? beat;
    line = StreamController<List<int>>(
      onListen: () {
        listening = events.listen((event) {
          line.add(
            utf8.encode(
              'event: ${event['kind']}\ndata: ${jsonEncode(event)}\n\n',
            ),
          );
        });
        beat = Timer.periodic(heartbeat, (_) {
          _market.tick();
          line.add(utf8.encode(': still here\n\n'));
        });
      },
      onCancel: () async {
        beat?.cancel();
        _lines.remove(line);
        await listening?.cancel();
      },
    );
    _lines.add(line);
    return http.StreamedResponse(
      line.stream,
      200,
      headers: {'content-type': 'text/event-stream'},
    );
  }

  static http.StreamedResponse _json(int status, Object? json) {
    final bytes = json == null ? const <int>[] : utf8.encode(jsonEncode(json));
    return http.StreamedResponse(
      Stream.value(bytes),
      status,
      contentLength: bytes.length,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  static http.StreamedResponse _picture(Uint8List bytes) =>
      http.StreamedResponse(
        Stream.value(bytes),
        200,
        contentLength: bytes.length,
        headers: {'content-type': 'image/jpeg'},
      );

  @override
  void close() {
    for (final line in _lines.toList()) {
      unawaited(line.close());
    }
    super.close();
  }
}
