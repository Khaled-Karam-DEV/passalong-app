import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/acting.dart';
import '../parts/format.dart';
import '../parts/look.dart';
import '../parts/small.dart';
import '../parts/tokens.dart';
import 'demo_scope.dart';

/// On a talk or an order of the demo: be the other side, let time pass, or
/// decide what the staff would decide. Shows nothing with a real server.
class DemoTools extends StatefulWidget {
  const DemoTools({
    super.key,
    required this.other,
    required this.samePage,
    this.order,
    this.onChanged,
  });

  final Person other;

  /// Builds this page again, for the other person.
  final Widget Function() samePage;
  final Order? order;
  final VoidCallback? onChanged;

  @override
  State<DemoTools> createState() => _DemoToolsState();
}

class _DemoToolsState extends State<DemoTools> with Acting<DemoTools> {
  Future<void> _goOnAsOther(DemoScope scope) async {
    final navigator = Navigator.of(context);
    final page = widget.samePage;
    final done = await act(
      'as ${widget.other.id}',
      (_) => scope.session.goOnAs(widget.other.id),
    );
    if (done && navigator.mounted) {
      // Pages of the other person must not stay below.
      unawaited(
        navigator.pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (BuildContext context) => page()),
          (Route<void> route) => route.isFirst,
        ),
      );
    }
  }

  Future<void> _change(String what, Future<void> Function() run) async {
    if (await act(what, (_) => run())) {
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = DemoScope.of(context);
    if (scope == null) {
      return const SizedBox.shrink();
    }
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final order = widget.order;
    final waits =
        order != null &&
        const <OrderState>{
          OrderState.toPay,
          OrderState.held,
          OrderState.sent,
        }.contains(order.state);
    final wrong = order != null && order.state == OrderState.problem;
    final name = widget.other.name.trim();

    Widget button(String text, VoidCallback run) =>
        TextButton(onPressed: busy ? null : run, child: Text(text));

    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: ink.raised,
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (wrong)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8, end: 8),
              child: Text(
                texts.demoDecideHelp,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 4),
                child: Text(texts.demoShort, style: theme.textTheme.bodySmall),
              ),
              if (name.isNotEmpty)
                button(
                  texts.demoGoOnAs(own(name)),
                  () => unawaited(_goOnAsOther(scope)),
                ),
              if (waits)
                button(
                  texts.demoDayLater,
                  () => unawaited(_change('day', scope.demo.letADayPass)),
                ),
              if (wrong) ...<Widget>[
                button(
                  texts.demoDecideBuyer,
                  () => unawaited(
                    _change(
                      'buyer',
                      () => scope.demo.decide(order.id, forBuyer: true),
                    ),
                  ),
                ),
                button(
                  texts.demoDecideSeller,
                  () => unawaited(
                    _change(
                      'seller',
                      () => scope.demo.decide(order.id, forBuyer: false),
                    ),
                  ),
                ),
              ],
            ],
          ),
          ProblemLine(problem: problem),
        ],
      ),
    );
  }
}
