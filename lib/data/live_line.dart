import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'api.dart';

/// What the server says over the open line: only what changed. Whoever shows it
/// loads it again. [again] means the line was just opened, so something may
/// have happened before.
class LiveNews {
  const LiveNews(this.kind, {this.talkId, this.orderId, this.itemId});

  static const LiveNews again = LiveNews('again');

  final String kind;
  final String? talkId;
  final String? orderId;
  final String? itemId;

  static LiveNews? read(String data) {
    try {
      final map = jsonDecode(data);
      if (map is! Map<String, Object?> || map['kind'] is! String) {
        return null;
      }
      String? text(String key) =>
          map[key] is String ? map[key]! as String : null;
      return LiveNews(
        map['kind']! as String,
        talkId: text('talkId'),
        orderId: text('orderId'),
        itemId: text('itemId'),
      );
    } on FormatException {
      return null;
    }
  }
}

/// Reads the text of an event stream piece by piece. A piece can end anywhere.
class EventReader {
  EventReader(this.onData);

  final void Function(String data) onData;
  final List<String> _data = <String>[];
  String _rest = '';

  void add(String piece) {
    final lines = (_rest + piece).split('\n');
    _rest = lines.removeLast();
    for (final raw in lines) {
      final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
      if (line.isEmpty) {
        if (_data.isNotEmpty) {
          onData(_data.join('\n'));
        }
        _data.clear();
      } else if (line.startsWith('data:')) {
        final text = line.substring(5);
        _data.add(text.startsWith(' ') ? text.substring(1) : text);
      }
    }
  }
}

/// 1, 2, 4 … 60 seconds, a little different for everybody.
Duration waitBefore(int failures, double random) {
  final base = min(60, pow(2, max(0, failures - 1)));
  return Duration(milliseconds: (base * (0.75 + random * 0.5) * 1000).round());
}

/// Keeps one line to the server open between [open] and [close].
class LiveLine {
  LiveLine({
    required this.api,
    required this.onNews,
    this.silence = const Duration(seconds: 70),
    Random? random,
    Duration Function(int failures, double random)? backoff,
  }) : _random = random ?? Random(),
       _backoff = backoff ?? waitBefore;

  final Api api;
  final void Function(LiveNews news) onNews;

  /// The server says something every 20 seconds. A line that is silent for this
  /// long is dead, also when the phone does not know it yet.
  final Duration silence;
  final Random _random;
  final Duration Function(int failures, double random) _backoff;

  StreamSubscription<String>? _line;
  Timer? _wait;
  Timer? _tooSilent;
  int _failures = 0;
  int _turn = 0;
  bool _open = false;

  bool get isOpen => _open;

  void open() {
    if (_open) {
      return;
    }
    _open = true;
    _failures = 0;
    unawaited(_listen());
  }

  void close() {
    _open = false;
    _drop();
    _wait?.cancel();
    _wait = null;
  }

  void _drop() {
    _turn++;
    _tooSilent?.cancel();
    _tooSilent = null;
    final line = _line;
    _line = null;
    if (line != null) {
      unawaited(line.cancel().catchError((Object _) {}));
    }
  }

  Future<void> _listen() async {
    final turn = ++_turn;
    final Stream<List<int>> bytes;
    try {
      bytes = await api.openLine('/api/me/live');
    } on ApiProblem catch (problem) {
      if (turn != _turn || !_open) {
        return;
      }
      if (problem.status == 401) {
        // The session is over. Nobody has to try again.
        _open = false;
        return;
      }
      _again(turn);
      return;
    }
    if (turn != _turn || !_open) {
      unawaited(bytes.listen(null).cancel());
      return;
    }

    final began = Stopwatch()..start();
    void ended() {
      if (turn == _turn && began.elapsed > const Duration(seconds: 30)) {
        // A line that lived for a while was a good one.
        _failures = 0;
      }
      _again(turn);
    }

    void heard() {
      _tooSilent?.cancel();
      _tooSilent = Timer(silence, ended);
    }

    final reader = EventReader((String data) {
      final news = LiveNews.read(data);
      if (news != null) {
        onNews(news);
      }
    });
    _line = bytes
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (String piece) {
            heard();
            reader.add(piece);
          },
          onError: (Object _) => ended(),
          onDone: ended,
          cancelOnError: true,
        );
    heard();
    onNews(LiveNews.again);
  }

  void _again(int turn) {
    if (turn != _turn || !_open) {
      return;
    }
    _drop();
    _failures++;
    _wait?.cancel();
    _wait = Timer(_backoff(_failures, _random.nextDouble()), () {
      if (_open) {
        unawaited(_listen());
      }
    });
  }
}
