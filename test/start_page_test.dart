import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:passalong/app.dart';
import 'package:passalong/data/api.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/pages/search_page.dart';
import 'package:passalong/pages/sign_in_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('shows four tabs, headline, categories, and opens search', (
    WidgetTester tester,
  ) async {
    final choices = await Choices.load();
    addTearDown(choices.dispose);
    final picker = FakePhotoPicker();

    await tester.pumpWidget(
      App(
        choices: choices,
        api: buildMockApi(),
        tokenStore: MemoryTokenStore(),
        cache: MemoryCache(),
        photoPicker: picker,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Look around'), findsOneWidget);
    expect(find.text('Put up'), findsOneWidget);
    expect(find.text('Mine'), findsOneWidget);
    expect(find.text('Talks'), findsWidgets);
    expect(
      find.text('Things with a story, from people near you'),
      findsOneWidget,
    );
    expect(find.text('Brass kettle'), findsOneWidget);
    expect(find.text('Wool blanket'), findsOneWidget);
    expect(find.text('Kitchen'), findsOneWidget);
    expect(picker.retrieveCalls, 1);

    await tester.tap(find.text('Search things'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchPage), findsOneWidget);
  });

  testWidgets('recovers lost camera data at start and opens Put up tab', (
    WidgetTester tester,
  ) async {
    final choices = await Choices.load();
    addTearDown(choices.dispose);
    final picker = FakePhotoPicker(
      lostPhotos: <PickedPhoto>[FakePhotoPicker.fakeImage('lost.jpg')],
    );

    await tester.pumpWidget(
      App(
        choices: choices,
        api: buildMockApi(signedIn: true),
        tokenStore: MemoryTokenStore('tok-123'),
        cache: MemoryCache(),
        photoPicker: picker,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Put something up'), findsOneWidget);
    expect(picker.retrieveCalls, 1);
  });

  testWidgets('401 on an authenticated call opens SignInPage once', (
    WidgetTester tester,
  ) async {
    final choices = await Choices.load();
    addTearDown(choices.dispose);
    var reject = false;
    final api = Api(
      baseUrl: 'http://example.test',
      client: MockClient((http.Request request) async {
        final path = request.url.path;
        if (path == '/api/rules') {
          return jsonOk(sampleRulesMap());
        }
        if (path == '/api/categories') {
          return jsonOk(sampleCategoriesMap());
        }
        if (path == '/api/me') {
          return reject
              ? jsonProblem(401, 'not_signed_in')
              : jsonOk(sampleMeMap());
        }
        if (path == '/api/me/items') {
          return reject
              ? jsonProblem(401, 'not_signed_in')
              : jsonOk(<String, Object?>{'items': <Object?>[]});
        }
        if (path == '/api/items') {
          return jsonOk(sampleItemCardsMap());
        }
        return jsonProblem(404, 'not_found');
      }),
    );

    await tester.pumpWidget(
      App(
        choices: choices,
        api: api,
        tokenStore: MemoryTokenStore('tok-123'),
        cache: MemoryCache(),
        photoPicker: FakePhotoPicker(),
      ),
    );
    await tester.pumpAndSettle();

    reject = true;
    await api.get('/api/me').then((_) {}, onError: (Object _) {});
    await api.get('/api/me/items').then((_) {}, onError: (Object _) {});
    await tester.pumpAndSettle();

    expect(find.byType(SignInPage), findsOneWidget);
  });
}
