import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/data/trusts.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/item_page.dart';
import 'package:passalong/pages/mine_page.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/close_account.dart';
import 'package:passalong/parts/filter_sheet.dart';
import 'package:passalong/parts/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> checkBothLocales(
    WidgetTester tester,
    Widget Function(Choices choices) buildPage,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
      final choices = await Choices.load();
      await choices.setLocale(locale);
      addTearDown(choices.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme(),
          darkTheme: darkTheme(),
          locale: locale,
          localizationsDelegates: Texts.localizationsDelegates,
          supportedLocales: Texts.supportedLocales,
          home: buildPage(choices),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'Overflow in ${locale.languageCode}',
      );
    }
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

  testWidgets('StartPage / LookAround has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop();
    await checkBothLocales(
      tester,
      (Choices choices) => StartPage(
        deals: quietDeals(shop),
        shop: shop,
        session: session,
        choices: choices,
        photoPicker: FakePhotoPicker(),
      ),
    );
  });

  testWidgets('SearchPage has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkBothLocales(
      tester,
      (_) => SearchPage(
        shop: shop,
        photoPicker: FakePhotoPicker(),
        initialQuery: const SearchQuery(q: 'kettle'),
      ),
    );
  });

  testWidgets('ItemPage has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkBothLocales(
      tester,
      (_) => ItemPage(
        itemId: '33333333-3333-3333-3333-333333333331',
        shop: shop,
        photoPicker: FakePhotoPicker(),
      ),
    );
  });

  testWidgets('PutUpPage has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkBothLocales(
      tester,
      (_) => PutUpPage(
        shop: shop,
        photoPicker: FakePhotoPicker(),
        editingItem: Item.fromJson(sampleItemMap(state: 'draft', mine: true)),
      ),
    );
  });

  testWidgets('MinePage has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop();
    await checkBothLocales(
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

  testWidgets('SignInPage has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop(demo: true);
    await checkBothLocales(
      tester,
      (_) => SignInPage(session: session, shop: shop, popOnSuccess: false),
    );
  });

  testWidgets('FilterSheet has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (_, shop) = await makeSignedInShop();
    await checkBothLocales(
      tester,
      (_) => Scaffold(
        body: FilterSheet(
          initial: const SearchQuery(priceFrom: 1000, priceTo: 5000),
          categories: shop.categories,
          currency: shop.rules.currency,
        ),
      ),
    );
  });

  testWidgets('CloseAccount has no overflow at 320px 2.0x', (
    WidgetTester tester,
  ) async {
    final (session, shop) = await makeSignedInShop();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    for (final locale in const <Locale>[Locale('en'), Locale('ar')]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme(),
          locale: locale,
          localizationsDelegates: Texts.localizationsDelegates,
          supportedLocales: Texts.supportedLocales,
          home: Scaffold(
            body: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsetsDirectional.all(16),
                child: CloseAccount(
                  key: UniqueKey(),
                  trusts: Trusts(shop.api),
                  session: session,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'closed $locale');
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'open $locale');
    }
  });
}
