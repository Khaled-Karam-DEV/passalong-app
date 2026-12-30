import 'dart:async';

import 'api.dart';

/// Nobody knows if the thing happened that was asked for.
bool isUnsure(ApiProblem problem) =>
    problem.status < 400 || problem.status == 429 || problem.status >= 500;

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
    if (problem == null || !isUnsure(problem)) {
      _what = null;
      _key = null;
    }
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
