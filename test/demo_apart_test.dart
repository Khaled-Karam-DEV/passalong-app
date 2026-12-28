import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show MemoryJournal;
import 'package:passalong/app.dart';
import 'package:passalong/data/local_cache.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/demo/demo.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the app with a server knows nothing of the demo before it', () async {
    final phone = Directory.systemTemp.createTempSync('passalong_phone');
    addTearDown(() => phone.deleteSync(recursive: true));
    const folders = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(folders, (_) async => phone.path);
    addTearDown(() => messenger.setMockMethodCallHandler(folders, null));
    FlutterSecureStorage.setMockInitialValues(<String, String>{});

    final demo = await Demo.open(bundle: DiskFiles(), journal: MemoryJournal());
    final session = Session(
      api: demo.api,
      tokenStore: demo.tokens,
      cache: demo.cache,
    );
    addTearDown(session.dispose);
    final me = await session.demoSignIn(DemoPersonKind.buyer);
    final cards = ItemCards.fromJson(await demo.api.get('/api/items'));
    await demo.cache.writeHome(null, cards);
    await demo.cache.writeHome(me.id, cards);

    // The demo itself finds everything again.
    expect(await demo.tokens.read(), isNotEmpty);
    expect(await demo.cache.readLastMemberId(), me.id);
    expect(await demo.cache.readHome(null), isNotNull);

    // What the app with a server opens on the same phone.
    final real = LocalCache();
    expect(await const SecureTokenStore().read(), isNull);
    expect(await real.readLastMemberId(), isNull);
    expect(await real.readHome(null), isNull);
    expect(await real.readHome(me.id), isNull);
  });

  testWidgets('the app itself keeps the pages of the demo in its folder', (
    tester,
  ) async {
    final phone = Directory.systemTemp.createTempSync('passalong_phone');
    addTearDown(() => phone.deleteSync(recursive: true));
    const folders = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(folders, (_) async => phone.path);
    addTearDown(() => messenger.setMockMethodCallHandler(folders, null));
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FlutterSecureStorage.setMockInitialValues(<String, String>{});

    List<String> kept() => <String>[
      for (final file in phone.listSync(recursive: true).whereType<File>())
        file.path.substring(phone.path.length + 1).replaceAll(r'\', '/'),
    ];
    await tester.runAsync(() async {
      final demo = await Demo.open(
        bundle: DiskFiles(),
        journal: MemoryJournal(),
      );
      await tester.pumpWidget(
        App(api: demo.api, tokenStore: demo.tokens, demo: demo),
      );
      for (var i = 0; i < 100 && kept().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    expect(kept(), isNotEmpty);
    expect(kept(), everyElement(startsWith('demo/')));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
