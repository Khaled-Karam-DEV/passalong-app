/// Remembers what people did in the demo, one line for each change. Played
/// again from the first line, it makes the same shop.
///
/// A step that throws has changed nothing. The same step comes again later.
abstract class Journal {
  /// The whole lines. One that was only written in part never counted: it is
  /// not among them, and the next one takes its place. Nothing kept yet is an
  /// empty list. Throws when something was kept that cannot be read.
  Future<List<String>> read();
  Future<void> add(String line);

  /// Forgets every line, and [head] is the first of the new ones.
  Future<void> begin(String head);
}

class MemoryJournal implements Journal {
  final List<String> lines = [];

  @override
  Future<List<String>> read() async => List.of(lines);

  @override
  Future<void> add(String line) async => lines.add(line);

  @override
  Future<void> begin(String head) async => lines
    ..clear()
    ..add(head);
}
