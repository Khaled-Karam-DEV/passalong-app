import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'call.dart';
import 'data.dart';
import 'deals.dart';
import 'items.dart';
import 'journal.dart';
import 'ledger.dart';
import 'people.dart';
import 'problem.dart';
import 'search.dart';
import 'store.dart';
import 'talks.dart';
import 'trust.dart';
import 'views.dart';

typedef _Way = Answer Function(Call call, List<String> path);

/// The shop behind the app when there is no server. It answers the same
/// requests with the same rules, and it keeps everything on this device.
class Market {
  Market._(this._data, this._clock, this._journal);

  /// Opens the shop as it was left, or a new one.
  static Future<Market> open(
    DemoData data, {
    required String seed,
    DateTime Function()? clock,
    Journal? journal,
  }) async {
    final market = Market._(
      data,
      clock ?? DateTime.now,
      journal ?? MemoryJournal(),
    );
    market._goesOn = await market._playAgain();
    if (!market.goesOn) {
      final damaged = market._wasDamaged;
      await market.beginAgain(seed);
      market._wasDamaged = damaged;
    }
    return market;
  }

  /// Changes when old journals do not fit any more.
  static const int _version = 1;

  final DemoData _data;
  final DateTime Function() _clock;
  final Journal _journal;

  late Store _store;
  late People _people;
  late Items _items;
  late Search _search;
  late Deals _deals;
  late Talks _talks;
  late Trust _trust;
  late String _salt;

  /// How far the demo is ahead of the real clock.
  Duration _ahead = Duration.zero;
  final Map<String, ({String request, Answer answer})> _once = {};
  final StreamController<({String memberId, Map<String, Object?> event})>
  _live = StreamController.broadcast(sync: true);
  Future<void> _writing = Future.value();

  /// What is not written down yet: the first line of a new journal, and the
  /// lines after it in their order.
  String? _head;
  final List<String> _lines = [];

  /// False while this device refuses to write. What people do then still
  /// counts, but it is gone if the app is closed before writing works again.
  bool get saves => _saves;
  bool _saves = true;
  final StreamController<bool> _savesNow = StreamController.broadcast();

  /// Speaks up when [saves] changes.
  Stream<bool> get savesChanges => _savesNow.stream;

  /// True when the shop was opened as it was left, false when it is new.
  bool get goesOn => _goesOn;
  bool _goesOn = false;

  /// True when the shop is new because what was kept could not be read.
  bool get wasDamaged => _wasDamaged;
  bool _wasDamaged = false;

  /// The books, for whoever wants to check them.
  Ledger get ledger => _store.ledger;

  /// Done when everything that happened is written down.
  Future<void> get written => _writing;

  DateTime get now {
    final ms = _clock().toUtc().add(_ahead).millisecondsSinceEpoch;
    final at = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    // A clock that is set back does not turn the shop back.
    return at.isBefore(_store.now) ? _store.now : at;
  }

  // Beginning, and beginning again

  Future<void> beginAgain(String seed) async {
    _wasDamaged = false;
    final ms = _clock().toUtc().millisecondsSinceEpoch;
    _begin(seed, DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));
    _lines.clear();
    _head = jsonEncode({
      'version': _version,
      'data': _data.mark,
      'seed': seed,
      'at': ms,
    });
    _write();
    await _writing;
  }

  void _begin(String seed, DateTime at) {
    _once.clear();
    _ahead = Duration.zero;
    _salt = 'passalong/$seed';
    _store = Store(_data, seed, at);
    _talks = Talks(_store);
    _deals = Deals(_store, _talks);
    _items = Items(_store, _deals);
    _search = Search(_store);
    _people = People(_store, _deals);
    _trust = Trust(_store, _deals, _items, _talks);
    _fill(at);
    _store
      ..now = at
      ..tell = (member, event) =>
          _live.add((memberId: member.id, event: event));
  }

  Future<bool> _playAgain() async {
    final List<String> lines;
    try {
      lines = await _journal.read();
      if (lines.isEmpty) {
        return false;
      }
      final head = jsonDecode(lines.first) as Json;
      if (head['version']! as int != _version ||
          head['data']! as String != _data.mark) {
        return false;
      }
      _begin(
        head['seed']! as String,
        DateTime.fromMillisecondsSinceEpoch(head['at']! as int, isUtc: true),
      );
    } on Object {
      _wasDamaged = true;
      return false;
    }
    // Without one line the later ones would mean another shop, with other sums.
    // So all of them are read before the first one is played.
    final List<({Call call, DateTime at})> steps;
    try {
      steps = lines.skip(1).map(_step).toList();
    } on Object {
      _wasDamaged = true;
      return false;
    }
    for (final (:call, :at) in steps) {
      try {
        _handle(call, at);
      } on Object {
        // It broke in the same way when it happened. The app must open.
      }
    }
    return true;
  }

  static ({Call call, DateTime at}) _step(String line) {
    final row = jsonDecode(line) as Json;
    final at = row['at']! as int;
    return (
      call: Call.fromJson(row),
      at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
    );
  }

  /// Writes what waits, one after the other. A line that is refused stays the
  /// first one: played again without it, the later ones would mean another shop.
  void _write() {
    _writing = _writing.then((_) async {
      try {
        while (true) {
          // The shop can begin again while a line is on its way.
          final head = _head;
          final line = _lines.firstOrNull;
          if (head != null) {
            await _journal.begin(head);
            if (identical(_head, head)) {
              _head = null;
            }
          } else if (line != null) {
            await _journal.add(line);
            if (identical(_lines.firstOrNull, line)) {
              _lines.removeAt(0);
            }
          } else {
            break;
          }
        }
        _tellSaves(true);
      } on Object {
        // A full disk does not stop the shop. The next request tries again.
        _tellSaves(false);
      }
    });
  }

  void _tellSaves(bool saves) {
    if (_saves != saves) {
      _saves = saves;
      _savesNow.add(saves);
    }
  }

  // Requests

  /// Answers one request. Whatever is refused has changed nothing.
  Answer answer(Call raw) {
    final call = People.seal(raw, _salt);
    final at = now;
    if (call.changes) {
      _lines.add(
        jsonEncode({'at': at.millisecondsSinceEpoch, ...call.toJson()}),
      );
      _write();
    }
    return _handle(call, at);
  }

  /// Lets the clock do what is due, also when nobody asks.
  void tick() {
    _deals.runClock(now);
    if (!_saves) {
      _write();
    }
  }

  Answer _handle(Call call, DateTime at) {
    _deals.runClock(at.isBefore(_store.now) ? _store.now : at);
    try {
      return _route(call);
    } on Problem catch (problem) {
      return Answer(problem.status, problem.toJson());
    }
  }

  /// What a member hears while the app is open.
  Stream<Json> live(String? token) {
    final member = _people.signedIn(token);
    return _live.stream
        .where((row) => row.memberId == member.id)
        .map((row) => row.event);
  }

  Uint8List? pictureOf(String id) => switch (_store.photos[id]?.picture) {
    final Uint8List bytes => bytes,
    _ => null,
  };

  Member _member(Call call) => _people.signedIn(call.token);
  Member? _reader(Call call) => call.token == null ? null : _member(call);

  static Answer _ok(Object? json) => Answer(200, json);
  static Answer _made(Object? json) => Answer(201, json);
  static const Answer _done = Answer(204);

  /// The same key again gives the same answer and does nothing twice.
  Answer _onlyOnce(Call call, Answer Function(Member member) work) {
    final member = _member(call);
    final key = call.key;
    if (key == null || key.trim().isEmpty) {
      throw Problem.field('Idempotency-Key', 'missing');
    }
    if (key.length < 8 || key.length > 100) {
      throw Problem.field(
        'Idempotency-Key',
        key.length < 8 ? 'too_short' : 'too_long',
      );
    }
    final request = [
      call.method,
      call.path,
      jsonEncode(call.body),
      if (call.upload case final Upload file) sha256.convert(file.bytes),
    ].join('\n');
    final place = '${member.id}/$key';
    final before = _once[place];
    if (before != null) {
      if (before.request != request) {
        throw Problem('key_reused');
      }
      return before.answer;
    }
    try {
      final answer = work(member);
      _once[place] = (request: request, answer: answer);
      return answer;
    } on Problem catch (problem) {
      if (problem.kept) {
        final answer = Answer(problem.status, problem.toJson());
        _once[place] = (request: request, answer: answer);
      }
      rethrow;
    }
  }

  Answer _route(Call call) {
    final parts = Uri.parse(call.path).pathSegments;
    var pathIsThere = false;
    for (final (:method, :pattern, :way) in _ways) {
      final found = _match(pattern, parts);
      if (found != null) {
        pathIsThere = true;
        if (method == call.method) {
          return way(call, found);
        }
      }
    }
    if (pathIsThere) {
      return const Answer(405, {'status': 405, 'code': 'not_allowed'});
    }
    throw Problem('not_found');
  }

  static List<String>? _match(List<String> pattern, List<String> parts) {
    if (pattern.length != parts.length) {
      return null;
    }
    final found = <String>[];
    for (var i = 0; i < parts.length; i++) {
      if (pattern[i] == '*') {
        found.add(parts[i]);
      } else if (pattern[i] != parts[i]) {
        return null;
      }
    }
    return found;
  }

  static ({String method, List<String> pattern, _Way way}) _on(
    String method,
    String path,
    _Way way,
  ) => (method: method, pattern: path.split('/'), way: way);

  // `me` stands before `*`, so nobody is called "me".
  late final List<({String method, List<String> pattern, _Way way})> _ways = [
    _on('GET', 'api/health', (_, _) => _ok({'ok': true})),
    _on('GET', 'api/rules', (_, _) => _ok(_store.rules.toJson())),
    _on(
      'GET',
      'api/categories',
      (_, _) => _ok({'categories': _data.categories}),
    ),

    // People
    _on('POST', 'api/members', (call, _) => _made(_people.join(call))),
    _on('POST', 'api/sessions', (call, _) => _made(_people.signIn(call))),
    _on('DELETE', 'api/sessions/current', (call, _) {
      _store.sessions.remove(call.token);
      return _done;
    }),
    _on('GET', 'api/me', (call, _) => _ok(meView(_member(call)))),
    _on('PUT', 'api/me', (call, _) {
      final member = _member(call);
      _people.change(member, call);
      return _ok(meView(member));
    }),
    _on('POST', 'api/me/close', (call, _) {
      _people.close(_member(call), call);
      return _done;
    }),
    _on(
      'GET',
      'api/members/*',
      (_, path) => _ok(_profile(_store.find(_store.members, path[0]))),
    ),
    _on(
      'GET',
      'api/members/*/reviews',
      (call, path) => _ok(_trust.about(path[0], call.query['cursor'])),
    ),

    // Items
    _on('GET', 'api/items', (call, _) => _ok(_search.find(call.query))),
    _on('POST', 'api/items', (call, _) {
      return _onlyOnce(call, (member) {
        return _made(itemView(_items.create(member, call), member));
      });
    }),
    _on('GET', 'api/items/*', (call, path) {
      final reader = _reader(call);
      return _ok(_items.view(_items.visible(path[0], reader), reader));
    }),
    _on('PUT', 'api/items/*', (call, path) {
      return _onOwn(call, path[0], (item) => _items.change(item, call));
    }),
    _on('DELETE', 'api/items/*', (call, path) {
      _items.remove(_items.own(path[0], _member(call)));
      return _done;
    }),
    _on('POST', 'api/items/*/publish', (call, path) {
      return _onOwn(call, path[0], _items.publish);
    }),
    _on('POST', 'api/items/*/unpublish', (call, path) {
      return _onOwn(call, path[0], _items.unpublish);
    }),
    _on(
      'GET',
      'api/items/*/like-it',
      (call, path) =>
          _ok(_search.likeIt(_items.visible(path[0], _reader(call)))),
    ),
    _on('POST', 'api/items/*/photos', (call, path) {
      return _onlyOnce(call, (member) {
        final item = _items.own(path[0], member);
        _items.addPhoto(item, call.upload);
        return _made(itemView(item, member));
      });
    }),
    _on('PUT', 'api/items/*/photos/order', (call, path) {
      return _onOwn(call, path[0], (item) => _items.orderPhotos(item, call));
    }),
    _on('DELETE', 'api/items/*/photos/*', (call, path) {
      return _onOwn(call, path[0], (item) => _items.removePhoto(item, path[1]));
    }),
    _on('PUT', 'api/items/*/saved', (call, path) {
      _items.save(_member(call), path[0]);
      return _done;
    }),
    _on('DELETE', 'api/items/*/saved', (call, path) {
      _items.forget(_member(call), path[0]);
      return _done;
    }),
    _on('POST', 'api/items/*/reports', (call, path) {
      _items.report(_member(call), path[0], call);
      return _done;
    }),
    _on(
      'GET',
      'api/me/items',
      (call, _) => _ok(_items.mine(_member(call), call.query['cursor'])),
    ),
    _on(
      'GET',
      'api/me/saved',
      (call, _) => _ok(_items.savedList(_member(call), call.query['cursor'])),
    ),

    // Offers
    _on('POST', 'api/items/*/offers', (call, path) {
      return _onlyOnce(call, (member) {
        final amount = call.amount(_store.rules.priceMax);
        final offer = _deals.makeOffer(member, path[0], amount);
        return _made(offerView(offer, member, _store.now));
      });
    }),
    _on('GET', 'api/offers/*', (call, path) {
      final member = _member(call);
      return _ok(
        offerView(_deals.offerOf(path[0], member), member, _store.now),
      );
    }),
    _on('POST', 'api/offers/*/accept', (call, path) {
      return _onlyOnce(call, (member) {
        final order = _deals.accept(member, _deals.offerOf(path[0], member));
        return _made(_deals.orderView(order, member));
      });
    }),
    _on('POST', 'api/offers/*/decline', (call, path) {
      return _onOffer(call, path[0], _deals.decline);
    }),
    _on('POST', 'api/offers/*/withdraw', (call, path) {
      return _onOffer(call, path[0], _deals.withdraw);
    }),
    _on('POST', 'api/offers/*/counter', (call, path) {
      return _onlyOnce(call, (member) {
        final amount = call.amount(_store.rules.priceMax);
        final offer = _deals.offerOf(path[0], member);
        final next = _deals.counter(member, offer, amount);
        return _made(offerView(next, member, _store.now));
      });
    }),

    // Orders
    _on('POST', 'api/items/*/orders', (call, path) {
      return _onlyOnce(call, (member) {
        final order = _deals.buyNow(member, path[0]);
        return _made(_deals.orderView(order, member));
      });
    }),
    _on('GET', 'api/orders/*', (call, path) {
      final member = _member(call);
      return _ok(_deals.orderView(_deals.orderOf(path[0], member), member));
    }),
    _on('POST', 'api/orders/*/pay', (call, path) {
      return _onOrder(call, path[0], (m, order) => _deals.pay(m, order, call));
    }),
    _on('POST', 'api/orders/*/cancel', (call, path) {
      return _onOrder(call, path[0], _deals.cancel);
    }),
    _on('POST', 'api/orders/*/send', (call, path) {
      return _onOrder(call, path[0], (m, order) => _deals.send(m, order, call));
    }),
    _on('POST', 'api/orders/*/right', (call, path) {
      return _onOrder(call, path[0], _deals.right);
    }),
    _on('POST', 'api/orders/*/pass', (call, path) {
      return _onlyOnce(call, (member) {
        final order = _deals.orderOf(path[0], member);
        if (member != order.buyer) {
          throw Problem('not_allowed');
        }
        if (order.state != 'done') {
          throw Problem('wrong_state');
        }
        return _made({'itemId': _items.passOn(member, order.item).id});
      });
    }),
    _on(
      'GET',
      'api/me/orders',
      (call, _) => _ok(
        _deals.orders(_member(call), call.query['side'], call.query['cursor']),
      ),
    ),

    // Money
    _on(
      'GET',
      'api/me/wallet',
      (call, _) => _ok(_deals.walletView(_member(call))),
    ),
    _on('POST', 'api/me/payouts', (call, _) {
      return _onlyOnce(call, (member) {
        ledger.payOut(
          member.id,
          call.amount(_store.rules.priceMax),
          _store.now,
        );
        return _made(_deals.walletView(member));
      });
    }),

    // Trust
    _on('GET', 'api/orders/*/trust', (call, path) {
      final member = _member(call);
      return _ok(_trust.view(member, _deals.orderOf(path[0], member)));
    }),
    _on('POST', 'api/orders/*/problem', (call, path) {
      return _onTrust(call, path[0], 200, (member, order) {
        _trust.openTrouble(member, order, call);
      });
    }),
    _on('POST', 'api/orders/*/problem/photos', (call, path) {
      return _onTrust(call, path[0], 201, (member, order) {
        _trust.addPhoto(member, order, call.upload);
      });
    }),
    _on('POST', 'api/orders/*/review', (call, path) {
      return _onTrust(call, path[0], 201, (member, order) {
        _trust.review(member, order, call);
      });
    }),

    // Talks and news
    _on('POST', 'api/items/*/talk', (call, path) {
      final member = _member(call);
      return _ok(_talks.talkView(_talks.open(member, path[0]), member));
    }),
    _on(
      'GET',
      'api/me/talks',
      (call, _) => _ok(_talks.list(_member(call), call.query['cursor'])),
    ),
    _on('GET', 'api/talks/*', (call, path) {
      final member = _member(call);
      return _ok(_talks.talkView(_talks.of(path[0], member), member));
    }),
    _on('GET', 'api/talks/*/messages', (call, path) {
      final member = _member(call);
      final talk = _talks.of(path[0], member);
      return _ok(_talks.messages(member, talk, call.query['cursor']));
    }),
    _on('POST', 'api/talks/*/messages', (call, path) {
      final member = _member(call);
      final message = _talks.say(member, _talks.of(path[0], member), call);
      return _made(_talks.messageView(message, member));
    }),
    _on('PUT', 'api/talks/*/seen', (call, path) {
      final member = _member(call);
      _talks.see(member, _talks.of(path[0], member), call);
      return _done;
    }),
    _on(
      'GET',
      'api/me/news',
      (call, _) => _ok(_talks.news(_member(call), call.query['cursor'])),
    ),
    _on('PUT', 'api/me/news/seen', (call, _) {
      _talks.seeNews(_member(call));
      return _done;
    }),
    _on('GET', 'api/me/counts', (call, _) => _ok(_talks.counts(_member(call)))),

    // Pictures
    _on('GET', 'api/photos/*/*', (_, path) {
      final photo = _store.find(_store.photos, path[0]);
      return Answer.picture(photo.picture);
    }),
    _on('GET', 'api/trouble-photos/*/*', (call, path) {
      return Answer.picture(_trust.photo(_member(call), path[0]).picture);
    }),

    // Only the demo has these
    _on('GET', 'api/demo/people', (_, _) => _ok(_demoPeople())),
    _on('POST', 'api/demo/sessions', (call, _) {
      final who = _demoKeys[call.text('person')];
      if (who == null) {
        throw Problem.field('person', 'unknown');
      }
      return _made(_people.begin(_store.demoPeople[who]!));
    }),
    _on('POST', 'api/demo/as', (call, _) {
      final id = call.text('memberId') ?? '';
      final member = _store.find(_store.members, id);
      if (member.closed) {
        throw Problem('not_found');
      }
      return _made(_people.begin(member));
    }),
    _on('POST', 'api/demo/skip', (call, _) {
      final hours = call.number('hours') ?? 0;
      if (hours < 1 || hours > 24 * 30) {
        throw Problem.field('hours', hours < 1 ? 'too_small' : 'too_large');
      }
      _ahead += Duration(hours: hours);
      _deals.runClock(_store.now.add(Duration(hours: hours)));
      return _done;
    }),
    _on('POST', 'api/demo/decide', (call, _) {
      final decision = oneOf(call, 'decision', const {'all', 'pay'});
      final order = _store.find(_store.orders, call.text('orderId') ?? '');
      _deals.decide(_store.demoPeople['staff']!, order, decision);
      return _done;
    }),
  ];

  Answer _onOwn(Call call, String id, void Function(Item item) work) {
    final member = _member(call);
    final item = _items.own(id, member);
    work(item);
    return _ok(itemView(item, member));
  }

  Answer _onOffer(
    Call call,
    String id,
    void Function(Member member, Offer offer) work,
  ) => _onlyOnce(call, (member) {
    final offer = _deals.offerOf(id, member);
    work(member, offer);
    return _ok(offerView(offer, member, _store.now));
  });

  Answer _onOrder(
    Call call,
    String id,
    void Function(Member member, Order order) work,
  ) => _onlyOnce(call, (member) {
    final order = _deals.orderOf(id, member);
    work(member, order);
    return _ok(_deals.orderView(order, member));
  });

  Answer _onTrust(
    Call call,
    String id,
    int status,
    void Function(Member member, Order order) work,
  ) => _onlyOnce(call, (member) {
    final order = _deals.orderOf(id, member);
    work(member, order);
    return Answer(status, _trust.view(member, order));
  });

  Json _profile(Member member) {
    if (member.closed) {
      throw Problem('not_found');
    }
    final sold = _store.items.values.where(
      (item) => item.seller == member && item.state == 'sold',
    );
    return {
      ...personView(member),
      'since': time(DateTime.utc(member.since.year, member.since.month)),
      'sold': sold.length,
    };
  }

  // The start of the demo

  static const _demoKeys = {
    'buyer': 'omar',
    'seller': 'nadia',
    'staff': 'staff',
  };

  Json _demoPeople() => {
    'people': [
      for (final MapEntry(key: kind, value: key) in _demoKeys.entries)
        {
          'person': kind,
          'name': _store.demoPeople[key]!.name,
          'town': _store.demoPeople[key]!.town,
        },
    ],
  };

  void _fill(DateTime at) {
    for (final row in _data.people) {
      final key = row['key']! as String;
      final member = Member(
        _store.ids.next(),
        '$key@${People.demoDomain}',
        row['name']! as String,
        row['town'] as String? ?? '',
        row['language'] as String? ?? 'en',
        row['role'] as String? ?? 'member',
        null,
        at.subtract(const Duration(days: 30)),
      );
      _store.members[member.id] = member;
      _store.demoPeople[key] = member;
    }
    final byName = <String, Item>{};
    for (final (index, row) in _data.items.indexed) {
      final item = _fillItem(row, index, at, byName);
      byName.putIfAbsent(row['photo']! as String, () => item);
      byName.putIfAbsent(row['title']! as String, () => item);
    }
    for (final row in _data.deals) {
      _store.now = at;
      _play(row, byName[row['item']]!);
    }
    // The start is not news. Only what is still open is.
    for (final news in _store.news) {
      news.seen = !news.item.photos.any(_isOpenTrouble);
    }
    for (final talk in _store.talks.values) {
      if (!talk.item.photos.any(_isOpenTrouble)) {
        talk.seen[talk.buyer] = talk.messages.length;
        talk.seen[talk.seller] = talk.messages.length;
      }
    }
  }

  bool _isOpenTrouble(Photo photo) => _store.troubles.values.any(
    (trouble) =>
        trouble.state == 'open' && trouble.order.item.photos.contains(photo),
  );

  Item _fillItem(Json row, int index, DateTime at, Map<String, Item> byName) {
    final daysAgo = row['daysAgo'] as int? ?? 0;
    final since = at.subtract(Duration(days: daysAgo, minutes: 20 + index));
    final item =
        Item(
            _store.ids.next(),
            _store.demoPeople[row['seller']]!,
            since,
            _store.nextOrder(),
          )
          ..title = row['title']! as String
          ..description = row['description'] as String? ?? ''
          ..category = row['category'] as String?
          ..condition = row['condition'] as String?
          ..details = Map.unmodifiable(
            (row['details'] as Json? ?? const {}).cast<String, String>(),
          )
          ..price = row['price'] as int?
          ..postage = row['postage'] as int? ?? 0
          ..passedFrom = byName[row['passedFrom']];
    // All pictures of the demo are squares of this size.
    final photo = Photo(_store.ids.next(), 1024, 1024, '${row['photo']}.jpg');
    _store.photos[photo.id] = photo;
    item.photos.add(photo);
    _store.items[item.id] = item;
    item.become('live');
    item.publishedAt = since;
    if (row['state'] == 'sold') {
      item
        ..become('reserved')
        ..become('sold');
    }
    return item;
  }

  /// The deals of the start are played with the same code as real ones, so the
  /// books are right from the first minute.
  void _play(Json row, Item item) {
    for (final raw in row['reports'] as List<Object?>? ?? const []) {
      final report = raw! as Json;
      _items.report(
        _store.demoPeople[report['by']]!,
        item.id,
        Call('POST', '', body: report),
      );
    }
    final buyer = _store.demoPeople[row['buyer']];
    if (buyer == null) {
      return;
    }
    // Somewhere between the day it was put up and the day it went on.
    final next = _store.items.values
        .where((other) => other.passedFrom == item)
        .firstOrNull;
    final from = item.publishedAt!;
    final span = (next?.createdAt ?? _store.now).difference(from);
    void at(int percent) => _store.now = from.add(span * percent ~/ 100);

    at(30);
    final order = _deals.buyNow(buyer, item.id);
    const address = {
      'name': 'Demo Example',
      'street': '12 Invented Street',
      'town': 'Example Town',
      'postcode': '00000',
      'country': 'Nowhere',
    };
    _deals
      ..pay(
        buyer,
        order,
        const Call('POST', '', body: {'card': 'good', 'address': address}),
      )
      ..send(
        item.seller,
        order,
        const Call('POST', '', body: {'tracking': 'DEMO 100 200'}),
      );
    at(80);
    if (row['end'] == 'done') {
      _deals.right(buyer, order);
      _trust
        ..review(buyer, order, Call('POST', '', body: row['buyerSays']))
        ..review(item.seller, order, Call('POST', '', body: row['sellerSays']));
      return;
    }
    _trust.openTrouble(
      buyer,
      order,
      Call('POST', '', body: {'reason': row['reason'], 'words': row['words']}),
    );
    _store.troubles[order.id]!.photos.add(item.photos.first);
    final words = row['sellerWrites'];
    if (words != null) {
      _talks.say(
        item.seller,
        _store.talks.values.firstWhere((talk) => talk.item == item),
        Call('POST', '', body: {'clientId': _store.ids.next(), 'body': words}),
      );
    }
  }
}
