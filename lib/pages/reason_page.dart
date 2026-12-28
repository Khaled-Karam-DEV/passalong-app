import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../l10n/made/texts.dart';
import '../parts/acting.dart';
import '../parts/look.dart';
import '../parts/own_direction.dart';
import '../parts/small.dart';

/// One reason out of a few, and some words. For a problem and for a report.
class ReasonPage extends StatefulWidget {
  const ReasonPage({
    super.key,
    required this.title,
    required this.question,
    required this.reasons,
    required this.wordsLabel,
    required this.wordsNeeded,
    required this.onSend,
    this.help,
  });

  final String title;
  final String? help;
  final String question;

  /// What the server calls it, and what we say.
  final Map<String, String> reasons;
  final String wordsLabel;
  final bool wordsNeeded;
  final Future<void> Function(String reason, String words, String key) onSend;

  @override
  State<ReasonPage> createState() => _ReasonPageState();
}

class _ReasonPageState extends State<ReasonPage> with Acting<ReasonPage> {
  final TextEditingController _words = TextEditingController();
  String? _reason;
  bool _tried = false;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _tried = true);
    final reason = _reason;
    final words = _words.text.trim();
    if (reason == null || (widget.wordsNeeded && words.isEmpty)) {
      return;
    }
    final done = await act(
      '$reason $words',
      (String key) => widget.onSend(reason, words, key),
    );
    if (done && mounted) {
      closePage(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final help = widget.help;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(16),
          children: <Widget>[
            if (help != null) ...<Widget>[
              Text(help, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 16),
            ],
            Text(widget.question, style: theme.textTheme.titleMedium),
            RadioGroup<String>(
              groupValue: _reason,
              onChanged: (String? value) => setState(() => _reason = value),
              child: Column(
                children: <Widget>[
                  for (final MapEntry(key: wire, value: label)
                      in widget.reasons.entries)
                    RadioListTile<String>(
                      value: wire,
                      title: Text(label),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            if (_tried && _reason == null)
              Text(
                texts.chooseOne,
                style: theme.textTheme.bodyMedium?.copyWith(color: ink.bad),
              ),
            const SizedBox(height: 16),
            OwnDirection(
              controller: _words,
              builder: (direction, align) => TextField(
                controller: _words,
                scrollPadding: aboveKeyboard,
                textDirection: direction,
                textAlign: align,
                minLines: 3,
                maxLines: 8,
                maxLength: 1000,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: widget.wordsLabel,
                  alignLabelWithHint: true,
                  counterText: '',
                  errorText:
                      _tried && widget.wordsNeeded && _words.text.trim().isEmpty
                      ? texts.wordsMissing
                      : null,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : () => unawaited(_send()),
              child: Text(texts.sendIt),
            ),
            ProblemLine(problem: problem),
          ],
        ),
      ),
    );
  }
}
