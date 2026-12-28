import 'dart:async';

import 'api.dart';

/// One key for one intention. When no answer came, nobody knows if it happened,
/// so the next press of the same button must carry the same key.
class TryKeys {
  TryKeys(this._make);

  final String Function() _make;
  String? _what;
  String? _key;

  String keyFor(String what) {
    if (_what != what) {
      _what = what;
      _key = _make();
    }
    return _key!;
  }

  void answered([ApiProblem? problem]) {
    final unsure =
        problem != null &&
        (problem.status < 400 ||
            problem.status == 429 ||
            problem.status >= 500);
    if (!unsure) {
      _what = null;
      _key = null;
    }
  }
}

/// Keeps the same key while the exact body stays unchanged, and rotates when
/// the body changes or a non-retryable answer stops the attempt.
class BodyKey {
  BodyKey(this._make) : _key = _make();

  final String Function() _make;
  String _key;
  String? _lastBody;

  String forBody(String body) {
    if (_lastBody != null && _lastBody != body) {
      _key = _make();
    }
    _lastBody = body;
    return _key;
  }

  void reset() {
    _key = _make();
    _lastBody = null;
  }
}

/// Runs async steps one after another in order.
class TurnGate {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(Future<T> Function() step) {
    final done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        done.complete(await step());
      } on Object catch (error, stack) {
        done.completeError(error, stack);
      }
    });
    return done.future;
  }

  void reset() {
    _tail = Future<void>.value();
  }
}
