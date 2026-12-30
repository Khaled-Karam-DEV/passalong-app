import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:market/market.dart';
import 'package:test/test.dart';

import 'rules_test.dart' show Desk;
import 'shop.dart';

/// A disk that refuses what [refuses] says, for as long as it says so.
class FullDisk extends MemoryJournal {
  FullDisk(this.refuses);

  bool Function(String line) refuses;

  @override
  Future<void> add(String line) async =>
      refuses(line) ? throw StateError('No space left') : await super.add(line);

  @override
  Future<void> begin(String head) async => refuses(head)
      ? throw StateError('No space left')
      : await super.begin(head);
}

/// A disk that cannot be read this one time.
class DeafDisk extends MemoryJournal {
  bool deaf = false;

  @override
  Future<List<String>> read() async =>
      deaf ? throw StateError('Cannot be read') : await super.read();
}

/// A disk that takes its time.
class SlowDisk extends MemoryJournal {
  Completer<void>? wait;

  @override
  Future<void> add(String line) async {
    await wait?.future;
    await super.add(line);
  }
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
      expect(again.wasDamaged, isFalse, reason: 'old is not damaged');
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

  test('a damaged first line is damage too, and a new shop is not', () async {
    final fresh = await openShop(journal: MemoryJournal());
    expect(fresh.wasDamaged, isFalse);
    for (final change in [
      {'version': null},
      {'version': '1'},
      {'data': null},
      {'seed': null},
      {'at': null},
      {'at': 9999999999999999},
    ]) {
      final journal = MemoryJournal();
      await openShop(journal: journal);
      final head = jsonDecode(journal.lines.first) as Map<String, Object?>;
      journal.lines[0] = jsonEncode({...head, ...change});
      final again = await openShop(journal: journal);
      expect(again.goesOn, isFalse, reason: '$change');
      expect(again.wasDamaged, isTrue, reason: '$change');
    }
  });

  test('a journal that cannot be read is not a new shop in silence', () async {
    final disk = DeafDisk();
    await openShop(journal: disk);
    disk.deaf = true;
    final again = await openShop(journal: disk);
    expect(again.goesOn, isFalse);
    expect(again.wasDamaged, isTrue);
    expect(again.answer(const Call('GET', '/api/items')).status, 200);
    disk.deaf = false;
    final third = await openShop(journal: disk);
    expect(third.goesOn, isTrue);
    expect(third.wasDamaged, isFalse);
  });

  test('a damaged line begins the shop again, and it says so', () async {
    const strange = [
      '[]',
      '5',
      'null',
      '{}',
      '{"at":"today","method":"POST","path":"/api/items"}',
      '{"at":1777896000000,"method":7,"path":"/api/items"}',
      '{"at":1777896000000,"method":"POST","path":"/api/items","token":[]}',
      '{"at":9999999999999999,"method":"POST","path":"/api/items"}',
      '{"at":1777896000000,"method":"POST","path":"/api/items","upload":"%"}',
    ];
    for (final line in strange) {
      final journal = MemoryJournal();
      final clock = TestClock();
      final desk = await Desk.open(journal: journal, clock: clock);
      await desk.shop.written;
      journal.lines.add(line);
      desk.paidOrder();
      await desk.shop.written;
      final again = await openShop(journal: journal, clock: clock);
      expect(again.goesOn, isFalse, reason: line);
      expect(again.wasDamaged, isTrue, reason: line);
      await again.written;
      expect(journal.lines, hasLength(1), reason: line);
      final third = await openShop(journal: journal, clock: clock);
      expect(third.goesOn, isTrue, reason: line);
      expect(third.wasDamaged, isFalse, reason: line);
    }
  });

  test('no single damaged line can make the books wrong in silence', () async {
    final whole = MemoryJournal();
    final clock = TestClock();
    final desk = await Desk.open(journal: whole, clock: clock);
    final sale = desk.paidOrder();
    await desk.shop.written;
    expect(whole.lines.length, greaterThan(3));
    for (var i = 0; i < whole.lines.length; i++) {
      final line = whole.lines[i];
      final hurt = MemoryJournal()..lines.addAll(whole.lines);
      hurt.lines[i] = line.substring(0, line.length ~/ 2);
      final again = await openShop(journal: hurt, clock: clock);
      expect(again.wasDamaged, isTrue, reason: 'line $i');
      expect(again.goesOn, isFalse, reason: 'line $i');
    }
    final again = await openShop(journal: whole, clock: clock);
    expect(again.wasDamaged, isFalse);
    expect(again.ledger.balances, desk.shop.ledger.balances);
    expect(again.ledger.balance(Ledger.hold(sale.id)), greaterThan(0));
  });

  test('begun again by hand, nothing is said about damage any more', () async {
    final journal = MemoryJournal();
    final shop = await openShop(journal: journal);
    shop.answer(join('my secret word'));
    await shop.written;
    journal.lines.add('{"at":17000');
    final again = await openShop(journal: journal);
    expect(again.wasDamaged, isTrue);
    await again.beginAgain('next');
    expect(again.wasDamaged, isFalse);
  });

  test('a full disk does not stop the shop', () async {
    final shop = await openShop(journal: FullDisk((_) => true));
    expect(shop.saves, isFalse);
    expect(shop.answer(join('my secret word')).status, 201);
    await shop.written;
    expect(shop.answer(signIn('my secret word')).status, 201);
  });

  test('a refused line makes no hole: later ones wait behind it', () async {
    final disk = FullDisk((line) => line.length > 100000);
    final clock = TestClock();
    final desk = await Desk.open(journal: disk, clock: clock);
    final said = <bool>[];
    desk.shop.savesChanges.listen(said.add);
    final seller = desk.signIn('seller');
    final item = desk.ask(
      seller,
      'POST',
      '/api/items',
      body: {'title': 'Lamp'},
      status: 201,
    )['id'];
    await desk.shop.written;
    expect(desk.shop.saves, isTrue);
    final whole = disk.lines.length;

    final big = Uint8List.fromList([...lamp, ...List.filled(200000, 7)]);
    final photo = desk.shop.answer(
      Call(
        'POST',
        '/api/items/$item/photos',
        token: seller,
        key: 'photo-key-1',
        upload: Upload(big),
      ),
    );
    expect(photo.status, 201);
    final sale = desk.paidOrder();
    await desk.shop.written;
    expect(desk.shop.saves, isFalse);
    // Closed now, the shop is as it was before the photo, and whole.
    expect(disk.lines, hasLength(whole));

    // There is space again, and the next thing that happens writes it all.
    disk.refuses = (_) => false;
    desk.shop.tick();
    await desk.shop.written;
    expect(desk.shop.saves, isTrue);
    await pumpEventQueue();
    expect(said, [false, true]);
    final again = await openShop(journal: disk, clock: clock);
    expect(again.ledger.balances, desk.shop.ledger.balances);
    expect(again.ledger.balance(Ledger.hold(sale.id)), greaterThan(0));
    expect(again.answer(Call('GET', '/api/me', token: sale.buyer)).status, 200);
  });

  test('begun again while a line is on its way: the new ones stay', () async {
    final disk = SlowDisk();
    final clock = TestClock();
    final desk = await Desk.open(journal: disk, clock: clock);
    await desk.shop.written;
    disk.wait = Completer<void>();
    desk.signIn('seller');
    await pumpEventQueue();
    final begun = desk.shop.beginAgain('fresh');
    final buyer = desk.signIn('buyer');
    disk.wait!.complete();
    await begun;
    await desk.shop.written;
    // The new head, and the one who came after it.
    expect(disk.lines, hasLength(2));
    final again = await openShop(journal: disk, clock: clock);
    expect(again.answer(Call('GET', '/api/me', token: buyer)).status, 200);
  });

  test('begun again on a full disk: never the new after the old', () async {
    final disk = FullDisk((_) => false);
    final clock = TestClock();
    final desk = await Desk.open(journal: disk, clock: clock);
    desk.paidOrder();
    await desk.shop.written;
    final old = List.of(disk.lines);

    disk.refuses = (_) => true;
    await desk.shop.beginAgain('fresh');
    desk.signIn('buyer');
    await desk.shop.written;
    expect(desk.shop.saves, isFalse);
    expect(disk.lines, old);

    disk.refuses = (_) => false;
    desk.signIn('seller');
    await desk.shop.written;
    // The new head, and the two who came.
    expect(disk.lines, hasLength(3));
    final again = await openShop(journal: disk, clock: clock);
    expect(again.goesOn, isTrue);
    expect(again.ledger.balances, desk.shop.ledger.balances);
  });

  test('beginning again while lines are still on their way', () async {
    final journal = MemoryJournal();
    final clock = TestClock();
    final desk = await Desk.open(journal: journal, clock: clock);
    desk.paidOrder();
    final fresh = desk.shop.beginAgain('fresh');
    desk.signIn('buyer');
    await fresh;
    await desk.shop.written;
    expect(journal.lines, hasLength(2));
    expect(journal.lines.first, contains('fresh'));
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
