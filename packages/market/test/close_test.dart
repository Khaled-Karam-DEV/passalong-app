import 'package:market/market.dart';
import 'package:market/src/deals.dart';
import 'package:market/src/people.dart';
import 'package:market/src/store.dart';
import 'package:market/src/talks.dart';
import 'package:test/test.dart';

import 'shop.dart';

void main() {
  // Nobody can ask for the address any more, so this looks inside.
  test('a closed account leaves no name, email or address', () {
    final store = Store(data, 'test', TestClock().at);
    final people = People(store, Deals(store, Talks(store)));
    Member join(String name) => store.members[name] = Member(
      name,
      '$name@example.test',
      name,
      'Tanta',
      'en',
      'member',
      'sealed',
      store.now,
    );
    final (seller, buyer, other) = (
      join('Nadia'),
      join('Karima'),
      join('Omar'),
    );
    Order bought(Member who) {
      final item = Item('thing of ${who.id}', seller, store.now, 0);
      return store.orders[who.id] =
          Order(who.id, item, who, 2000, 150, store.now, store.now, null)
            ..state = 'done'
            ..address = {'street': '7 Hidden Lane'};
    }

    final (order, another) = (bought(buyer), bought(other));
    people.close(
      buyer,
      const Call('POST', '/api/me/close', body: {'password': 'fine:sealed'}),
    );
    expect(order.address, isNull);
    expect([buyer.name, buyer.email, buyer.town], ['', '', '']);
    expect(buyer.password, isNull);
    expect(another.address, isNotNull);
  });
}
