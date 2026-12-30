import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/parts/calm.dart';

void main() {
  for (final (name, open) in <(String, void Function(BuildContext, Widget))>[
    (
      'a window',
      (BuildContext context, Widget close) => showDialog<void>(
        context: context,
        builder: (_) => Center(child: close),
      ),
    ),
    (
      'a page',
      (BuildContext context, Widget close) => Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => Center(child: close))),
    ),
  ]) {
    testWidgets('$name closes, and the second press reaches nothing below', (
      tester,
    ) async {
      final changes = PageChanges();
      var pressed = 0;
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[changes],
          builder: (_, Widget? child) => Calm(changes: changes, child: child!),
          home: Center(
            child: FilledButton(
              onPressed: () => pressed++,
              child: const Text('below'),
            ),
          ),
        ),
      );
      final context = tester.element(find.text('below'));
      open(
        context,
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('close'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pump(Calm.moment);

      final place = tester.getCenter(find.text('close'));
      await tester.tapAt(place);
      // Until the picture has changed, but not until the moment is over.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tapAt(place);
      await tester.pump();
      expect(pressed, 0);

      await tester.pump(Calm.moment);
      await tester.pumpAndSettle();
      expect(find.text('close'), findsNothing);
      await tester.tapAt(place);
      expect(pressed, 1);
    });
  }
}
