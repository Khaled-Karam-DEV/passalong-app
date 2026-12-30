import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'local_cache.dart';
import 'models.dart';
import 'token_store.dart';

class Session extends ChangeNotifier {
  Session({required this._api, TokenStore? tokenStore, this._cache})
    : _tokenStore = tokenStore ?? const SecureTokenStore() {
    _api.onUnauthorized = handleUnauthorized;
  }

  final Api _api;
  final TokenStore _tokenStore;
  final LocalCache? _cache;

  Me? _member;
  String? _lastMemberId;
  bool _ready = false;
  bool _needsSignIn = false;
  bool _disposed = false;
  bool _restoreFailed = false;
  int _generation = 0;

  Me? get member => _member;
  bool get isSignedIn => _member != null;
  bool get ready => _ready;
  bool get needsSignIn => _needsSignIn;

  /// Somebody is signed in on this phone, but the server could not be asked.
  bool get canRestoreAgain => _restoreFailed && _member == null;

  Future<void> restore() async {
    final gen = ++_generation;
    _restoreFailed = false;
    String? stored;
    try {
      stored = await _tokenStore.read();
    } on Object {
      stored = null;
    }
    if (_disposed || gen != _generation) {
      return;
    }
    if (stored == null || stored.isEmpty) {
      _api.token = null;
      _ready = true;
      _notify();
      return;
    }
    _lastMemberId = await _cache?.readLastMemberId();
    if (_disposed || gen != _generation) {
      return;
    }
    _api.token = stored;
    try {
      final raw = await _api.get('/api/me');
      if (_disposed || gen != _generation) {
        return;
      }
      final me = Me.fromJson(raw);
      _member = me;
      _lastMemberId = me.id;
      await _cache?.writeLastMemberId(me.id);
    } on ApiProblem catch (problem) {
      if (_disposed || gen != _generation) {
        return;
      }
      _api.token = null;
      _member = null;
      _restoreFailed = problem.status != 401;
      if (problem.status == 401) {
        final oldMemberId = _lastMemberId;
        _lastMemberId = null;
        unawaited(_safeDeleteToken());
        if (_cache != null) {
          unawaited(_cache.clearForMember(oldMemberId, keepWaiting: true));
          if (oldMemberId != null) {
            unawaited(_cache.clearForMember(null, keepWaiting: true));
          }
          unawaited(_cache.clearLastMemberId());
        }
      }
    } on FormatException {
      if (_disposed || gen != _generation) {
        return;
      }
      _api.token = null;
      _member = null;
      _restoreFailed = true;
    }
    if (_disposed || gen != _generation) {
      return;
    }
    _ready = true;
    _notify();
  }

  Future<Me> signIn({
    required String email,
    required String password,
    String? device,
  }) async {
    final raw = await _api.post(
      '/api/sessions',
      body: <String, Object?>{
        'email': email,
        'password': password,
        'keep': 'token',
        if (device != null && device.isNotEmpty) 'device': device,
      },
      notifyUnauthorized: false,
    );
    return _applyAuthResponse(raw);
  }

  Future<Me> join({
    required String email,
    required String password,
    required String name,
    String? town,
    Language? language,
    String? device,
  }) async {
    final raw = await _api.post(
      '/api/members',
      body: <String, Object?>{
        'email': email,
        'password': password,
        'name': name,
        if (town != null && town.isNotEmpty) 'town': town,
        if (language != null) 'language': language.wire,
        'keep': 'token',
        if (device != null && device.isNotEmpty) 'device': device,
      },
      notifyUnauthorized: false,
    );
    return _applyAuthResponse(raw);
  }

  Future<List<DemoPerson>> getDemoPeople() async {
    final raw = await _api.get('/api/demo/people');
    try {
      return DemoPeople.fromJson(raw).people;
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  Future<Me> demoSignIn(DemoPersonKind person) async {
    final raw = await _api.post(
      '/api/demo/sessions',
      body: <String, Object?>{'person': person.wire, 'keep': 'token'},
      notifyUnauthorized: false,
    );
    return _applyAuthResponse(raw);
  }

  /// Only in the demo: be another member without a password.
  Future<Me> goOnAs(String memberId) async {
    final raw = await _api.post(
      '/api/demo/as',
      body: <String, Object?>{'memberId': memberId, 'keep': 'token'},
      notifyUnauthorized: false,
    );
    return _applyAuthResponse(raw);
  }

  Future<Me> changeMe({
    required String name,
    required String town,
    required Language language,
  }) async {
    final gen = _generation;
    final raw = await _api.put(
      '/api/me',
      body: <String, Object?>{
        'name': name,
        'town': town,
        'language': language.wire,
      },
    );
    final updated = _parseMe(raw);
    if (!_disposed && gen == _generation) {
      _member = updated;
      _notify();
    }
    return updated;
  }

  Future<void> signOut() async {
    ++_generation;
    _restoreFailed = false;
    final oldToken = _api.token;
    final oldMemberId = _member?.id ?? _lastMemberId;
    _api.token = null;
    _member = null;
    _lastMemberId = null;
    _needsSignIn = false;
    await _safeDeleteToken();
    if (_cache != null) {
      await _cache.clearForMember(oldMemberId);
      if (oldMemberId != null) {
        await _cache.clearForMember(null);
      }
      await _cache.clearLastMemberId();
    }
    _notify();

    if (oldToken != null && oldToken.isNotEmpty) {
      try {
        await _api.deleteWithToken(
          '/api/sessions/current',
          bearerToken: oldToken,
        );
      } on Object {
        // Token is already forgotten locally, so offline sign out succeeds.
      }
    }
  }

  /// [used] is the token the refused request was sent with. An answer can be
  /// late: it must not end a newer session, and not ask a second time.
  void handleUnauthorized(String? used) {
    if (_disposed || used != _api.token || (used == null && _needsSignIn)) {
      return;
    }
    ++_generation;
    final oldMemberId = _member?.id ?? _lastMemberId;
    _api.token = null;
    _member = null;
    _lastMemberId = null;
    _ready = true;
    _needsSignIn = true;
    unawaited(_safeDeleteToken());
    if (_cache != null) {
      // Keep waiting outbox messages so the same person can send them after
      // signing back in; only signOut and closing the account delete them.
      unawaited(_cache.clearForMember(oldMemberId, keepWaiting: true));
      if (oldMemberId != null) {
        unawaited(_cache.clearForMember(null, keepWaiting: true));
      }
      unawaited(_cache.clearLastMemberId());
    }
    _notify();
  }

  void consumeSignInPrompt() {
    _needsSignIn = false;
  }

  Future<Me> _applyAuthResponse(Object? raw) async {
    final AuthSession auth;
    try {
      auth = AuthSession.fromJson(raw);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
    ++_generation;
    _restoreFailed = false;
    final previousId = _member?.id ?? _lastMemberId;
    final token = auth.token;
    if (token != null && token.isNotEmpty) {
      try {
        await _tokenStore.write(token);
      } on Object {
        // This phone cannot keep it. Then it is good until the app is closed,
        // and whoever was signed in before must not come back instead.
        await _safeDeleteToken();
      }
    }
    if (previousId != null && previousId != auth.member.id && _cache != null) {
      unawaited(_cache.clearForMember(previousId, keepWaiting: true));
    }
    await _cache?.writeLastMemberId(auth.member.id);
    if (!_disposed) {
      // Both in one step. In between, what one person wrote would go out under
      // the name of the next.
      if (token != null && token.isNotEmpty) {
        _api.token = token;
      }
      _member = auth.member;
      _lastMemberId = auth.member.id;
      _ready = true;
      _needsSignIn = false;
      _notify();
    }
    return auth.member;
  }

  Me _parseMe(Object? raw) {
    try {
      return Me.fromJson(raw);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }

  Future<void> _safeDeleteToken() async {
    try {
      await _tokenStore.delete();
    } on Object {
      // Ignore storage errors while clearing local session.
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_api.onUnauthorized == handleUnauthorized) {
      _api.onUnauthorized = null;
    }
    super.dispose();
  }
}
