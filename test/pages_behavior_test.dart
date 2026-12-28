import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/parts/look.dart';

import 'test_fixtures.dart';

Widget _app(Widget home) {
  return MaterialApp(
    theme: lightTheme(),
    localizationsDelegates: Texts.localizationsDelegates,
    supportedLocales: Texts.supportedLocales,
    home: home,
  );
}

void main() {
  testWidgets('Search debounces 300 ms and shows similar notice', (
    WidgetTester tester,
  ) async {
    final queries = <String>[];
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/items') {
          queries.add(request.url.queryParameters['q'] ?? '');
          return jsonOk(sampleItemCardsMap(similar: true));
        }
        return jsonOk(sampleCategoriesMap());
      }),
    );
    final cache = MemoryCache();
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });

    await tester.pumpWidget(
      _app(SearchPage(shop: shop, photoPicker: FakePhotoPicker())),
    );
    await tester.enterText(find.byType(TextField), 'te');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'tea');
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expect(queries, <String>['tea']);
    expect(find.text('Similar things. Nothing fits exactly'), findsOneWidget);
  });

  testWidgets('Item page shows photo counter, reserved stamp, and gone state', (
    WidgetTester tester,
  ) async {
    final cache = MemoryCache();
    final api = buildMockApi(
      itemOverride: sampleItemMap(state: 'reserved', mine: true),
    );
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore('tok-123'),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });

    await tester.pumpWidget(
      _app(
        ItemPage(
          itemId: '33333333-3333-3333-3333-333333333331',
          shop: shop,
          photoPicker: FakePhotoPicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.text('RESERVED'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Hand over in Bristol'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Hand over in Bristol'), findsOneWidget);

    final goneApi = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path.endsWith('/like-it')) {
          return jsonOk(sampleItemCardsMap());
        }
        return jsonProblem(404, 'item_gone');
      }),
    );
    final goneSession = Session(
      api: goneApi,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final goneShop = Shop(api: goneApi, session: goneSession, cache: cache);
    addTearDown(() {
      goneShop.dispose();
      goneSession.dispose();
    });

    await tester.pumpWidget(
      _app(
        ItemPage(
          // A new page, as in the app, not the old one with other data.
          key: UniqueKey(),
          itemId: 'gone-1',
          shop: goneShop,
          photoPicker: FakePhotoPicker(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('This one is gone'), findsOneWidget);
    expect(find.text('Others like it'), findsOneWidget);
  });

  testWidgets('SignIn shows demo people when demo is true and too_many wait', (
    WidgetTester tester,
  ) async {
    final cache = MemoryCache();
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/rules') {
          return jsonOk(sampleRulesMap(demo: true));
        }
        if (request.url.path == '/api/demo/people') {
          return jsonOk(sampleDemoPeopleMap());
        }
        if (request.url.path == '/api/sessions') {
          return jsonProblem(429, 'too_many', retryAfter: 30);
        }
        return jsonProblem(404, 'not_found');
      }),
    );
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore(),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });

    await tester.pumpWidget(
      _app(SignInPage(session: session, shop: shop, popOnSuccess: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sam, Leeds'), findsOneWidget);
    expect(find.text('Nadia, Bristol'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();

    expect(find.text('Too many tries. Wait 30 seconds'), findsOneWidget);
  });

  testWidgets('PutUp shows missing field errors on publish', (
    WidgetTester tester,
  ) async {
    final cache = MemoryCache();
    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-123',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/me') {
          return jsonOk(sampleMeMap());
        }
        if (request.url.path == '/api/items' && request.method == 'POST') {
          return jsonOk(
            sampleItemMap(
              id: 'draft-1',
              title: '',
              state: 'draft',
              mine: true,
              photos: <Map<String, Object?>>[],
            ),
            status: 201,
          );
        }
        if (request.url.path == '/api/items/draft-1/publish') {
          return jsonProblem(
            400,
            'invalid',
            fields: <String, String>{
              'photos': 'missing',
              'title': 'missing',
              'price': 'missing',
            },
          );
        }
        return jsonOk(sampleCategoriesMap());
      }),
    );
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore('tok-123'),
      cache: cache,
    );
    await session.restore();
    final shop = Shop(api: api, session: session, cache: cache);
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });

    await tester.pumpWidget(
      _app(PutUpPage(shop: shop, photoPicker: FakePhotoPicker())),
    );
    await tester.pumpAndSettle();

    final submit = find.widgetWithText(FilledButton, 'Put it up');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('Needed'), findsWidgets);
  });
}
