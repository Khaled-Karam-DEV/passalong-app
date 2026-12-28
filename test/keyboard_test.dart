import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:passalong/pages/order_page.dart';
import 'package:passalong/parts/filter_sheet.dart';
import 'package:passalong/parts/focus_ring.dart';
import 'package:passalong/parts/tag.dart';
import 'package:passalong/parts/tokens.dart';

import 'visit.dart';
import 'walk.dart';

/// All that can be pressed on the page now, as a screen reader knows it.
List<SemanticsNode> _pressable(WidgetTester tester) {
  final found = <SemanticsNode>[];
  void look(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.hasAction(SemanticsAction.tap) && !data.flagsCollection.isHidden) {
      found.add(node);
    }
    if (node.mergeAllDescendantsIntoThisNode) {
      return;
    }
    node.visitChildren((SemanticsNode child) {
      look(child);
      return true;
    });
  }

  look(
    tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return found;
}

String _name(SemanticsNode node) {
  final data = node.getSemanticsData();
  return '${data.label} ${data.hint} ${data.tooltip} ${data.value}'.trim();
}

/// The page behind a dialog is closed with Escape, and inside a group of round
/// buttons the arrows go on. Both have their own test below.
bool _hasOtherKeys(SemanticsNode node) =>
    const <String>{'Dismiss', 'Scrim'}.contains(_name(node)) ||
    node.getSemanticsData().flagsCollection.isInMutuallyExclusiveGroup;

/// The button or field that hears the keyboard now.
Element? _focused() => FocusManager.instance.primaryFocus?.context as Element?;

/// Where the line is drawn that shows what has the keyboard.
Rect? _ring(WidgetTester tester) =>
    (tester.widget<CustomPaint>(find.byKey(FocusRing.line)).foregroundPainter!
            as RingPainter)
        .at
        .value;

/// A field shows it itself, with its own border.
bool _isField() =>
    _focused()?.findAncestorWidgetOfExactType<EditableText>() != null;

/// Tab, until the keyboard is on [finder].
Future<void> _tabTo(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 60; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    final now = _focused();
    if (now != null &&
        find
            .descendant(
              of: finder,
              matching: find.byElementPredicate((Element one) => one == now),
              matchRoot: true,
            )
            .evaluate()
            .isNotEmpty) {
      return;
    }
  }
  fail('Tab never came to $finder');
}

void main() {
  testWidgets('a line shows what has the keyboard, and a finger needs none', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    expect(_ring(tester), isNull);
    await _tabTo(
      tester,
      find.ancestor(
        of: find.textContaining(chair),
        matching: find.byType(InkWell),
      ),
    );
    final card = _ring(tester)!;
    // It goes with the page. Here and there it ends where the page ends.
    final list = Scrollable.of(_focused()!).position;
    list.jumpTo(list.pixels + 40);
    await tester.pumpAndSettle();
    expect(_ring(tester)!.bottom, lessThanOrEqualTo(card.bottom));
    expect(_ring(tester), isNot(card));
    await visit.say(visit.texts.navMine);
    expect(_ring(tester), isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(_ring(tester), isNotNull);
    await visit.end();
  });

  testWidgets('after the last button Tab brings the first one into view', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final search = find.ancestor(
      of: find.text(visit.texts.searchHint),
      matching: find.byType(InkWell),
    );
    await _tabTo(tester, search);
    final list = Scrollable.of(_focused()!).position;
    // Down over many things, and round to the top again.
    for (var i = 0; i < 40 && list.pixels <= 300; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
    }
    expect(list.pixels, greaterThan(300));
    await _tabTo(tester, search);
    expect(search.hitTestable(), findsOneWidget);
    expect(_ring(tester), isNotNull);
    await visit.end();
  });

  test('Android draws no second line around the whole app', () {
    for (final folder in <String>['values', 'values-night']) {
      final theme = File('android/app/src/main/res/$folder/styles.xml');
      expect(
        theme.readAsStringSync(),
        matches(RegExp('defaultFocusHighlightEnabled"[^>]*>false<')),
        reason: folder,
      );
    }
  });

  test('the line is easy to see on everything it lies on', () {
    for (final ink in const <Ink>[Ink.light, Ink.dark]) {
      for (final below in <Color>[ink.page, ink.card, ink.raised]) {
        final a = ink.stamp.computeLuminance() + 0.05;
        final b = below.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThan(3));
      }
    }
  });

  testWidgets('Tab reaches all that a finger can press, on every page', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final visit = await Visit.begin(tester, size: const Size(412, 6000));
    final wrong = <String>[];
    var reached = 0;
    await Walk(visit).everywhere((String page) async {
      final wanted = <int, String>{
        for (final node in _pressable(tester))
          if (!_hasOtherKeys(node)) node.id: _name(node),
      };
      final met = <int>{};
      for (var i = 0; i < wanted.length + 15; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        // Once more, for what had to be scrolled into view.
        await tester.pump();
        final node = FocusManager.instance.primaryFocus;
        if (node != null && node is! FocusScopeNode && !_isField()) {
          final ring = _ring(tester);
          if (ring == null || !ring.contains(node.rect.center)) {
            wrong.add('$page: nothing shows ${node.context?.widget}, $ring');
          }
        }
        for (final node in _pressable(tester)) {
          if (node.getSemanticsData().flagsCollection.isFocused ==
              Tristate.isTrue) {
            met.add(node.id);
          }
        }
      }
      reached += met.length;
      for (final MapEntry(key: id, value: name) in wanted.entries) {
        if (!met.contains(id)) {
          wrong.add('$page: "$name"'.replaceAll('\n', ' / '));
        }
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    });
    expect(wrong, isEmpty, reason: wrong.join('\n'));
    expect(reached, greaterThan(300));
    await visit.end();
    handle.dispose();
  });

  for (final key in <LogicalKeyboardKey>[
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.space,
  ]) {
    testWidgets('a whole sale with ${key.keyLabel}, without a finger', (
      tester,
    ) async {
      final visit = await Visit.begin(tester);
      final texts = visit.texts;
      Future<void> press(Finder finder) async {
        await _tabTo(tester, finder);
        // What has the keyboard can also be seen.
        expect(
          find.byElementPredicate((it) => it == _focused()).hitTestable(),
          findsOneWidget,
        );
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }

      await press(find.widgetWithText(TextButton, texts.demoOpen));
      await press(
        find.widgetWithText(
          OutlinedButton,
          texts.demoPersonButton(
            '\u2068Omar Haddad\u2069',
            '\u2068Alexandria\u2069',
          ),
        ),
      );
      await press(find.bySemanticsLabel(RegExp(chair)));
      await press(find.byType(FilledButton));
      await press(find.byType(FilledButton));
      expect(find.byType(OrderPage), findsOneWidget);
      await press(
        find.widgetWithText(
          TextButton,
          texts.demoGoOnAs('\u2068Nadia Selim\u2069'),
        ),
      );
      await press(find.widgetWithText(FilledButton, texts.orderHandedOver));
      await press(
        find.widgetWithText(
          TextButton,
          texts.demoGoOnAs('\u2068Omar Haddad\u2069'),
        ),
      );
      final right = find.widgetWithText(FilledButton, texts.orderRight);
      await press(right);
      // Escape says no, and the keyboard is back where it was.
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.descendant(
          of: right,
          matching: find.byElementPredicate((it) => it == _focused()),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
      await press(find.widgetWithText(FilledButton, texts.sure));
      expect(find.byType(Tag), findsOneWidget);
      await visit.end();
    });
  }

  testWidgets('arrows go through the reasons', (tester) async {
    final visit = await Visit.begin(tester, size: const Size(412, 2400));
    final texts = visit.texts;
    await visit.be('Omar');
    await visit.openThing(chair);
    await visit.say(texts.reportStart);
    await _tabTo(tester, find.byType(RadioListTile<String>).first);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    final group = tester.widget<RadioGroup<String>>(
      find.byType(RadioGroup<String>),
    );
    final all = tester.widgetList<Radio<String>>(find.byType(Radio<String>));
    expect(group.groupValue, all.elementAt(2).value);
    await visit.end();
  });

  testWidgets(
    'Escape closes the filters, and the keyboard is on their button',
    (tester) async {
      final visit = await Visit.begin(tester);
      final texts = visit.texts;
      await visit.press(find.text(texts.searchHint));
      final filters = find.byTooltip(texts.filters);
      await _tabTo(tester, filters);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(FilterSheet), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(FilterSheet), findsNothing);
      expect(
        find.descendant(
          of: filters,
          matching: find.byElementPredicate((it) => it == _focused()),
        ),
        findsOneWidget,
      );
      await visit.end();
    },
  );
}
