// The real app in front of a camera that never stutters: time moves on by one
// sixtieth of a second for each picture, however long the picture takes.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:market/market.dart' show Call, MemoryJournal;
import 'package:passalong/app.dart';
import 'package:passalong/data/choices.dart';
import 'package:passalong/data/models.dart';
import 'package:passalong/data/session.dart';
import 'package:passalong/data/token_store.dart';
import 'package:passalong/demo/demo.dart';
import 'package:passalong/l10n/made/texts.dart';
import 'package:passalong/pages/start_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/test_fixtures.dart';

typedef Json = Map<String, Object?>;

const String chair = 'Mustard armchair, 1960s';

/// Who buys, and who sells the chair.
const DemoPersonKind omar = DemoPersonKind.buyer;
const DemoPersonKind nadia = DemoPersonKind.seller;

const Duration picture = Duration(microseconds: 16667);

/// It is always the same morning, whenever this is filmed.
final DateTime morning = DateTime(2026, 12, 30, 10, 24);

final GlobalKey lens = GlobalKey();

String setting(String name) =>
    Platform.environment[name] ?? (throw StateError('$name is not set'));

/// Writes each picture into a film, and where the finger was.
class Camera {
  Camera(this.tester, this.name, {this.ratio = 2.75});

  final WidgetTester tester;
  final String name;
  final double ratio;
  final Map<String, int> marks = <String, int>{};
  final List<List<num>> touches = <List<num>>[];
  late final Process _ffmpeg;
  int pictures = 0;

  Future<void> roll() => tester.runAsync(() async {
    final size =
        tester.view.physicalSize / tester.view.devicePixelRatio * ratio;
    final file = File('${setting('FOOTAGE')}/$name.mp4');
    // A failed take must not leave the old one in its place.
    if (file.existsSync()) {
      file.deleteSync();
    }
    _ffmpeg = await Process.start(setting('FFMPEG'), <String>[
      ...'-v error -y -f rawvideo -pix_fmt rgba'.split(' '),
      ...<String>['-s', '${size.width.ceil()}x${size.height.ceil()}'],
      ...'-r 60 -i - -vf'.split(' '),
      'pad=ceil(iw/2)*2:ceil(ih/2)*2,scale=out_color_matrix=bt709:out_range=tv,format=yuv420p',
      ...'-colorspace bt709 -color_primaries bt709 -color_trc bt709'.split(' '),
      ...'-c:v libx264 -preset fast -crf 11 -g 10'.split(' '),
      file.path,
    ]);
    unawaited(_ffmpeg.stderr.transform(utf8.decoder).forEach(stdout.write));
  });

  Future<void> shoot(int count) async {
    final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(lens));
    for (var i = 0; i < count; i++) {
      await tester.pump(picture);
      await tester.runAsync(() async {
        final image = await box.toImage(pixelRatio: ratio);
        final data = await image.toByteData();
        image.dispose();
        _ffmpeg.stdin.add(data!.buffer.asUint8List());
        await _ffmpeg.stdin.flush();
      });
      pictures++;
    }
  }

  void mark(String what) => marks[what] = pictures;

  /// A finger comes down, stays for a moment and goes.
  Future<void> tap(Finder finder, String what) async {
    final place = tester.getCenter(finder);
    mark(what);
    touches.add(<num>[pictures, place.dx.round(), place.dy.round()]);
    final finger = await tester.startGesture(place);
    await shoot(7);
    await finger.up();
  }

  Future<void> done() => tester.runAsync(() async {
    await _ffmpeg.stdin.close();
    if (await _ffmpeg.exitCode != 0) {
      throw StateError('ffmpeg stopped');
    }
    File('${setting('FOOTAGE')}/$name.json').writeAsStringSync(
      jsonEncode(<String, Object>{
        'pictures': pictures,
        'marks': marks,
        'touches': touches,
      }),
    );
  });
}

/// One sharp picture of what is there now. What nothing covers stays clear.
Future<void> still(WidgetTester tester, String path, {double ratio = 3}) async {
  final box = tester.renderObject<RenderRepaintBoundary>(find.byKey(lens));
  await tester.runAsync(() async {
    final image = await box.toImage(pixelRatio: ratio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File(path)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

/// The letters and shadows of a phone, not those of a test.
Future<void> dress(WidgetTester tester) async {
  await tester.runAsync(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  debugDisableShadows = false;
}

/// Somebody with the app in the hand, and the shop inside it.
class Visitor {
  Visitor(this.tester, this.demo, this.now, this.texts);

  final WidgetTester tester;
  final Demo demo;
  final DateTime Function() now;
  final Texts texts;

  static Future<Visitor> open(
    WidgetTester tester, {
    String language = 'en',
    ThemeMode mode = ThemeMode.light,
    Size size = const Size(393, 852),
    DemoPersonKind? as,
    Future<void> Function(Visitor visitor)? before,
  }) async {
    await dress(tester);
    // It runs as a test, only the folder has another name.
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view
      ..devicePixelRatio = 3
      ..physicalSize = size * 3
      ..padding = const FakeViewPadding(top: 50 * 3, bottom: 20 * 3)
      ..viewPadding = const FakeViewPadding(top: 50 * 3, bottom: 20 * 3);
    addTearDown(tester.view.reset);
    final began = tester.binding.clock.now();
    DateTime now() =>
        morning.add(tester.binding.clock.now().difference(began)).toUtc();
    final demo = await Demo.open(
      bundle: DiskFiles(),
      journal: MemoryJournal(),
      tokens: MemoryTokenStore(),
      clock: now,
    );
    final choices = await Choices.load();
    await choices.setLocale(Locale(language));
    await choices.setThemeMode(mode);
    addTearDown(choices.dispose);
    final session = Session(
      api: demo.api,
      tokenStore: demo.tokens,
      cache: MemoryCache(),
    );
    addTearDown(session.dispose);
    final visitor = Visitor(tester, demo, now, lookupTexts(Locale(language)));
    if (as != null) {
      await session.demoSignIn(as);
    }
    await before?.call(visitor);
    await tester.pumpWidget(
      RepaintBoundary(
        key: lens,
        child: App(
          choices: choices,
          api: demo.api,
          session: session,
          cache: MemoryCache(),
          photoPicker: FakePhotoPicker(),
          demo: demo,
        ),
      ),
    );
    await visitor.settle();
    return visitor;
  }

  /// Lets time go by, for the app and for the photos that are being read.
  Future<void> settle([int pictures = 40]) async {
    for (var i = 0; i < pictures; i++) {
      await tester.pump(const Duration(milliseconds: 25));
      if (i.isEven) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
      }
    }
  }

  Future<void> press(Finder finder) async {
    await tester.ensureVisible(finder.first);
    await settle(20);
    await tester.tap(finder.first);
    await settle();
  }

  Future<void> say(String text) => press(find.text(text));

  Future<void> back() async {
    await tester.tap(find.byType(BackButton).last);
    await settle();
  }

  /// What somebody does on another phone.
  Json does(
    DemoPersonKind person,
    String method,
    String path, [
    Object? body,
    Map<String, String> query = const <String, String>{},
  ]) {
    Json ask(Call call) {
      final answer = demo.market.answer(call);
      if (answer.status >= 300) {
        throw StateError('$path: ${answer.json}');
      }
      return answer.json as Json? ?? const <String, Object?>{};
    }

    final visit = ask(
      Call(
        'POST',
        '/api/demo/sessions',
        body: <String, Object?>{'person': person.wire, 'keep': 'token'},
      ),
    );
    return ask(
      Call(
        method,
        path,
        query: query,
        token: visit['token']! as String,
        key: 'film-key-${++_key}',
        body: body,
      ),
    );
  }

  int _key = 0;

  String thingCalled(String title) {
    String? next;
    do {
      final page = does(omar, 'GET', '/api/items', null, <String, String>{
        'cursor': ?next,
      });
      for (final one in page['items']! as List<Object?>) {
        if ((one! as Json)['title'] == title) {
          return (one as Json)['id']! as String;
        }
      }
      next = page['next'] as String?;
    } while (next != null);
    throw StateError('Nothing is called $title');
  }

  /// Omar buys the chair from Nadia, up to [until]: paid, met or right.
  String sale({required String until, String title = chair}) {
    final item = thingCalled(title);
    final order =
        does(DemoPersonKind.buyer, 'POST', '/api/items/$item/orders')['id']!
            as String;
    void step(DemoPersonKind who, String what, [Object? body]) =>
        does(who, 'POST', '/api/orders/$order/$what', body);
    step(DemoPersonKind.buyer, 'pay', const <String, Object?>{'card': 'good'});
    if (until != 'paid') {
      step(DemoPersonKind.seller, 'send', const <String, Object?>{
        'tracking': '',
      });
    }
    if (until == 'right') {
      step(DemoPersonKind.buyer, 'right');
    }
    return order;
  }

  StartPage get start =>
      tester.widget<StartPage>(find.byType(StartPage, skipOffstage: false));

  /// Goes to a page as a press on its row would.
  Future<void> goTo(Widget page) async {
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push<void>(
            MaterialPageRoute<void>(builder: (BuildContext context) => page),
          ),
    );
    await settle(60);
  }

  /// Closes the app, so that no timer is left.
  Future<void> end() async {
    await tester.pumpWidget(const SizedBox());
    await settle(400);
    debugDisableShadows = true;
  }
}
