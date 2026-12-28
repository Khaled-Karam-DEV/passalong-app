import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'look.dart';
import 'tokens.dart';

/// Draws a line around what has the keyboard, on every page. The tint of
/// Material is hard to see, and under a photo it is not there at all. Who uses
/// a finger or the mouse sees no line.
class FocusRing extends StatefulWidget {
  const FocusRing({super.key, required this.child});

  static const Key line = ValueKey<String>('focus ring');

  final Widget child;

  @override
  State<FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<FocusRing> {
  static const double _gap = 3;

  final ValueNotifier<Rect?> _at = ValueNotifier<Rect?>(null);
  FocusNode? _last;
  bool _byKey = false;
  bool _waiting = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_look);
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_look);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _at.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    if (!_byKey) {
      _byKey = true;
      _look();
    }
    return false;
  }

  void _onPointer(PointerEvent _) {
    if (_byKey) {
      _byKey = false;
      _look();
    }
  }

  void _look() {
    _follow();
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Only after a picture is drawn is it known where things are. While the
  /// line is there, it looks again after every picture, but asks for none.
  void _follow() {
    if (_waiting) {
      return;
    }
    _waiting = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _waiting = false;
      if (!mounted) {
        return;
      }
      _bringIntoView();
      _at.value = _where();
      if (_at.value != null) {
        _follow();
      }
    });
  }

  /// From the last button Tab goes on to the first one, but the list stays
  /// scrolled down, and the first one is out of sight.
  void _bringIntoView() {
    final node = FocusManager.instance.primaryFocus;
    if (!_byKey || node == _last) {
      return;
    }
    _last = node;
    final place = node?.context;
    if (place == null || node is FocusScopeNode) {
      return;
    }
    for (final policy in const <ScrollPositionAlignmentPolicy>[
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      unawaited(Scrollable.ensureVisible(place, alignmentPolicy: policy));
    }
  }

  Rect? _where() {
    final node = FocusManager.instance.primaryFocus;
    final thing = node?.context?.findRenderObject();
    final own = context.findRenderObject();
    if (!_byKey ||
        node is FocusScopeNode ||
        thing is! RenderBox ||
        !thing.attached ||
        !thing.hasSize ||
        own is! RenderBox ||
        // A field shows it with its own border.
        node!.context!.findAncestorWidgetOfExactType<EditableText>() != null) {
      return null;
    }
    Rect place(RenderBox box) => MatrixUtils.transformRect(
      box.getTransformTo(own),
      Offset.zero & box.size,
    ).inflate(_gap);
    var rect = place(thing);
    // What is scrolled away under a bar has no line over the bar.
    RenderObject? inside = RenderAbstractViewport.maybeOf(thing);
    while (inside is RenderBox) {
      rect = rect.intersect(place(inside));
      inside = RenderAbstractViewport.maybeOf(inside.parent);
    }
    rect = rect.intersect(Offset.zero & own.size);
    return rect.width > 0 && rect.height > 0 ? rect : null;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onPointer,
    onPointerSignal: _onPointer,
    child: CustomPaint(
      key: FocusRing.line,
      foregroundPainter: RingPainter(_at, Look.of(context).ink.stamp),
      child: RepaintBoundary(child: widget.child),
    ),
  );
}

class RingPainter extends CustomPainter {
  const RingPainter(this.at, this.color) : super(repaint: at);

  final ValueNotifier<Rect?> at;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = at.value;
    if (rect != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect.deflate(1),
          const Radius.circular(Sizes.radius + 2),
        ),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(RingPainter old) => old.color != color || old.at != at;
}
