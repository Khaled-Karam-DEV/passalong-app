import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check.dart';

/// Before the name of a file that GitHub gives as it is.
const String _ownFile =
    'https://github.com/Khaled-Karam-DEV/passalong-app/raw/main/';

void main() {
  test('a secret in a file is found, and never said aloud', () {
    // Put together here, or this file would be found too.
    final fakes = <String>[
      'AKIA${'Q' * 16}',
      'AIza${'x' * 35}',
      'ghp_${'x' * 36}',
      'xoxb-${'1' * 12}',
      'sk_live_${'x' * 24}',
      'sk-${'x' * 40}',
      '-----BEGIN RSA ${'PRIVATE'} KEY-----',
      'eyJ${'x' * 12}.eyJ${'x' * 12}.${'x' * 20}',
    ];
    for (final fake in fakes) {
      final found = secretsIn(
        'lib/a.dart',
        utf8.encode('first line\nfinal it = "$fake";\n'),
      );
      expect(found, hasLength(1), reason: fake);
      expect(found.single, startsWith('lib/a.dart:2 looks like '));
      expect(found.single, isNot(contains(fake)));
      final wide = <int>[
        0xFF,
        0xFE,
        for (final unit in 'first line\n$fake\n'.codeUnits) ...<int>[unit, 0],
      ];
      expect(secretsIn('notes.txt', wide), hasLength(1), reason: 'UTF-16');
    }
    expect(
      secretsIn(
        'lib/a.dart',
        utf8.encode('// The task-force-of-the-very-long-words-in-a-row asks\n'),
      ),
      isEmpty,
    );
  });

  test('files with secrets are known by their names, in any language', () {
    for (final name in const <String>[
      'android/key.properties',
      'upload.jks',
      'docs/clé.pem',
      'مفتاح.keystore',
      '.env',
      'server/.env.local',
    ]) {
      expect(isSecretFile(name), isTrue, reason: name);
    }
    expect(isSecretFile('.env.example'), isFalse);
    expect(isSecretFile('lib/main.dart'), isFalse);
  });

  test('GitHub runs the versions we know: whole commits, never a tag', () {
    final used = <String>[
      for (final file in Directory('.github/workflows').listSync())
        for (final line in (file as File).readAsLinesSync())
          if (line.contains('uses:')) line.split('uses:').last.trim(),
    ];
    expect(used, isNotEmpty);
    expect(used, everyElement(matches(r'^[\w./-]+@[0-9a-f]{40} # v[\d.]+$')));
  });

  test('GitHub looks at the lock file before anything can repair it', () {
    // "dart run" gets the packages by itself, and writes another lock file
    // when this one does not fit.
    final steps = <String>[
      for (final line in File('.github/workflows/check.yml').readAsLinesSync())
        if (line.contains('run:')) line.split('run:').last.trim(),
    ];
    expect(steps.first, 'flutter pub get --enforce-lockfile');
  });

  test('GitHub builds the app for the browser and for Android', () {
    final workflow = File('.github/workflows/check.yml').readAsStringSync();
    expect(workflow, contains('run: flutter build web --release'));
    expect(workflow, contains('run: flutter build apk --release'));
  });

  test('the first page in the browser waits in both languages', () {
    final page = File('web/index.html').readAsStringSync();
    expect(page, contains('Passalong is opening'));
    expect(page, contains('src="waiting.js"'));
    expect(
      File('web/waiting.js').readAsStringSync(),
      contains('يتم فتح Passalong'),
    );
    expect(page, contains('JavaScript to run'));
    expect(page, contains('يحتاج Passalong إلى JavaScript'));
  });

  test('a link that is shared has a picture', () {
    final page = File('web/index.html').readAsStringSync();
    final picture = RegExp(
      'property="og:image" content="([^"]+)"',
    ).firstMatch(page)![1]!;
    final bytes = File('web/$picture').readAsBytesSync();
    int number(int at) =>
        ByteData.sublistView(Uint8List.fromList(bytes)).getUint32(at);
    // The size stands in the head of a PNG, and again in the page.
    expect(<int>[number(16), number(20)], <int>[1200, 630]);
    expect(page, contains('property="og:image:width" content="1200"'));
    expect(page, contains('property="og:image:height" content="630"'));
    // The host puts the whole address in front of it.
    expect(File('tool/web_demo.sh').readAsStringSync(), contains(picture));
  });

  test('only main goes online, whatever another branch is called', () {
    final host = jsonDecode(File('vercel.json').readAsStringSync()) as Map;
    // A single star stops at a slash: "fix/this" would go online.
    expect((host['git'] as Map)['deploymentEnabled'], <String, bool>{
      '**': false,
      'main': true,
    });
  });

  test('the browser may fetch letters the app does not have, nothing more', () {
    final host = File('vercel.json').readAsStringSync();
    // Flutter asks this address for an emoji. Refused, it is an empty box.
    expect(
      RegExp('connect-src ([^;]+);').firstMatch(host)![1],
      "'self' blob: https://fonts.gstatic.com",
    );
    expect('https://'.allMatches(host.split('"headers"').last), hasLength(1));
  });

  test('every link of the read me is there, letter by letter', () {
    final listed =
        Process.runSync('git', <String>[
              'ls-files',
              '-z',
            ], stdoutEncoding: utf8).stdout
            as String;
    final files = listed.split('\x00').toSet();
    final text = File('README.md').readAsStringSync();
    final links = RegExp(r'\]\(([^)#]+)\)')
        .allMatches(text)
        .followedBy(RegExp('(?:src|href)="([^"]+)"').allMatches(text))
        .map((one) => one[1]!.replaceFirst(_ownFile, ''))
        .where((one) => !one.startsWith('http'))
        .toSet();
    // GitHub does not show a file as large as the film. It only gives it.
    expect(text, contains('(${_ownFile}media/passalong.mp4)'));
    expect(links, contains('media/passalong.mp4'));
    for (final link in links) {
      expect(files, contains(link));
    }
  });

  test('green is not enough: every test has to be there', () {
    const green = '00:01 +12: a test\n00:02 +13: All tests passed!\n';
    expect(testProblem(green, 13), isNull);
    expect(testProblem(green, 14), contains('Only 13'));
    expect(testProblem('00:02 +13 ~2: All tests passed!', 13), contains('2'));
    expect(testProblem('No tests ran.', 0), isNotNull);
  });
}
