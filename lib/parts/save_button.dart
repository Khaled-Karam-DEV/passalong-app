import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'acting.dart';
import 'look.dart';
import 'small.dart';

/// Keep an eye on a thing. News comes when its price goes down.
class SaveButton extends StatefulWidget {
  const SaveButton({
    super.key,
    required this.shop,
    required this.itemId,
    required this.saved,
    this.withNews = true,
  });

  final Shop shop;
  final String itemId;
  final bool saved;

  /// The price of a sold thing never changes, so no news is promised.
  final bool withNews;

  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> with Acting<SaveButton> {
  late bool _saved = widget.saved;

  @override
  void didUpdateWidget(SaveButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.saved != widget.saved) {
      _saved = widget.saved;
    }
  }

  Future<void> _turn() async {
    final next = !_saved;
    final done = await act(
      'save $next',
      (_) => widget.shop.setSaved(widget.itemId, saved: next),
    );
    if (done && mounted) {
      setState(() => _saved = next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          toggled: _saved,
          child: OutlinedButton.icon(
            onPressed: busy ? null : () => unawaited(_turn()),
            icon: Icon(
              _saved ? Icons.bookmark : Icons.bookmark_border,
              size: 20,
              color: ink.stamp,
            ),
            label: Text(texts.savedSave),
          ),
        ),
        if (_saved && widget.withNews)
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 4),
            child: Text(
              texts.savedHelp,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: ink.ink2),
            ),
          ),
        ProblemLine(problem: problem),
      ],
    );
  }
}
