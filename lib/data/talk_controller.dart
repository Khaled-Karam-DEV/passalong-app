import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'deals.dart';
import 'live_line.dart';
import 'models.dart';
import 'waiting_message.dart';

/// Messages as they are read, oldest first, and where older ones begin.
class Shown {
  const Shown({this.messages = const <Message>[], this.next});

  final List<Message> messages;
  final String? next;

  /// The newest page came. The server lists it newest first.
  Shown withNewest(RowPage<Message> page) {
    final fresh = page.rows.reversed.toList();
    final ids = fresh.map((Message m) => m.id).toSet();
    // Only the place in the list says what is older: ids need not grow.
    final meets = fresh.isEmpty
        ? -1
        : messages.indexWhere((Message m) => m.id == fresh.first.id);
    if (meets < 0) {
      // More came than one page holds. Older ones load when asked for.
      return Shown(messages: fresh, next: page.next);
    }
    final older = messages
        .take(meets)
        .where((Message m) => !ids.contains(m.id))
        .toList();
    return Shown(
      messages: <Message>[...older, ...fresh],
      next: older.isEmpty ? page.next : next,
    );
  }

  Shown withOlder(RowPage<Message> page) {
    final known = messages.map((Message m) => m.id).toSet();
    final older = page.rows
        .where((Message m) => !known.contains(m.id))
        .toList()
        .reversed;
    return Shown(messages: <Message>[...older, ...messages], next: page.next);
  }

  Shown withDelivered(Message message) =>
      messages.any((Message m) => m.id == message.id)
      ? this
      : Shown(messages: <Message>[...messages, message], next: next);

  Shown withOffer(Offer offer) => Shown(
    messages: messages
        .map((Message m) => m.offer?.id == offer.id ? m.withOffer(offer) : m)
        .toList(),
    next: next,
  );

  /// Offers that look open here but are not in the newest page, so what we
  /// know about them may be old.
  List<String> doubtfulOffers(RowPage<Message> page) {
    final fresh = page.rows.map((Message m) => m.id).toSet();
    return messages
        .where(
          (Message m) =>
              m.offer?.state == OfferState.open && !fresh.contains(m.id),
        )
        .map((Message m) => m.offer!.id)
        .toList();
  }
}

/// One talk as the server has it, plus what this person wrote and is not there.
class TalkController extends ChangeNotifier {
  TalkController({
    required this.deals,
    required this.talkId,
    required this.isRead,
  }) {
    _news = deals.news.listen((LiveNews news) {
      if (news.kind == 'again' || news.talkId == talkId) {
        unawaited(reload());
      }
    });
    _delivered = deals.delivered.listen(((String, Message) one) {
      if (one.$1 == talkId) {
        _shown = _shown.withDelivered(one.$2);
        _notify();
      }
    });
    deals.outbox.addListener(_notify);
  }

  final Deals deals;
  final String talkId;

  /// Whether the talk is really in front of somebody's eyes.
  final bool Function() isRead;

  late final StreamSubscription<LiveNews> _news;
  late final StreamSubscription<(String, Message)> _delivered;

  Talk? _talk;
  Shown _shown = const Shown();
  ApiProblem? _problem;
  bool _loading = false;
  bool _once = false;
  bool _loadingOlder = false;
  bool _disposed = false;
  String? _seen;

  Talk? get talk => _talk;
  List<Message> get messages => _shown.messages;
  bool get hasOlder => _shown.next != null;
  bool get loadingOlder => _loadingOlder;
  ApiProblem? get problem => _problem;

  List<WaitingMessage> get waiting {
    final arrived = messages.map((Message m) => m.clientId).toSet();
    return deals.outbox
        .forTalk(talkId)
        .where((WaitingMessage one) => !arrived.contains(one.clientId))
        .toList();
  }

  /// One load at a time. News that come meanwhile ask for one more afterwards.
  Future<void> reload() async {
    if (_loading) {
      _once = true;
      return;
    }
    _loading = true;
    try {
      do {
        _once = false;
        await _load();
      } while (_once && !_disposed);
    } finally {
      _loading = false;
    }
  }

  Future<void> _load() async {
    try {
      final (talk, page) = await (
        deals.talk(talkId),
        deals.messages(talkId),
      ).wait;
      if (_disposed) {
        return;
      }
      final doubtful = _shown.doubtfulOffers(page);
      _talk = talk;
      _shown = _shown.withNewest(page);
      _problem = null;
      _notify();
      see();
      for (final id in doubtful) {
        final offer = await deals.offer(id);
        if (_disposed) {
          return;
        }
        _shown = _shown.withOffer(offer);
        _notify();
      }
    } on ParallelWaitError<Object?, Object?> catch (error) {
      final errors = error.errors;
      final first = errors is (AsyncError?, AsyncError?)
          ? (errors.$1 ?? errors.$2)?.error
          : null;
      _fail(first);
    } on ApiProblem catch (problem) {
      _fail(problem);
    }
  }

  void _fail(Object? error) {
    // What is there stays. The next news or the next opening loads again.
    _problem = error is ApiProblem
        ? error
        : ApiProblem(status: 0, code: 'unavailable');
    _notify();
  }

  Future<void> older() async {
    final cursor = _shown.next;
    if (cursor == null || _loadingOlder) {
      return;
    }
    _loadingOlder = true;
    _notify();
    try {
      final page = await deals.messages(talkId, cursor: cursor);
      if (cursor == _shown.next) {
        _shown = _shown.withOlder(page);
      }
    } on ApiProblem {
      // The button stays.
    } finally {
      _loadingOlder = false;
      _notify();
    }
  }

  /// Seen up to the newest one of the other person.
  void see() {
    final newest = messages.where((Message m) => !m.mine).lastOrNull?.id;
    if (newest == null || newest == _seen || !isRead()) {
      return;
    }
    _seen = newest;
    unawaited(
      deals.see(talkId, newest).catchError((Object _) {
        _seen = null;
      }),
    );
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_news.cancel());
    unawaited(_delivered.cancel());
    deals.outbox.removeListener(_notify);
    super.dispose();
  }
}
