import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/session.dart';
import '../data/trusts.dart';
import '../l10n/made/texts.dart';
import 'acting.dart';
import 'look.dart';
import 'small.dart';

/// The end of an account. It asks for the password and once more after it.
class CloseAccount extends StatefulWidget {
  const CloseAccount({super.key, required this.trusts, required this.session});

  final Trusts trusts;
  final Session session;

  @override
  State<CloseAccount> createState() => _CloseAccountState();
}

class _CloseAccountState extends State<CloseAccount> with Acting<CloseAccount> {
  final TextEditingController _password = TextEditingController();
  bool _open = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _close() async {
    final texts = Texts.of(context);
    final sure = await askSure(
      context,
      question: texts.closeSure,
      yes: texts.closeSend,
    );
    if (!sure || !mounted) {
      return;
    }
    final session = widget.session;
    final done = await act(
      'close',
      (_) => widget.trusts.closeAccount(_password.text),
    );
    if (done) {
      await session.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    // The people of the demo have no password that anybody knows.
    final demo = widget.session.member?.email.endsWith('.invalid') ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(texts.closeHeading, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          demo
              ? texts.closeDemo
              // The shop inside the app plays everything again from its file,
              // so what was written once stays in there.
              : widget.trusts.api.isInside
              ? texts.closeBodyDemo
              : texts.closeBody,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: Look.of(context).ink.ink2,
          ),
        ),
        const SizedBox(height: 12),
        if (!demo && !_open)
          OutlinedButton(
            onPressed: () => setState(() => _open = true),
            child: Text(texts.closeStart),
          ),
        if (!demo && _open) ...<Widget>[
          TextField(
            controller: _password,
            scrollPadding: aboveKeyboard,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            autofillHints: const <String>[AutofillHints.password],
            decoration: InputDecoration(labelText: texts.closePassword),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy || _password.text.isEmpty
                ? null
                : () => unawaited(_close()),
            child: Text(texts.closeSend),
          ),
          ProblemLine(problem: problem),
        ],
      ],
    );
  }
}
