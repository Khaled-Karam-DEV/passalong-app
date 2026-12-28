import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'call.dart';
import 'deals.dart';
import 'ledger.dart';
import 'problem.dart';
import 'store.dart';
import 'text.dart';
import 'views.dart';

/// Who is here, and who is signed in.
class People {
  People(this._store, this._deals);

  final Store _store;
  final Deals _deals;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static const demoDomain = 'demo.passalong.invalid';

  /// A password is made unreadable before anything else sees or keeps the
  /// request. `short`, `long` and `''` are left as they are, for the checks.
  static Call seal(Call call, String salt) {
    final body = call.body;
    if (body is! Json || body['password'] is! String) {
      return call;
    }
    final password = body['password']! as String;
    return call.withBody({
      ...body,
      'password': switch (password.length) {
        0 => '',
        > 200 => 'long',
        _ =>
          '${password.length < 10 ? 'short' : 'fine'}:'
              '${_stretch(password, salt)}',
      },
    });
  }

  static String _stretch(String password, String salt) {
    final mac = Hmac(sha256, utf8.encode(password));
    var bytes = mac.convert(utf8.encode(salt)).bytes;
    for (var i = 0; i < 2000; i++) {
      bytes = mac.convert(bytes).bytes;
    }
    return base64Encode(bytes);
  }

  static String? _sealed(String? password) => password?.split(':').last;

  Member signedIn(String? token) =>
      _store.sessions[token] ?? (throw Problem('not_signed_in'));

  Json begin(Member member) {
    final token = '${_store.ids.next()}${_store.ids.next()}'.replaceAll(
      '-',
      '',
    );
    _store.sessions[token] = member;
    return {'token': token, 'member': meView(member)};
  }

  Json join(Call call) {
    final errors = <String, String>{};
    final email = _readEmail(call, errors, isNew: true);
    final password = _readPassword(call, errors, isNew: true);
    _readKeep(call, errors);
    final name = _readName(call, errors);
    final town = _readTown(call, errors);
    final language = _readLanguage(call, errors, or: 'en');
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }
    if (_byEmail(email) != null) {
      throw Problem.field('email', 'taken');
    }
    final member = Member(
      _store.ids.next(),
      email,
      name,
      town,
      language,
      'member',
      _sealed(password),
      _store.now,
    );
    _store.members[member.id] = member;
    return begin(member);
  }

  Json signIn(Call call) {
    final errors = <String, String>{};
    final email = _readEmail(call, errors, isNew: false);
    final password = _readPassword(call, errors, isNew: false);
    _readKeep(call, errors);
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }
    final member = _byEmail(email);
    if (member == null ||
        member.password == null ||
        member.password != _sealed(password)) {
      throw Problem('wrong_password');
    }
    return begin(member);
  }

  void change(Member member, Call call) {
    final errors = <String, String>{};
    final name = _readName(call, errors);
    final town = _readTown(call, errors, needed: true);
    final language = _readLanguage(call, errors);
    if (errors.isNotEmpty) {
      throw Problem.invalid(errors);
    }
    member
      ..name = name
      ..town = town
      ..language = language;
  }

  void close(Member member, Call call) {
    member.requireNoStaff();
    final password = call.text('password') ?? '';
    if (password.isEmpty || password == 'long') {
      throw Problem.field(
        'password',
        password.isEmpty ? 'missing' : 'too_long',
      );
    }
    if (member.password == null || member.password != _sealed(password)) {
      throw Problem('wrong_password');
    }
    if (_store.orders.values.any(
      (order) => order.isOpen && order.isParty(member),
    )) {
      throw Problem('open_orders');
    }
    if (_store.ledger.balance(Ledger.wallet(member.id)) != 0) {
      throw Problem('money_left');
    }
    for (final item in _store.items.values) {
      if (item.seller == member && item.state != 'removed') {
        item.goAway();
        _deals.termsChanged(item);
      }
    }
    for (final offer in _store.offers.values) {
      if (offer.buyer == member && offer.state == 'open') {
        offer.state = 'lapsed';
      }
    }
    for (final order in _store.orders.values) {
      if (order.buyer == member) {
        order.address = null;
      }
    }
    _store.saved.removeWhere((row) => row.member == member);
    _store.sessions.removeWhere((_, one) => one == member);
    member
      ..closed = true
      ..email = ''
      ..name = ''
      ..town = ''
      ..password = null;
  }

  Member? _byEmail(String email) => _store.members.values
      .where((member) => !member.closed && member.email == email)
      .firstOrNull;

  String _readEmail(
    Call call,
    Map<String, String> errors, {
    required bool isNew,
  }) {
    final email = (call.text('email') ?? '').trim().toLowerCase();
    if (email.isEmpty) {
      errors['email'] = 'missing';
    } else if (email.length > 254) {
      errors['email'] = 'too_long';
    } else if (cleanLine(email) != email ||
        isNew && (!_email.hasMatch(email) || email.endsWith(demoDomain))) {
      errors['email'] = 'format';
    }
    return email;
  }

  String _readPassword(
    Call call,
    Map<String, String> errors, {
    required bool isNew,
  }) {
    final password = call.text('password') ?? '';
    if (password.isEmpty) {
      errors['password'] = 'missing';
    } else if (password == 'long') {
      errors['password'] = 'too_long';
    } else if (isNew && password.startsWith('short:')) {
      errors['password'] = 'too_short';
    }
    return password;
  }

  void _readKeep(Call call, Map<String, String> errors) {
    final keep = call.text('keep') ?? '';
    if (keep != 'token') {
      errors['keep'] = keep.isEmpty ? 'missing' : 'unknown';
    }
  }

  String _readName(Call call, Map<String, String> errors) {
    final name = cleanLine(call.text('name') ?? '');
    if (name.isEmpty || name.length > 60) {
      errors['name'] = name.isEmpty ? 'missing' : 'too_long';
    }
    return name;
  }

  String _readTown(
    Call call,
    Map<String, String> errors, {
    bool needed = false,
  }) {
    final raw = call.text('town');
    final town = cleanLine(raw ?? '');
    if (raw == null && needed || town.length > 60) {
      errors['town'] = raw == null ? 'missing' : 'too_long';
    }
    return town;
  }

  String _readLanguage(Call call, Map<String, String> errors, {String? or}) {
    final language = call.text('language') ?? or;
    if (language != 'en' && language != 'ar') {
      errors['language'] = language == null ? 'missing' : 'unknown';
    }
    return language ?? 'en';
  }
}
