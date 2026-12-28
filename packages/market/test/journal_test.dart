import 'dart:convert';

import 'package:market/market.dart';
import 'package:test/test.dart';

import 'shop.dart';

class FullDisk extends MemoryJournal {
  @override
  Future<void> add(String line) async => throw StateError('No space left');
}

void main() {
  Call join(String password) => Call(
    'POST',
    '/api/members',
    body: {
      'email': 'ann@example.test',
      'password': password,
      'name': 'Ann',
      'keep': 'token',
    },
  );
  Call signIn(String password) => Call(
    'POST',
    '/api/sessions',
    body: {'email': 'ann@example.test', 'password': password, 'keep': 'token'},
  );

  test('a password is never written down', () async {
    final journal = MemoryJournal();
    final shop = await openShop(journal: journal);
    expect(shop.answer(join('my secret word')).status, 201);
    expect(shop.answer(signIn('my secret wort')).status, 401);
    await shop.written;
    expect(journal.lines.join(), isNot(contains('my secret')));
    final again = await openShop(journal: journal);
    expect(shop.goesOn, isFalse);
    expect(again.goesOn, isTrue);
    expect(again.answer(signIn('my secret word')).status, 201);
    expect(again.answer(signIn('my secret wort')).status, 401);
  });

  test('a half written last line is left out, the rest stays', () async {
    final journal = MemoryJournal();
    final shop = await openShop(journal: journal);
    shop.answer(join('my secret word'));
    await shop.written;
    journal.lines.add('{"at":17000');
    final again = await openShop(journal: journal);
    expect(again.answer(signIn('my secret word')).status, 201);
  });

  test('a journal of another version or other data begins again', () async {
    for (final change in [
      {'version': 0},
      {'data': 'other'},
    ]) {
      final journal = MemoryJournal();
      final shop = await openShop(journal: journal);
      shop.answer(join('my secret word'));
      await shop.written;
      final head = jsonDecode(journal.lines.first) as Map<String, Object?>;
      journal.lines[0] = jsonEncode({...head, ...change});
      final again = await openShop(journal: journal);
      expect(again.answer(signIn('my secret word')).status, 401);
      await again.written;
      expect(journal.lines, hasLength(2));
    }
  });

  test('nonsense in the journal does not stop the app', () async {
    final journal = MemoryJournal()..lines.addAll(['nonsense', '[]']);
    final shop = await openShop(journal: journal);
    expect(shop.answer(const Call('GET', '/api/items')).status, 200);
  });

  test('a full disk does not stop the shop', () async {
    final shop = await openShop(journal: FullDisk());
    expect(shop.answer(join('my secret word')).status, 201);
    await shop.written;
    expect(shop.answer(signIn('my secret word')).status, 201);
  });

  test('beginning again forgets everybody', () async {
    final journal = MemoryJournal();
    final shop = await openShop(journal: journal);
    shop.answer(join('my secret word'));
    await shop.beginAgain('next');
    expect(shop.answer(signIn('my secret word')).status, 401);
    await shop.written;
    expect(journal.lines, hasLength(2));
  });
}
