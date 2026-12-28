import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/settings_section.dart';

import 'test_fixtures.dart';

void main() {
  testWidgets('two quick language choices: the last one stays', (
    WidgetTester tester,
  ) async {
    final sent = <String>[];
    final first = Completer<void>();
    final me = sampleMeMap(name: 'Nadia');
    me['language'] = 'en';
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.method == 'PUT') {
          final body = jsonDecode(request.body) as Map<String, Object?>;
          sent.add(body['language']! as String);
          if (sent.length == 1) {
            await first.future;
          }
          return jsonOk(<String, Object?>{...me, ...body});
        }
        return jsonOk(me);
      }),
    );
    final session = Session(api: api, tokenStore: MemoryTokenStore('saved'));
    addTearDown(session.dispose);
    await session.restore();
    final choices = Choices();
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme(),
        localizationsDelegates: Texts.localizationsDelegates,
        supportedLocales: Texts.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: SettingsSection(session: session, choices: choices),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('العربية'));
    await tester.pump();
    await tester.tap(find.text('English'));
    await tester.pump();
    expect(sent, <String>['ar'], reason: 'the second one waits');
    first.complete();
    await tester.pumpAndSettle();
    expect(sent, <String>['ar', 'en']);
    expect(session.member!.language.wire, 'en');
  });
}
