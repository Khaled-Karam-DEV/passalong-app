import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/mine_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/stamp.dart';
import 'package:passalong/parts/tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> checkCurrentGuidelines(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    // The check reads pixels. Small thin letters are nearly all blurred edge,
    // so it would judge the blur. Letters of twice the size show their color,
    // and they still have to reach the 4.5 of small text.
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    await expectLater(
      tester,
      meetsGuideline(
        CustomMinimumContrastGuideline(
          // Stamps are tilted and tiny, see the test of their color below.
          finder: find.byElementPredicate(
            (Element e) =>
                e.widget is Text &&
                e.findAncestorWidgetOfExactType<OwnerStamp>() == null,
          ),
          description: 'Every text reaches 4.5',
        ),
      ),
    );
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
  }

  Future<void> checkGuidelines(
    WidgetTester tester,
    Widget Function(Choices choices) buildPage, {
    List<String> switchTabs = const <String>[],
  }) async {
    // Tall, so that the whole page is judged and no letter is cut by the edge.
    tester.view.physicalSize = const Size(412, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final handle = tester.ensureSemantics();

    for (final mode in const <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      final choices = await Choices.load();
      await choices.setThemeMode(mode);
      addTearDown(choices.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme(),
          darkTheme: darkTheme(),
          themeMode: mode,
          localizationsDelegates: Texts.localizationsDelegates,
          supportedLocales: Texts.supportedLocales,
          home: buildPage(choices),
        ),
      );
      await tester.pumpAndSettle();
      await checkCurrentGuidelines(tester);

      for (final tab in switchTabs) {
        await tester.tap(find.text(tab).last);
        await tester.pumpAndSettle();
        await checkCurrentGuidelines(tester);
      }
    }
    handle.dispose();
  }

  Future<(Session, Shop)> makeSignedInShop({bool demo = false}) async {
    final cache = MemoryCache();
    final api = buildMockApi(
      demo: demo,
      signedIn: true,
      itemOverride: sampleItemMap(mine: true),
    );
    final session = Session(
      api: api,
      tokenStore: MemoryTokenStore('tok-123'),
      cache: cache,
    );
    final shop = Shop(api: api, session: session, cache: cache);
    await session.restore();
    await shop.loadRules();
    await shop.loadCategories();
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });
    return (session, shop);
  }

  testWidgets('StartPage meets a11y guidelines on all tabs in light and dark', (
    WidgetTester tester,
  ) async {
    final server = FakeServer();
    server.answers['GET /api/items'] = (_) => jsonOk(sampleItemCardsMap());
    server.answers['GET /api/me/items'] = (_) => jsonOk(<String, Object?>{
      'items': <Object?>[sampleItemMap(mine: true)],
    });
    final deals = await makeDeals(server);
    addTearDown(() => endDeals(deals));
    await checkGuidelines(
      tester,
      (Choices choices) => StartPage(
        key: UniqueKey(),
        deals: deals,
        shop: deals.shop,
        session: deals.shop.session,
        choices: choices,
        photoPicker: FakePhotoPicker(),
      ),
      switchTabs: const <String>['Put up', 'Talks', 'Mine'],
    );
  });

  testWidgets('SearchPage meets a11y guidelines in light and dark', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkGuidelines(
      tester,
      (_) => SearchPage(
        shop: shop,
        photoPicker: FakePhotoPicker(),
        initialQuery: const SearchQuery(q: 'kettle'),
      ),
    );
  });

  testWidgets('ItemPage meets a11y guidelines in light and dark', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkGuidelines(
      tester,
      (_) => ItemPage(
        itemId: '33333333-3333-3333-3333-333333333331',
        shop: shop,
        photoPicker: FakePhotoPicker(),
      ),
    );
  });

  testWidgets('PutUpPage meets a11y guidelines in light and dark', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkGuidelines(
      tester,
      (_) => PutUpPage(
        shop: shop,
        photoPicker: FakePhotoPicker(),
        editingItem: Item.fromJson(sampleItemMap(state: 'draft', mine: true)),
      ),
    );
  });

  testWidgets('MinePage meets a11y guidelines in light and dark', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop();
    await checkGuidelines(
      tester,
      (Choices choices) => Scaffold(
        body: SafeArea(
          child: MinePage(
            deals: quietDeals(shop),
            shop: shop,
            session: session,
            choices: choices,
            photoPicker: FakePhotoPicker(),
          ),
        ),
      ),
    );
  });

  testWidgets('SignInPage meets a11y guidelines in light and dark', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop(demo: true);
    await checkGuidelines(
      tester,
      (_) => SignInPage(session: session, shop: shop, popOnSuccess: false),
    );
  });

  test('stamp ink reaches 4.5 on every surface', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance() + 0.05;
      final y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final ink in <Ink>[Ink.light, Ink.dark]) {
      expect(ratio(ink.stamp, ink.card), greaterThanOrEqualTo(4.5));
      expect(ratio(ink.stamp, ink.page), greaterThanOrEqualTo(4.5));
      expect(ratio(Ink.light.stamp, ink.tag), greaterThanOrEqualTo(4.5));
    }
  });
}
