import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'live_line.dart' show waitBefore;
import 'local_cache.dart';
import 'models.dart';
import 'waiting_message.dart';

/// A random id as the server wants it (version 4).
String newUuid([Random? random]) {
  final source = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => source.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((int b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// What was written and is not at the server yet. It survives a missing signal
/// and a closed app, and every message arrives once.
class Outbox extends ChangeNotifier {
  Outbox({required this.api, required this.cache, required this.onDelivered});

  final Api api;
  final LocalCache cache;

  /// Called before the message leaves the box, so it never disappears between.
  final void Function(String talkId, Message message) onDelivered;

  List<WaitingMessage> _all = const <WaitingMessage>[];
  String? _memberId;
  int _generation = 0;
  int _failures = 0;
  bool _delivering = false;
  bool _once = false;
  bool _dirtyWhileLoading = false;
  bool _disposed = false;
  Timer? _later;
  Completer<void>? _loading;

  List<WaitingMessage> forTalk(String talkId) => _all
      .where((WaitingMessage one) => one.talkId == talkId)
      .toList(growable: false);

  /// Another person, or nobody, is signed in now.
  Future<void> changeMember(String? memberId) async {
    final generation = ++_generation;
    _memberId = memberId;
    _later?.cancel();
    _failures = 0;
    _dirtyWhileLoading = false;
    _all = const <WaitingMessage>[];
    final previous = _loading;
    _loading = null;
    if (previous != null && !previous.isCompleted) {
      previous.complete();
    }
    _notify();
    if (memberId == null) {
      return;
    }
    final ready = Completer<void>();
    _loading = ready;
    try {
      final kept = await cache.readWaiting(memberId);
      if (generation != _generation || _disposed) {
        return;
      }
      final shouldPersist = _dirtyWhileLoading;
      _dirtyWhileLoading = false;
      // What was written while the file was read comes after the old ones.
      _all = <WaitingMessage>[...kept, ..._all];
      if (shouldPersist) {
        unawaited(cache.writeWaiting(memberId, _all));
      }
      _notify();
    } finally {
      if (!ready.isCompleted) {
        ready.complete();
      }
      if (identical(_loading, ready)) {
        _loading = null;
      }
    }
    if (generation == _generation && !_disposed) {
      unawaited(deliver());
    }
  }

  void say(String talkId, String body) {
    _all = <WaitingMessage>[
      ..._all,
      WaitingMessage(
        clientId: newUuid(),
        talkId: talkId,
        body: body,
        state: WaitingState.waits,
      ),
    ];
    _changed();
    unawaited(deliver());
  }

  void tryAgain(String clientId) {
    _set(clientId, WaitingState.waits);
    unawaited(deliver());
  }

  void letGo(String clientId) {
    _all = _all
        .where((WaitingMessage one) => one.clientId != clientId)
        .toList(growable: false);
    _changed();
  }

  /// Sends everything that waits, one after the other, in the order written.
  Future<void> deliver() async {
    while (_loading != null && !_disposed) {
      await _loading!.future;
    }
    if (_disposed) {
      return;
    }
    if (_delivering) {
      _once = true;
      return;
    }
    _delivering = true;
    _later?.cancel();
    try {
      do {
        _once = false;
        await _deliverAll();
      } while (_once && !_disposed);
    } finally {
      _delivering = false;
    }
  }

  Future<void> _deliverAll() async {
    while (!_disposed) {
      final next = _all
          .where((WaitingMessage one) => one.state != WaitingState.refused)
          .firstOrNull;
      if (next == null) {
        return;
      }
      final generation = _generation;
      _set(next.clientId, WaitingState.sending, keep: false);
      try {
        final raw = await api.post(
          '/api/talks/${next.talkId}/messages',
          body: <String, Object?>{'clientId': next.clientId, 'body': next.body},
        );
        if (generation != _generation || _disposed) {
          return;
        }
        _failures = 0;
        try {
          onDelivered(next.talkId, Message.fromJson(raw));
        } on FormatException {
          // The server has it. The next load of the talk shows it.
        }
        letGo(next.clientId);
      } on ApiProblem catch (problem) {
        if (generation != _generation || _disposed) {
          return;
        }
        final comesLater =
            problem.status == 0 ||
            problem.status == 429 ||
            problem.status >= 500;
        if (!comesLater) {
          _set(next.clientId, WaitingState.refused);
          continue;
        }
        _failures++;
        _all = _all
            .map(
              (WaitingMessage one) => one.state == WaitingState.sending
                  ? one.withState(WaitingState.waits)
                  : one,
            )
            .toList(growable: false);
        _changed();
        final seconds = problem.retryAfter;
        _later = Timer(
          seconds == null
              ? waitBefore(_failures, 0.5)
              : Duration(seconds: seconds),
          () => unawaited(deliver()),
        );
        _once = false;
        return;
      }
    }
  }

  void _set(String clientId, WaitingState state, {bool keep = true}) {
    _all = _all
        .map(
          (WaitingMessage one) =>
              one.clientId == clientId ? one.withState(state) : one,
        )
        .toList(growable: false);
    keep ? _changed() : _notify();
  }

  void _changed() {
    final memberId = _memberId;
    if (memberId != null) {
      if (_loading != null) {
        _dirtyWhileLoading = true;
      } else {
        unawaited(cache.writeWaiting(memberId, _all));
      }
    }
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _later?.cancel();
    final loading = _loading;
    _loading = null;
    if (loading != null && !loading.isCompleted) {
      loading.complete();
    }
    super.dispose();
  }
}
