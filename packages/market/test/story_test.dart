import 'dart:io';

import 'package:market/market.dart';
import 'package:test/test.dart';

import 'shop.dart';
import 'story.dart';

void main() {
  test('the Dart shop answers like the real server, line by line', () async {
    final client = MarketClient(
      await openShop(),
      loadPicture: (name) async => lamp,
    );
    final told = await tellStory(
      client,
      'https://demo.invalid',
      mark: 'zqstory',
      picture: lamp,
    );
    final server = File('test/story_of_the_server.txt').readAsLinesSync();
    expect(server.length, greaterThan(150));
    for (var i = 0; i < server.length; i++) {
      expect(told[i], server[i], reason: 'answer ${i + 1}');
    }
    expect(told.length, server.length);
  });
}
