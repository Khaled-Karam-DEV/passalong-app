import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/pages/mine_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/close_account.dart';

import 'visit.dart';

void main() {
  testWidgets('who closes an account in the demo is told what stays', (
    tester,
  ) async {
    final visit = await Visit.begin(tester);
    final texts = visit.texts;
    final session = tester.widget<StartPage>(find.byType(StartPage)).session;
    await session.join(
      email: 'karima@example.test',
      password: 'long enough 1',
      name: 'Karima',
    );
    await tester.pumpAndSettle();
    await visit.say(texts.navMine);
    await tester.scrollUntilVisible(
      find.text(texts.closeHeading),
      300,
      scrollable: find
          .descendant(
            of: find.byType(MinePage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.byType(CloseAccount), findsOneWidget);
    expect(find.text(texts.closeBodyDemo), findsOneWidget);
    expect(find.text(texts.closeBody), findsNothing);
    await visit.end();
  });
}
