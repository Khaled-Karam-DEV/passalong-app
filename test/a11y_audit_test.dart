import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/draft_controller.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:passalong/parts/item_body.dart';
import 'package:passalong/parts/look.dart';
import 'package:passalong/parts/put_up_form.dart';
import 'package:passalong/parts/put_up_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'deal_fixtures.dart';
import 'test_fixtures.dart';

Widget _wrap(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
  theme: lightTheme(),
  locale: locale,
  localizationsDelegates: Texts.localizationsDelegates,
  supportedLocales: Texts.supportedLocales,
  home: home,
);

bool _hasLiveRegion(Finder textFinder) => find
    .ancestor(
      of: textFinder,
      matching: find.byWidgetPredicate(
        (Widget w) => w is Semantics && w.properties.liveRegion == true,
      ),
    )
    .evaluate()
    .isNotEmpty;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('pointing icons flip in Arabic RTL', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: CategoryPickerRow(
            label: 'الفئة',
            value: 'اختر فئة',
            hasValue: false,
            onTap: () {},
          ),
        ),
        locale: const Locale('ar'),
      ),
    );
    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);

    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: CategoryPickerRow(
            label: 'Category',
            value: 'Choose a category',
            hasValue: false,
            onTap: () {},
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);
    expect(find.byIcon(Icons.chevron_left), findsNothing);
  });

  testWidgets(
    'gallery exposes photo semantics, banners use liveRegion, filter tooltip counts, nav fits 320px 2x',
    (WidgetTester tester) async {
      final handle = tester.ensureSemantics();

      final cache = MemoryCache();
      final api = buildMockApi(signedIn: true);
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore('tok-1'),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      await session.restore();
      final item = Item.fromJson(sampleItemMap());
      final controller = DraftController(shop: shop)
        ..setProblem(ApiProblem(status: 0, code: 'photo_denied'));
      final choices = await Choices.load();
      addTearDown(() {
        choices.dispose();
        controller.dispose();
        shop.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: ItemBody(
              item: item,
              shop: shop,
              acting: false,
              error: ApiProblem(status: 503, code: 'unavailable'),
              onRefresh: () async {},
              onEdit: () {},
              onToggleLive: (_) {},
              onRemove: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel('Brass kettle, photo 1 of 2'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Could not reach the server'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(_hasLiveRegion(find.text('Could not reach the server')), isTrue);

      await tester.pumpWidget(
        _wrap(
          Scaffold(
            body: Column(
              children: <Widget>[
                SaveStatusBar(
                  status: SaveStatus.saving,
                  onReloadVersion: () {},
                ),
                Expanded(
                  child: SingleChildScrollView(
                    child: PutUpForm(
                      shop: shop,
                      controller: controller,
                      fieldKeys: const <String, GlobalKey>{},
                      onPickCategory: () {},
                      onTakePhoto: () {},
                      onPickGallery: () {},
                      onMoneyErrorChanged: (_, _) {},
                      onSubmit: () {},
                      submitting: false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(_hasLiveRegion(find.text('Saving')), isTrue);
      expect(
        _hasLiveRegion(
          find.text('Turn on camera or photo access in your phone settings'),
        ),
        isTrue,
      );

      final errApi = Api(
        baseUrl: 'http://example.test',
        client: MockClient((_) async => jsonProblem(401, 'wrong_password')),
      );
      final errSession = Session(api: errApi, tokenStore: MemoryTokenStore());
      final errShop = Shop(api: errApi, session: errSession, cache: cache);
      addTearDown(() {
        errShop.dispose();
        errSession.dispose();
      });
      await tester.pumpWidget(
        _wrap(
          SignInPage(session: errSession, shop: errShop, popOnSuccess: false),
        ),
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
      await tester.pumpAndSettle();
      expect(
        _hasLiveRegion(find.text('Email or password is not right')),
        isTrue,
      );

      await tester.pumpWidget(
        _wrap(
          SearchPage(
            shop: shop,
            photoPicker: FakePhotoPicker(),
            initialQuery: const SearchQuery(
              category: 'kitchen',
              town: 'Bristol',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip('Filters, 2 active'), findsOneWidget);

      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        _wrap(
          StartPage(
            deals: quietDeals(shop),
            shop: shop,
            session: session,
            choices: choices,
            photoPicker: FakePhotoPicker(),
          ),
          locale: const Locale('ar'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final navLabel = find.text('المحادثات').last;
      expect(
        find.ancestor(of: navLabel, matching: find.byType(FittedBox)),
        findsOneWidget,
      );
      expect(
        tester.widget<Text>(navLabel).overflow,
        isNot(TextOverflow.ellipsis),
      );
      handle.dispose();
    },
  );
}
