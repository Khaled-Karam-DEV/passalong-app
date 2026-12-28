// Every check of this project in one command: dart run tool/check.dart
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final watch = Stopwatch()..start();
  final ready =
      await _run('packages', 'flutter', <String>['pub', 'get']) &&
      await _run('packages of the shop', 'dart', <String>[
        'pub',
        'get',
      ], _shop) &&
      await _run('texts', 'flutter', <String>['gen-l10n']);
  if (!ready) {
    exit(1);
  }
  // The app and the shop are two folders, so they do not get in each other's way.
  final results = await Future.wait(<Future<bool>>[
    _files(),
    _all(<Future<bool> Function()>[
      () => _run('app: analyze', 'flutter', <String>['analyze', '--no-pub']),
      () => _run('app: test', 'flutter', <String>['test', '--no-pub']),
    ]),
    _all(<Future<bool> Function()>[
      () => _run('shop: analyze', 'dart', <String>['analyze'], _shop),
      () => _run('shop: test', 'dart', <String>['test'], _shop),
    ]),
  ]);
  final good = results.every((one) => one);
  print('${good ? 'All good' : 'NOT good'}, ${watch.elapsed.inSeconds} s');
  exit(good ? 0 : 1);
}

const String _shop = 'packages/market';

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

/// What is in git: formatted, without secrets, both languages complete.
Future<bool> _files() async {
  final listed = await Process.run('git', <String>['ls-files']);
  final files = LineSplitter.split(
    listed.stdout as String,
  ).where((file) => File(file).existsSync()).toList();
  final wrong = <String>[
    if (files.isEmpty) 'git shows no files',
    for (final file in files)
      if (_secret.hasMatch(file)) '$file does not belong into git',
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

final RegExp _secret = RegExp(
  r'(^|/)(\.env(?!\.example$).*|key\.properties|local\.properties|.*\.(jks|keystore|p12|pem))$',
);
