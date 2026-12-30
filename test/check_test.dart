import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/check.dart';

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

  test('green is not enough: every test has to be there', () {
    const green = '00:01 +12: a test\n00:02 +13: All tests passed!\n';
    expect(testProblem(green, 13), isNull);
    expect(testProblem(green, 14), contains('Only 13'));
    expect(testProblem('00:02 +13 ~2: All tests passed!', 13), contains('2'));
    expect(testProblem('No tests ran.', 0), isNotNull);
  });
}
