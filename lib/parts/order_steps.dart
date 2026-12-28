import 'package:flutter/material.dart' hide Ink;

import '../l10n/made/texts.dart';
import 'look.dart';

/// Reserved, paid, on its way, right. The ones behind us are marked.
class OrderSteps extends StatelessWidget {
  const OrderSteps({super.key, required this.done, this.handedOver = false});

  /// The two meet, so nothing is on its way.
  final bool handedOver;

  final int done;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final style = Theme.of(context).textTheme.bodyMedium;
    final names = <String>[
      texts.orderStepReserved,
      texts.orderStepPaid,
      handedOver ? texts.orderStepHandedOver : texts.orderStepSent,
      texts.orderStepRight,
    ];
    return Semantics(
      container: true,
      label: texts.orderStepsLabel,
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: <Widget>[
          for (final (index, name) in names.indexed)
            Semantics(
              label: index < done ? '$name, ${texts.orderStepDone}' : name,
              excludeSemantics: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Icon(
                    index < done
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 18,
                    color: index < done ? ink.stamp : ink.ink3,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    name,
                    style: style?.copyWith(
                      color: index < done ? ink.stamp : ink.ink2,
                      fontWeight: index < done
                          ? FontWeight.w500
                          : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
