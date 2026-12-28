import 'package:flutter/widgets.dart';

import '../data/api.dart';
import '../data/outbox.dart' show newUuid;
import '../data/try_keys.dart';

/// Things that changed under our hands: whoever shows them loads again.
const Set<String> _oldView = <String>{
  'wrong_state',
  'item_gone',
  'version_old',
  'not_found',
};

/// One thing at a time, once, even when a button is pressed twice.
mixin Acting<T extends StatefulWidget> on State<T> {
  final TryKeys _keys = TryKeys(newUuid);
  bool busy = false;
  ApiProblem? problem;

  /// Answered, but the picture on the screen is still the one from before. A
  /// press on it was meant for what has just been done.
  bool _tooEarly = false;

  /// What is shown here is old.
  void onOldView() {}

  Future<bool> act(String what, Future<void> Function(String key) run) async {
    if (busy || _tooEarly) {
      return false;
    }
    setState(() {
      busy = true;
      problem = null;
    });
    try {
      await run(_keys.keyFor(what));
      _keys.answered();
      return true;
    } on ApiProblem catch (error) {
      _keys.answered(error);
      if (mounted) {
        setState(() => problem = error);
        if (_oldView.contains(error.code)) {
          onOldView();
        }
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => busy = false);
        _tooEarly = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => _tooEarly = false);
      }
    }
  }
}
