/// Remembers what people did in the demo, one line for each change. Played
/// again from the first line, it makes the same shop.
abstract class Journal {
  Future<List<String>> read();
  Future<void> add(String line);
  Future<void> clear();
}

class MemoryJournal implements Journal {
  final List<String> lines = [];

  @override
  Future<List<String>> read() async => List.of(lines);

  @override
  Future<void> add(String line) async => lines.add(line);

  @override
  Future<void> clear() async => lines.clear();
}
