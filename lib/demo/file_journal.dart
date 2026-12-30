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

  /// How long the file is without a line that was only written in part.
  int? _length;

  @override
  Future<List<String>> read() async {
    final file = await _file;
    if (!file.existsSync()) {
      return const <String>[];
    }
    final bytes = await file.readAsBytes();
    // The app may have been closed in the middle of the last line.
    final whole = _length = bytes.lastIndexOf(0x0A) + 1;
    if (whole == 0) {
      // But never in the first one: [begin] writes it whole or not at all.
      throw const FormatException('The journal has lost its first line.');
    }
    return const LineSplitter().convert(
      utf8.decode(bytes.sublist(0, whole), allowMalformed: true),
    );
  }

  @override
  Future<void> add(String line) async {
    final file = await _file;
    final before = _length ??= file.existsSync() ? await file.length() : 0;
    final bytes = utf8.encode('$line\n');
    final open = await file.open(mode: FileMode.append);
    try {
      // Half a line of a full disk, or of an app that was closed.
      if (await open.length() != before) {
        await open.truncate(before);
        await open.setPosition(before);
      }
      await open.writeFrom(bytes);
      await open.flush();
    } finally {
      await open.close();
    }
    _length = before + bytes.length;
  }

  /// The old journal stays whole until the new one is there.
  @override
  Future<void> begin(String head) async {
    final file = await _file;
    final bytes = utf8.encode('$head\n');
    final next = File('${file.path}.new');
    await next.writeAsBytes(bytes, flush: true);
    await next.rename(file.path);
    _length = bytes.length;
  }
}
