// Tells the story to a real Passalong server and writes down its answers:
//   dart run tool/record.dart http://127.0.0.1:47901
// Only for a server on this computer that has the demo on.
import 'dart:io';

import 'package:http/http.dart' as http;

import '../test/story.dart';

Future<void> main(List<String> args) async {
  final client = http.Client();
  final lines = await tellStory(
    client,
    args.single,
    mark: 'zq${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}',
    picture: File('../../assets/demo/photos/lamp.jpg').readAsBytesSync(),
  );
  client.close();
  File(
    'test/story_of_the_server.txt',
  ).writeAsStringSync('${lines.join('\n')}\n');
  stdout.writeln('${lines.length} answers written down');
}
