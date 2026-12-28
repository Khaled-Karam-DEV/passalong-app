import 'dart:convert';
import 'dart:io';

import 'package:market/market.dart';
import 'package:path_provider/path_provider.dart';

/// What happened in the demo, one line after the other, in a file of the app.
class FileJournal implements Journal {
  FileJournal({Future<Directory> Function()? folder})
    : _folder = folder ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _folder;
  late final Future<File> _file = _folder().then(
    (Directory folder) => File('${folder.path}/demo_journal.txt'),
  );

  @override
  Future<List<String>> read() async {
    final file = await _file;
    if (!file.existsSync()) {
      return const <String>[];
    }
    final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
    if (text.isNotEmpty && !text.endsWith('\n')) {
      // The app was closed in the middle of a line. The next one must not be
      // glued to it, or it would be lost too.
      await file.writeAsString('\n', mode: FileMode.append, flush: true);
    }
    return const LineSplitter().convert(text);
  }

  @override
  Future<void> add(String line) async {
    await (await _file).writeAsString(
      '$line\n',
      mode: FileMode.append,
      flush: true,
    );
  }

  @override
  Future<void> clear() async => (await _file).writeAsString('', flush: true);
}
