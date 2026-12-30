import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import '../parts/choice_box.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/small.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.session,
    required this.shop,
    this.initialJoin = false,
    this.popOnSuccess = true,
  });

  final Session session;
  final Shop shop;
  final bool initialJoin;
  final bool popOnSuccess;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _name = TextEditingController();
  final TextEditingController _town = TextEditingController();

  late bool _isJoin;
  bool _obscure = true;
  bool _busy = false;
  ApiProblem? _problem;
  List<DemoPerson> _demoPeople = const <DemoPerson>[];

  @override
  void initState() {
    super.initState();
    _isJoin = widget.initialJoin;
    unawaited(_loadDemoIfNeeded());
  }

  Future<void> _loadDemoIfNeeded() async {
    Rules rules = widget.shop.rules;
    if (!widget.shop.hasLoadedRules) {
      try {
        rules = await widget.shop.loadRules();
      } on Object {
        return;
      }
    }
    if (!mounted || !rules.demo) {
      return;
    }
    try {
      final all = await widget.session.getDemoPeople();
      if (!mounted) {
        return;
      }
      final two = all
          .where((DemoPerson p) => p.person != DemoPersonKind.staff)
          .take(2)
          .toList();
      setState(() {
        _demoPeople = two.isNotEmpty ? two : all.take(2).toList();
      });
    } on Object {
      // Demo buttons stay hidden when the endpoint is unavailable.
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _town.dispose();
    super.dispose();
  }

  Future<void> _runAuth(Future<Me> Function() action) async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await action();
      if (!mounted) {
        return;
      }
      setState(() => _busy = false);
      if (widget.popOnSuccess && Navigator.of(context).canPop()) {
        closePage(context, true);
      }
    } on ApiProblem catch (problem) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _problem = problem;
      });
    }
  }

  Future<void> _submit(Locale locale) {
    return _runAuth(() {
      if (_isJoin) {
        final lang = locale.languageCode == 'ar' ? Language.ar : Language.en;
        return widget.session.join(
          email: _email.text.trim(),
          password: _password.text,
          name: _name.text.trim(),
          town: _town.text.trim(),
          language: lang,
        );
      }
      return widget.session.signIn(
        email: _email.text.trim(),
        password: _password.text,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);
    final fields = _problem?.fields ?? const <String, String>{};
    final showBanner =
        _problem != null && (fields.isEmpty || _problem!.code == 'too_many');

    return Scaffold(
      appBar: AppBar(title: Text(_isJoin ? texts.join : texts.signIn)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsetsDirectional.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceBox(
                    label: texts.signIn,
                    selected: !_isJoin,
                    onTap: () => setState(() {
                      _isJoin = false;
                      _problem = null;
                    }),
                  ),
                  ChoiceBox(
                    label: texts.join,
                    selected: _isJoin,
                    onTap: () => setState(() {
                      _isJoin = true;
                      _problem = null;
                    }),
                  ),
                ],
              ),
              if (_demoPeople.isNotEmpty) ...<Widget>[
                const SizedBox(height: 20),
                Text(texts.demoHeading, style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                for (final person in _demoPeople) ...<Widget>[
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 56),
                    ),
                    onPressed: _busy
                        ? null
                        : () => unawaited(
                            _runAuth(
                              () => widget.session.demoSignIn(person.person),
                            ),
                          ),
                    child: Text(
                      texts.demoPersonButton(person.name, person.town),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
              const SizedBox(height: 16),
              AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (_isJoin) ...<Widget>[
                      TextField(
                        controller: _name,
                        textInputAction: TextInputAction.next,
                        autofillHints: const <String>[AutofillHints.name],
                        decoration: InputDecoration(
                          labelText: texts.fieldName,
                          errorText: fieldErrorText(fields['name'], texts),
                        ),
                      ),
                      SizedBox(height: aboveField(context)),
                      TextField(
                        controller: _town,
                        textInputAction: TextInputAction.next,
                        autofillHints: const <String>[
                          AutofillHints.addressCity,
                        ],
                        decoration: InputDecoration(
                          labelText: texts.fieldTown,
                          errorText: fieldErrorText(fields['town'], texts),
                        ),
                      ),
                      SizedBox(height: aboveField(context)),
                    ],
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const <String>[AutofillHints.email],
                      decoration: InputDecoration(
                        labelText: texts.fieldEmail,
                        errorText: fieldErrorText(fields['email'], texts),
                      ),
                    ),
                    SizedBox(height: aboveField(context)),
                    TextField(
                      controller: _password,
                      scrollPadding: aboveKeyboard,
                      obscureText: _obscure,
                      textInputAction: TextInputAction.done,
                      autofillHints: <String>[
                        _isJoin
                            ? AutofillHints.newPassword
                            : AutofillHints.password,
                      ],
                      onSubmitted: (_) => unawaited(_submit(locale)),
                      decoration: InputDecoration(
                        labelText: texts.fieldPassword,
                        errorText: fieldErrorText(fields['password'], texts),
                        suffixIcon: IconButton(
                          tooltip: _obscure
                              ? texts.showPassword
                              : texts.hidePassword,
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (showBanner) ...<Widget>[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    problemText(_problem!, texts),
                    style: theme.textTheme.bodyMedium?.copyWith(color: ink.bad),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : () => unawaited(_submit(locale)),
                child: Text(_isJoin ? texts.join : texts.signIn),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
