import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Hears from the navigator that another page or dialog is in front.
class PageChanges extends NavigatorObserver {
  VoidCallback? onChange;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // The first page of all has nothing before it.
    if (previousRoute != null) {
      _closeKeyboard();
      onChange?.call();
    }
  }

  /// Else the field below gets the focus back, and the keyboard of the phone
  /// comes up again over what is asked next.
  void _closeKeyboard() {
    final node = FocusManager.instance.primaryFocus;
    final isPhone =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    if (isPhone &&
        node?.context?.findAncestorWidgetOfExactType<EditableText>() != null) {
      node!.unfocus();
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      onChange?.call();
}

/// The second half of a double click belongs to the page it began on. So for a
/// moment after a page changed, no finger or mouse reaches the new one: "Buy"
/// must not pay, and "Yes" must not press what stands under the dialog.
class Calm extends StatefulWidget {
  const Calm({super.key, required this.changes, required this.child});

  static const Duration moment = Duration(milliseconds: 400);

  final PageChanges changes;
  final Widget child;

  @override
  State<Calm> createState() => _CalmState();
}

class _CalmState extends State<Calm> {
  /// Only asked for when somebody presses, so nothing is built again for it.
  bool _waiting = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    widget.changes.onChange = _wait;
  }

  void _wait() {
    _waiting = true;
    _timer?.cancel();
    _timer = Timer(Calm.moment, () => _waiting = false);
  }

  @override
  void dispose() {
    widget.changes.onChange = null;
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _CalmBox(isWaiting: () => _waiting, child: widget.child);
}

/// Not an AbsorbPointer: that one also takes the buttons away from a screen
/// reader, and gives them back a moment later.
class _CalmBox extends SingleChildRenderObjectWidget {
  const _CalmBox({required this.isWaiting, super.child});

  final ValueGetter<bool> isWaiting;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderCalm(isWaiting);
}

class _RenderCalm extends RenderProxyBox {
  _RenderCalm(this._isWaiting);

  final ValueGetter<bool> _isWaiting;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _isWaiting()
      ? size.contains(position)
      : super.hitTest(result, position: position);
}
