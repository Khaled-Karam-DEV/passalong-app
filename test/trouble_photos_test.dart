import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:passalong/data/photo_picker.dart';
import 'package:passalong/pages/order_page.dart';

import 'deal_fixtures.dart';
import 'deal_pages_test.dart' show app, press, useTallWindow;
import 'test_fixtures.dart';
import 'trust_test.dart' show orderPath, serverWith;

void main() {
  testWidgets(
    'mid-batch problem photo failure uploads remaining photos and retries with same key',
    (tester) async {
      useTallWindow(tester);
      final trust = trustJson(trouble: troubleJson());
      final server = serverWith(state: 'problem', trust: trust);
      var call = 0;
      server.answers['POST $orderPath/problem/photos'] = (_) {
        call++;
        if (call == 2) {
          throw http.ClientException('Lost answer on photo 2');
        }
        return jsonOk(trust, status: 201);
      };
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(
          deals,
          OrderPage(
            deals: deals,
            orderId: orderId,
            photoPicker: FakePhotoPicker(
              galleryPhotos: <PickedPhoto>[
                FakePhotoPicker.fakeImage('p1.jpg'),
                FakePhotoPicker.fakeImage('p2.jpg'),
                FakePhotoPicker.fakeImage('p3.jpg'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await press(tester, find.text('Add a photo'));
      final firstPass = server.askedFor('POST', '$orderPath/problem/photos');
      expect(firstPass, hasLength(3));
      final failedKey = firstPass[1].headers['Idempotency-Key'];
      expect(failedKey, isNotNull);
      expect(find.text('p2.jpg'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await press(tester, find.text('Try again'));
      final allCalls = server.askedFor('POST', '$orderPath/problem/photos');
      expect(allCalls, hasLength(4));
      expect(allCalls.last.headers['Idempotency-Key'], failedKey);
      expect(find.text('p2.jpg'), findsNothing);
    },
  );

  testWidgets(
    'problem photo picker handles denied permission and oversized photo',
    (tester) async {
      useTallWindow(tester);
      final server = serverWith(
        state: 'problem',
        trust: trustJson(trouble: troubleJson()),
      );
      server.answers['GET /api/rules'] = (_) =>
          jsonOk(<String, Object?>{...sampleRulesMap(), 'photoBytesMax': 10});
      final picker = FakePhotoPicker(
        galleryError: const PhotoPickException('photo_access_denied'),
      );
      final deals = await makeDeals(server);
      addTearDown(() => endDeals(deals));
      await tester.pumpWidget(
        app(
          deals,
          OrderPage(deals: deals, orderId: orderId, photoPicker: picker),
        ),
      );
      await tester.pumpAndSettle();

      await press(tester, find.text('Add a photo'));
      expect(
        find.text('Turn on camera or photo access in your phone settings'),
        findsOneWidget,
      );
      expect(server.askedFor('POST', '$orderPath/problem/photos'), isEmpty);

      picker
        ..galleryError = null
        ..galleryPhotos = <PickedPhoto>[
          PickedPhoto(bytes: Uint8List(20), filename: 'huge.jpg'),
        ];
      await press(tester, find.text('Add a photo'));
      expect(
        find.text('That photo is too large. Try a smaller one'),
        findsOneWidget,
      );
      expect(server.askedFor('POST', '$orderPath/problem/photos'), isEmpty);
    },
  );
}
