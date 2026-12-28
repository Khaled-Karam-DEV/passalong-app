import 'package:flutter/material.dart' hide Ink;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/shop.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/put_up_page.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/parts/filter_sheet.dart';
import 'package:passalong/parts/item_gallery.dart';
import 'package:passalong/parts/look.dart';

import 'deal_pages_test.dart' show useTallWindow;
import 'test_fixtures.dart';

Widget _wrap(Widget home, {Locale locale = const Locale('en')}) => MaterialApp(
  theme: lightTheme(),
  locale: locale,
  localizationsDelegates: Texts.localizationsDelegates,
  supportedLocales: Texts.supportedLocales,
  home: home,
);

void main() {
  testWidgets('ItemGallery clamps photo counter when photos are removed', (
    WidgetTester tester,
  ) async {
    final cache = MemoryCache();
    final api = buildMockApi();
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

    final threePhotos = Item.fromJson(
      sampleItemMap(
        photos: <Map<String, Object?>>[
          samplePhotoMap(id: 'p1'),
          samplePhotoMap(id: 'p2'),
          samplePhotoMap(id: 'p3'),
        ],
      ),
    );
    final onePhoto = Item.fromJson(
      sampleItemMap(photos: <Map<String, Object?>>[samplePhotoMap(id: 'p1')]),
    );
    final current = ValueNotifier<Item>(threePhotos);
    addTearDown(current.dispose);

    await tester.pumpWidget(
      _wrap(
        Scaffold(
          body: ValueListenableBuilder<Item>(
            valueListenable: current,
            builder: (BuildContext context, Item item, Widget? child) =>
                SingleChildScrollView(
                  child: ItemGallery(item: item, shop: shop),
                ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('3 of 3'), findsOneWidget);

    current.value = onePhoto;
    await tester.pumpAndSettle();
    // One photo needs no counter, and an old number would be wrong.
    expect(find.textContaining(' of '), findsNothing);
    expect(find.bySemanticsLabel(RegExp('photo 1 of 1')), findsOneWidget);
  });

  testWidgets('PutUpPage skips autosave on invalid price and warns on back', (
    WidgetTester tester,
  ) async {
    useTallWindow(tester);
    var putCalls = 0;
    final api = Api(
      baseUrl: 'http://example.test',
      token: 'tok-1',
      client: MockClient((http.Request request) async {
        if (request.url.path == '/api/me') return jsonOk(sampleMeMap());
        if (request.url.path == '/api/categories') {
          return jsonOk(sampleCategoriesMap());
        }
        if (request.method == 'PUT') {
          putCalls++;
          return jsonOk(sampleItemMap(mine: true, version: 2));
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
    await shop.loadCategories();
    addTearDown(() {
      shop.dispose();
      session.dispose();
    });
    final liveItem = Item.fromJson(sampleItemMap(state: 'live', mine: true));

    await tester.pumpWidget(
      _wrap(
        Builder(
          builder: (BuildContext context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => PutUpPage(
                    shop: shop,
                    photoPicker: FakePhotoPicker(),
                    editingItem: liveItem,
                  ),
                ),
              ),
              child: const Text('Open edit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open edit'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Price (USD)'),
      'abc',
    );
    await tester.pump();
    expect(find.text('Not valid'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Changed title',
    );
    await tester.pump(const Duration(seconds: 1));
    expect(putCalls, 0);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(putCalls, 0);
    expect(
      find.text(
        'Some prices are not valid, so your changes were not saved. Leave anyway?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PutUpPage), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.byType(PutUpPage), findsNothing);
    expect(putCalls, 0);
  });

  testWidgets(
    'FilterSheet validates prices, enforces maxLength, and stacks at 320px 2x',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final cache = MemoryCache();
      final api = buildMockApi();
      final session = Session(
        api: api,
        tokenStore: MemoryTokenStore(),
        cache: cache,
      );
      final shop = Shop(api: api, session: session, cache: cache);
      await shop.loadCategories();
      addTearDown(() {
        shop.dispose();
        session.dispose();
      });

      await tester.pumpWidget(
        _wrap(SearchPage(shop: shop, photoPicker: FakePhotoPicker())),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).maxLength, 100);

      SearchQuery? applied;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (BuildContext context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  applied = await showModalBottomSheet<SearchQuery>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => FilterSheet(
                      initial: const SearchQuery(),
                      categories: shop.categories,
                      currency: 'USD',
                    ),
                  );
                },
                child: const Text('Filters'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Filters'));
      await tester.pumpAndSettle();

      final fromFinder = find.widgetWithText(TextField, 'Price from');
      final toFinder = find.widgetWithText(TextField, 'Price to');
      final townFinder = find.widgetWithText(TextField, 'Town');
      await tester.ensureVisible(fromFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(townFinder).maxLength, 60);
      expect(
        tester.getTopLeft(toFinder).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(fromFinder).dy),
      );

      await tester.enterText(fromFinder, 'abc');
      await tester.ensureVisible(find.text('Show results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();
      expect(find.text('Not valid'), findsOneWidget);
      expect(applied, isNull);

      await tester.ensureVisible(fromFinder);
      await tester.pumpAndSettle();
      await tester.enterText(fromFinder, '50');
      await tester.ensureVisible(toFinder);
      await tester.pumpAndSettle();
      await tester.enterText(toFinder, '20');
      await tester.ensureVisible(find.text('Show results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();
      expect(find.text('Too small'), findsOneWidget);
      expect(applied, isNull);

      await tester.ensureVisible(toFinder);
      await tester.pumpAndSettle();
      await tester.enterText(toFinder, '60');
      await tester.ensureVisible(find.text('Show results'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show results'));
      await tester.pumpAndSettle();
      expect(applied?.priceFrom, 5000);
      expect(applied?.priceTo, 6000);
    },
  );
}
