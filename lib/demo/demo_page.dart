import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/acting.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/problems.dart';
import '../parts/small.dart';
import '../parts/status_rows.dart';
import 'demo_scope.dart';

/// What the demo is, whom to be, and how to begin it again.
class DemoPage extends StatefulWidget {
  const DemoPage({super.key});

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> with Acting<DemoPage> {
  late final DemoScope _scope = DemoScope.of(context)!;
  List<DemoPerson> _people = const <DemoPerson>[];
  ApiProblem? _noPeople;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _noPeople = null);
    try {
      final all = await _scope.session.getDemoPeople();
      if (mounted) {
        setState(() {
          _people = <DemoPerson>[
            for (final one in all)
              if (one.person != DemoPersonKind.staff) one,
          ];
        });
      }
    } on ApiProblem catch (error) {
      if (mounted) {
        setState(() => _noPeople = error);
      }
    }
  }

  Future<void> _be(DemoPersonKind person) async {
    final done = await act(
      'be ${person.wire}',
      (_) => _scope.session.demoSignIn(person),
    );
    if (done && mounted) {
      closePage<void>(context);
    }
  }

  Future<void> _dayLater() async {
    final texts = Texts.of(context);
    final said = ScaffoldMessenger.of(context);
    if (await act('day', (_) => _scope.demo.letADayPass())) {
      _scope.shop.itemsMayHaveChanged();
      said
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(texts.demoDayPassed)));
    }
  }

  Future<void> _again() async {
    final texts = Texts.of(context);
    final sure = await askSure(
      context,
      question: texts.demoAgainSure,
      yes: texts.demoAgainYes,
    );
    if (!sure || !mounted) {
      return;
    }
    final done = await act(
      'again',
      (_) => _scope.demo.beginAgain(_scope.session, _scope.shop),
    );
    if (done && mounted) {
      closePage<void>(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: Look.of(context).ink.ink2,
    );
    final steps = <String>[
      texts.demoStep1,
      texts.demoStep2,
      texts.demoStep3,
      texts.demoStep4,
      texts.demoStep5,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(texts.demoTitle)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.all(16),
          children: <Widget>[
            Text(texts.demoIntro, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(kIsWeb ? texts.demoKeptWeb : texts.demoKept, style: quiet),
            const SizedBox(height: 24),
            Text(texts.demoHeading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final one in _people) ...<Widget>[
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 56),
                ),
                onPressed: busy ? null : () => unawaited(_be(one.person)),
                child: Text(
                  texts.demoPersonButton(own(one.name), own(one.town)),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (_noPeople case final ApiProblem noPeople)
              RetryRow(
                message: problemText(noPeople, texts),
                onRetry: () => unawaited(_load()),
              ),
            ProblemLine(problem: problem),
            const SizedBox(height: 16),
            Text(texts.demoStepsHeading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 24),
                      child: Text(
                        '${index + 1}',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    Expanded(
                      child: Text(step, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            Text(texts.demoClockHeading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(texts.demoClockHelp, style: quiet),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: busy ? null : () => unawaited(_dayLater()),
                child: Text(texts.demoDayLater),
              ),
            ),
            const SizedBox(height: 24),
            Text(texts.demoAgain, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: busy ? null : () => unawaited(_again()),
                child: Text(texts.demoAgainYes),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
