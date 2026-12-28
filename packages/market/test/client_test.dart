import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:market/market.dart';
import 'package:test/test.dart';

import 'shop.dart';

const String base = 'https://demo.invalid';

void main() {
  late MarketClient client;
  setUp(() async {
    client = MarketClient(
      await openShop(),
      loadPicture: (name) async => utf8.encode('picture of $name'),
      heartbeat: const Duration(milliseconds: 20),
    );
  });
  tearDown(() => client.close());

  Future<Map<String, Object?>> json(Future<http.Response> answer) async =>
      jsonDecode(utf8.decode((await answer).bodyBytes)) as Map<String, Object?>;

  Future<String> signIn(String person) async {
    final answer = await json(
      client.post(
        Uri.parse('$base/api/demo/sessions'),
        body: jsonEncode({'person': person, 'keep': 'token'}),
      ),
    );
    return answer['token']! as String;
  }

  test('a picture that comes with the app is loaded by its name', () async {
    final found = await json(
      client.get(Uri.parse('$base/api/items?q=brass%20lamp')),
    );
    final card = (found['items']! as List<Object?>).first! as Map;
    final id = (card['photo'] as Map)['id'];
    final picture = await client.get(Uri.parse('$base/api/photos/$id/800'));
    expect(picture.body, 'picture of lamp.jpg');
    final none = await client.get(Uri.parse('$base/api/photos/none/800'));
    expect(none.statusCode, 404);
  });

  test('an uploaded picture comes back byte for byte', () async {
    final token = await signIn('buyer');
    final headers = {
      'Authorization': 'Bearer $token',
      'Idempotency-Key': 'first-draft',
    };
    final item = await json(
      client.post(
        Uri.parse('$base/api/items'),
        headers: headers,
        body: jsonEncode({'title': 'Lamp'}),
      ),
    );
    final upload =
        http.MultipartRequest(
            'POST',
            Uri.parse('$base/api/items/${item['id']}/photos'),
          )
          ..headers.addAll({...headers, 'Idempotency-Key': 'first-photo'})
          ..files.add(
            http.MultipartFile.fromBytes('photo', lamp, filename: 'l.jpg'),
          );
    final answer = await http.Response.fromStream(await client.send(upload));
    expect(answer.statusCode, 201);
    final photos = (jsonDecode(answer.body) as Map)['photos'] as List;
    final id = (photos.single as Map)['id'];
    final picture = await client.get(Uri.parse('$base/api/photos/$id/1600'));
    expect(picture.bodyBytes, lamp);
  });

  test('the live line tells both sides, and only them', () async {
    final omar = await signIn('buyer');
    final nadia = await signIn('seller');
    final request = http.Request('GET', Uri.parse('$base/api/me/live'))
      ..headers['Authorization'] = 'Bearer $nadia';
    final line = await client.send(request);
    final joined = await json(
      client.post(
        Uri.parse('$base/api/members'),
        body: jsonEncode({
          'email': 'stranger@example.test',
          'password': 'long enough 1',
          'name': 'Stranger',
          'keep': 'token',
        }),
      ),
    );
    final other = await client.send(
      http.Request('GET', Uri.parse('$base/api/me/live'))
        ..headers['Authorization'] = 'Bearer ${joined['token']}',
    );
    final overheard = StringBuffer();
    final spying = other.stream.transform(utf8.decoder).listen(overheard.write);
    final heard = StringBuffer();
    final listening = line.stream.transform(utf8.decoder).listen(heard.write);

    final found = await json(
      client.get(Uri.parse('$base/api/items?q=rattan%20mirror')),
    );
    final item = ((found['items']! as List<Object?>).first! as Map)['id'];
    await client.post(
      Uri.parse('$base/api/items/$item/offers'),
      headers: {
        'Authorization': 'Bearer $omar',
        'Idempotency-Key': 'one-offer',
      },
      body: jsonEncode({'amount': 3000}),
    );
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(heard.toString(), contains('event: offer\ndata: {"kind":"offer"'));
    expect(heard.toString(), contains(': still here'));
    expect(overheard.toString(), contains(': still here'));
    expect(overheard.toString(), isNot(contains('data:')));
    await listening.cancel();
    await spying.cancel();
  });

  test(
    'without a session there is no live line, and broken JSON is refused',
    () async {
      final line = await client.get(Uri.parse('$base/api/me/live'));
      expect(line.statusCode, 401);
      final answer = await client.post(
        Uri.parse('$base/api/sessions'),
        body: '{"email":',
      );
      expect(answer.statusCode, 400);
      expect(
        (await client.get(Uri.parse('$base/api/nothing'))).statusCode,
        404,
      );
    },
  );

  group('the size of a picture', () {
    test('is read from JPEG, PNG and WebP', () {
      expect(pictureSize(lamp), (width: 1024, height: 1024, type: 'jpeg'));
      final png = Uint8List(33)
        ..setAll(0, [0x89, 0x50, 0x4E, 0x47, 13, 10, 26, 10, 0, 0, 0, 13])
        ..setAll(12, ascii.encode('IHDR'))
        ..setAll(16, [0, 0, 2, 0, 0, 0, 1, 0]);
      expect(pictureSize(png), (width: 512, height: 256, type: 'png'));
      final webp = Uint8List(40)
        ..setAll(0, ascii.encode('RIFF'))
        ..setAll(8, ascii.encode('WEBPVP8X'))
        ..setAll(24, [0x3F, 0x01, 0, 0xEF, 0, 0]);
      expect(pictureSize(webp), (width: 320, height: 240, type: 'webp'));
    });

    test('of a turned phone photo is the size that people see', () {
      final exif = [
        ...ascii.encode('Exif'), 0, 0, //
        ...ascii.encode('II'), 42, 0, 8, 0, 0, 0, 1, 0, //
        0x12, 1, 3, 0, 1, 0, 0, 0, 6, 0, 0, 0,
      ];
      final photo = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE1, 0, exif.length + 2, ...exif, //
        0xFF, 0xC0, 0, 17, 8, 0x04, 0, 0x03, 0, 3, 1, 0x22, 0,
      ]);
      expect(pictureSize(photo), (width: 1024, height: 768, type: 'jpeg'));
    });

    test('is nothing for something else, however short', () {
      for (var length = 0; length < 60; length++) {
        expect(pictureSize(Uint8List(length)), isNull);
        expect(pictureSize(Uint8List.sublistView(lamp, 0, length)), isNull);
      }
    });
  });
}
