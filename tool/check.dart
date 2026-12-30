// Every check of this project in one command: dart run tool/check.dart
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final watch = Stopwatch()..start();
  // Exactly the versions of the lock files. After a change of pubspec.yaml, run
  // `flutter pub get` once and look at what changed.
  const get = <String>['pub', 'get', '--enforce-lockfile'];
  final ready =
      await _run('packages', 'flutter', get) &&
      await _run('packages of the shop', 'dart', get, _shop) &&
      await _run('texts', 'flutter', <String>['gen-l10n']);
  if (!ready) {
    exit(1);
  }
  // The app and the shop are two folders, so they do not get in each other's way.
  final results = await Future.wait(<Future<bool>>[
    _files(),
    _all(<Future<bool> Function()>[
      () => _run('app: analyze', 'flutter', <String>['analyze', '--no-pub']),
      () => _test('app: test', 'flutter', <String>[
        '--no-pub',
      ], least: _leastAppTests),
    ]),
    _all(<Future<bool> Function()>[
      () => _run('shop: analyze', 'dart', <String>['analyze'], _shop),
      () => _test(
        'shop: test',
        'dart',
        const <String>[],
        least: _leastShopTests,
        folder: _shop,
      ),
    ]),
  ]);
  final good = results.every((one) => one);
  print('${good ? 'All good' : 'NOT good'}, ${watch.elapsed.inSeconds} s');
  exit(good ? 0 : 1);
}

const String _shop = 'packages/market';

/// A deleted test fails as loudly as a broken one. Raise these with new tests.
/// Lower them only when a test is taken away on purpose.
const int _leastAppTests = 302;
const int _leastShopTests = 47;

Future<bool> _all(List<Future<bool> Function()> steps) async {
  var good = true;
  for (final step in steps) {
    good = await step() && good;
  }
  return good;
}

Future<bool> _run(
  String name,
  String program,
  List<String> words, [
  String? folder,
]) async {
  final result = await Process.run(
    program,
    words,
    workingDirectory: folder,
    runInShell: true,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  final good = result.exitCode == 0;
  print('${good ? 'ok  ' : 'BAD '} $name');
  if (!good) {
    print('${result.stdout}\n${result.stderr}');
  }
  return good;
}

Future<bool> _test(
  String name,
  String program,
  List<String> words, {
  required int least,
  String? folder,
}) async {
  // The short reporters of a terminal and of GitHub end with other words.
  final result = await Process.run(
    program,
    <String>['test', '--reporter=expanded', ...words],
    workingDirectory: folder,
    runInShell: true,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  final output = result.stdout as String;
  final wrong = result.exitCode == 0
      ? testProblem(output, least)
      : '$output\n${result.stderr}';
  print('${wrong == null ? 'ok  ' : 'BAD '} $name');
  if (wrong != null) {
    print(wrong);
  }
  return wrong == null;
}

/// What is wrong although every test that ran is green.
String? testProblem(String output, int least) {
  final end = RegExp(
    r'\+(\d+)(?: ~(\d+))?: All tests passed!',
  ).allMatches(output).lastOrNull;
  if (end == null) {
    return 'Nobody can say how many tests ran';
  }
  if (end[2] != null) {
    return '${end[2]} tests were skipped';
  }
  final ran = int.parse(end[1]!);
  return ran < least ? 'Only $ran tests ran, at least $least must' : null;
}

/// What is in git: formatted, without secrets, both languages complete.
Future<bool> _files() async {
  // With -z a name with other letters comes as it is, not in quotes.
  final listed = await Process.run('git', <String>[
    'ls-files',
    '-z',
  ], stdoutEncoding: utf8);
  final files = (listed.stdout as String)
      .split('\x00')
      .where((file) => file.isNotEmpty && File(file).existsSync())
      .toList();
  final wrong = <String>[
    if (files.isEmpty) 'git shows no files',
    for (final file in files) ...<String>[
      if (isSecretFile(file)) '$file does not belong into git',
      ...secretsIn(file, File(file).readAsBytesSync()),
    ],
  ];
  Set<String> keys(String language) {
    final text = File('lib/l10n/app_$language.arb').readAsStringSync();
    final all = jsonDecode(text) as Map<String, Object?>;
    return all.keys.where((key) => !key.startsWith('@')).toSet();
  }

  final english = keys('en');
  final arabic = keys('ar');
  wrong.addAll(<String>[
    for (final key in english.difference(arabic)) '$key has no Arabic text',
    for (final key in arabic.difference(english)) '$key has no English text',
  ]);
  print('${wrong.isEmpty ? 'ok  ' : 'BAD '} files and texts');
  wrong.forEach(print);
  final formatted = await _run('format', 'dart', <String>[
    'format',
    '--output=none',
    '--set-exit-if-changed',
    ...files.where((file) => file.endsWith('.dart')),
  ]);
  return wrong.isEmpty && formatted;
}

bool isSecretFile(String file) => _secretFile.hasMatch(file);

/// Says where and of which kind, never the secret itself.
List<String> secretsIn(String file, List<int> bytes) {
  // No file is left out. A text in UTF-16 has a zero in every letter and looks
  // like a picture, but without the zeros it can be read.
  final lines = const LineSplitter().convert(
    latin1.decode(<int>[
      for (final byte in bytes)
        if (byte != 0) byte,
    ]),
  );
  return <String>[
    for (final (index, line) in lines.indexed)
      for (final MapEntry(key: kind, value: look) in _secrets.entries)
        if (look.hasMatch(line)) '$file:${index + 1} looks like $kind',
  ];
}

final Map<String, RegExp> _secrets = <String, RegExp>{
  'a private key': RegExp('-----BEGIN [A-Z ]*PRIVATE KEY'),
  'a key of AWS': RegExp(r'\b(AKIA|ASIA)[0-9A-Z]{16}\b'),
  'a key of Google': RegExp(r'\bAIza[0-9A-Za-z_-]{35}'),
  'a token of GitHub': RegExp(
    r'\b(gh[pousr]_[0-9A-Za-z]{36}|github_pat_[0-9A-Za-z_]{40})',
  ),
  'a token of Slack': RegExp(r'\bxox[abeprs]-[0-9A-Za-z-]{10}'),
  'a live key of Stripe': RegExp(r'\b[rs]k_live_[0-9A-Za-z]{16}'),
  'a key of an AI service': RegExp(r'\bsk-[0-9A-Za-z_-]{32}'),
  'a signed token': RegExp(
    r'\beyJ[0-9A-Za-z_-]{10,}\.eyJ[0-9A-Za-z_-]{10,}\.[0-9A-Za-z_-]{10}',
  ),
};

final RegExp _secretFile = RegExp(
  r'(^|/)(\.env(?!\.example$).*|key\.properties|local\.properties|.*\.(jks|keystore|p12|pem))$',
);
