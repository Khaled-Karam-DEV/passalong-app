import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/mine_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/saved_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, useTallWindow;
import 'test_fixtures.dart';

Widget _simpleApp(Widget home) => MaterialApp(
  theme: lightTheme(),
  localizationsDelegates: Texts.localizationsDelegates,
  supportedLocales: Texts.supportedLocales,
  home: home,
);

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets(
    'StartPage Put up tab clears draft and timers on sign-out and user switch',
    (WidgetTester tester) async {
      final userA = sampleMeMap(
        id: '11111111-1111-1111-1111-111111111111',
        name: 'Nadia',
      );
      final userB = sampleMeMap(
        id: '22222222-2222-2222-2222-222222222222',
        name: 'Omar',
      );
      var current = userA;
      var postItems = 0;
      final server = FakeServer();
      server.answers['GET /api/items'] = (_) => jsonOk(sampleItemCardsMap());
      server.answers['GET /api/me'] = (_) => jsonOk(current);
      server.answers['GET /api/me/items'] = (_) =>
          jsonOk(<String, Object?>{'items': <Object?>[]});
      server.answers['POST /api/sessions'] = (_) => jsonOk(<String, Object?>{
        'token': 'tok-${current['name']}',
        'member': current,
      }, status: 201);
      server.answers['DELETE /api/sessions/current'] = (_) =>
          http.Response('', 204);
      server.answers['POST /api/items'] = (_) {
        postItems++;
        return jsonOk(
          sampleItemMap(id: 'draft-1', state: 'draft', mine: true),
          status: 201,
        );
      };
      final cache = MemoryCache();
      final api = Api(baseUrl: 'http://example.test', client: server.client);
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore('tok-Nadia'),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      final choices = await Choices.load();
      addTearDown(() {
        choices.dispose();
        shop.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        _simpleApp(
          StartPage(
            deals: quietDeals(shop),
            shop: shop,
            session: session,
            choices: choices,
            photoPicker: FakePhotoPicker(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Put up').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Title'),
        'User A secret kettle',
      );
      await tester.pump();

      await session.signOut();
      await tester.pump(const Duration(seconds: 2));
      expect(postItems, 0);
      expect(find.byType(SignInPage), findsNothing);

      current = userB;
      await session.signIn(email: 'b@example.test', password: 'password1234');
      await tester.pumpAndSettle();
      expect(find.text('User A secret kettle'), findsNothing);
      final titleField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Title'),
      );
      expect(titleField.controller?.text, isEmpty);
    },
  );

  testWidgets('PutUpPage catches denied permissions and passes gallery limit', (
    WidgetTester tester,
  ) async {
    useTallWindow(tester);
    final deals = await makeDeals(FakeServer());
    addTearDown(() => endDeals(deals));
    final picker = FakePhotoPicker(
      cameraError: const PhotoPickException('camera_access_denied'),
      galleryError: const PhotoPickException('photo_access_denied'),
    );

    await tester.pumpWidget(
      _simpleApp(PutUpPage(shop: deals.shop, photoPicker: picker)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Camera'));
    await tester.pumpAndSettle();
    expect(
      find.text('Turn on camera or photo access in your phone settings'),
      findsOneWidget,
    );

    await tester.tap(find.text('Gallery'));
    await tester.pumpAndSettle();
    expect(picker.lastGalleryLimit, deals.shop.rules.photosMax);
  });

  testWidgets(
    'StartPage uploads recovered photo after offline boot once signed in',
    (WidgetTester tester) async {
      var online = false;
      final server = FakeServer();
      server.answers['GET /api/items'] = (_) => jsonOk(sampleItemCardsMap());
      server.answers['GET /api/me'] = (_) => online
          ? jsonOk(sampleMeMap())
          : throw http.ClientException('offline');
      server.answers['GET /api/me/items'] = (_) =>
          jsonOk(<String, Object?>{'items': <Object?>[]});
      server.answers['POST /api/sessions'] = (_) =>
          jsonOk(sampleSessionMap(token: 'tok-live'), status: 201);
      server.answers['POST /api/items'] = (_) => jsonOk(
        sampleItemMap(
          id: 'draft-rec',
          state: 'draft',
          mine: true,
          photos: <Map<String, Object?>>[],
        ),
        status: 201,
      );
      server.answers['POST /api/items/draft-rec/photos'] = (_) => jsonOk(
        sampleItemMap(id: 'draft-rec', state: 'draft', mine: true, version: 2),
        status: 201,
      );

      final cache = MemoryCache();
      final api = Api(baseUrl: 'http://example.test', client: server.client);
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore('tok-old'),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      final choices = await Choices.load();
      final picker = FakePhotoPicker(
        lostPhotos: <PickedPhoto>[FakePhotoPicker.fakeImage('recovered.jpg')],
      );
      addTearDown(() {
        choices.dispose();
        shop.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        _simpleApp(
          StartPage(
            deals: quietDeals(shop),
            shop: shop,
            session: session,
            choices: choices,
            photoPicker: picker,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign in to put something up'), findsOneWidget);
      expect(server.askedFor('POST', '/api/items/draft-rec/photos'), isEmpty);
      online = true;
      await session.signIn(email: 'a@example.test', password: 'password1234');
      await tester.pumpAndSettle();
      expect(
        server.askedFor('POST', '/api/items/draft-rec/photos'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'SavedPage supports refresh on short list, supersedes paging, deduplicates, ignores empty next',
    (WidgetTester tester) async {
      useTallWindow(tester);
      final page2Gate = Completer<http.Response>();
      var firstPageCalls = 0;
      final server = FakeServer();
      server.answers['GET /api/me/saved'] = (http.Request request) {
        if (request.url.queryParameters['cursor'] == 'p2') {
          return page2Gate.future;
        }
        firstPageCalls++;
        if (firstPageCalls == 1) {
          return jsonOk(
            sampleItemCardsMap(
              next: 'p2',
              items: <Map<String, Object?>>[
                sampleItemCardMap(id: itemId, title: 'Brass kettle'),
              ],
            ),
          );
        }
        return jsonOk(
          sampleItemCardsMap(
            next: '',
            items: <Map<String, Object?>>[
              sampleItemCardMap(id: 'id-2', title: 'Wool blanket'),
              sampleItemCardMap(id: 'id-2', title: 'Wool blanket'),
            ],
          ),
        );
      };
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(deals, SavedPage(shop: deals.shop, photoPicker: FakePhotoPicker())),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<ListView>(find.byType(ListView)).physics,
        isA<AlwaysScrollableScrollPhysics>(),
      );
      await tester.tap(find.text('Older ones'));
      await tester.pump();
      await tester.tap(find.text('Brass kettle'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      page2Gate.complete(
        jsonOk(
          sampleItemCardsMap(
            items: <Map<String, Object?>>[
              sampleItemCardMap(id: 'id-3', title: 'Stale pan'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Wool blanket'), findsOneWidget);
      expect(find.text('Brass kettle'), findsNothing);
      expect(find.text('Stale pan'), findsNothing);
      expect(find.text('Older ones'), findsNothing);
    },
  );

  testWidgets(
    'MinePage cancels pagination and ignores results after sign-out',
    (WidgetTester tester) async {
      final page1Gate = Completer<http.Response>();
      var myItemsCalls = 0;
      final api = Api(
        baseUrl: 'http://example.test',
        client: MockClient((http.Request request) async {
          if (request.url.path == '/api/me') return jsonOk(sampleMeMap());
          if (request.url.path == '/api/sessions/current') {
            return http.Response('', 204);
          }
          if (request.url.path == '/api/me/items') {
            myItemsCalls++;
            return myItemsCalls == 1
                ? page1Gate.future
                : jsonProblem(401, 'not_signed_in');
          }
          return jsonOk(sampleRulesMap());
        }),
      );
      final cache = MemoryCache();
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore('tok-1'),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      await session.restore();
      final choices = await Choices.load();
      addTearDown(() {
        choices.dispose();
        shop.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        _simpleApp(
          Scaffold(
            body: MinePage(
              deals: quietDeals(shop),
              shop: shop,
              session: session,
              choices: choices,
              photoPicker: FakePhotoPicker(),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(myItemsCalls, 1);

      await session.signOut();
      await tester.pump();

      page1Gate.complete(
        jsonOk(<String, Object?>{
          'items': <Object?>[sampleItemMap(mine: true)],
          'next': 'page-2',
        }),
      );
      await tester.pumpAndSettle();

      expect(myItemsCalls, 1);
      expect(session.needsSignIn, isFalse);
      expect(find.text('Brass kettle'), findsNothing);
    },
  );
}
