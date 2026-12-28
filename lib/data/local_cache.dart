import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'models.dart';
import 'waiting_message.dart';

class CachedHome {
  const CachedHome({required this.savedAt, required this.cards});

  final DateTime savedAt;
  final ItemCards cards;
}

class CachedItem {
  const CachedItem({required this.savedAt, required this.item});

  final DateTime savedAt;
  final Item item;
}

class LocalCache {
  LocalCache({
    Future<Directory> Function()? directoryProvider,
    this.maxItems = 30,
  }) : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _directoryProvider;
  final int maxItems;

  // One step after the other. A slow write must never land after the sign out
  // that deletes the files, and two writes must not lose one another.
  Future<void> _last = Future<void>.value();

  Future<T> _inTurn<T>(Future<T> Function() step) {
    final result = _last.then((_) => step());
    _last = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<CachedHome?> readHome(String? memberId) => _inTurn(() async {
    try {
      final file = await _homeFile(memberId);
      if (!file.existsSync()) {
        return null;
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map<String, Object?>) {
        return null;
      }
      final savedAt = DateTime.tryParse(raw['savedAt'] as String? ?? '');
      if (savedAt == null) {
        return null;
      }
      final cards = ItemCards.fromJson(raw['cards']);
      return CachedHome(savedAt: savedAt.toUtc(), cards: cards);
    } on Object {
      return null;
    }
  });

  Future<void> writeHome(String? memberId, ItemCards cards, {DateTime? now}) =>
      _inTurn(() async {
        try {
          final file = await _homeFile(memberId);
          final payload = <String, Object?>{
            'savedAt': (now ?? DateTime.now().toUtc())
                .toUtc()
                .toIso8601String(),
            'cards': cards.toJson(),
          };
          await file.writeAsString(jsonEncode(payload));
        } on Object {
          // Cache write failure should not block the screen.
        }
      });

  Future<CachedItem?> readItem(String? memberId, String itemId) =>
      _inTurn(() async {
        final entries = await _readItemEntries(memberId);
        for (final entry in entries) {
          if (entry.item.id == itemId) {
            return entry;
          }
        }
        return null;
      });

  Future<void> writeItem(String? memberId, Item item, {DateTime? now}) =>
      _inTurn(() async {
        try {
          final entries = await _readItemEntries(memberId);
          final updated = <CachedItem>[
            CachedItem(
              savedAt: (now ?? DateTime.now().toUtc()).toUtc(),
              item: item,
            ),
            ...entries.where((CachedItem e) => e.item.id != item.id),
          ];
          final capped = updated.length > maxItems
              ? updated.sublist(0, maxItems)
              : updated;
          final file = await _itemsFile(memberId);
          final payload = <String, Object?>{
            'entries': capped
                .map(
                  (CachedItem e) => <String, Object?>{
                    'savedAt': e.savedAt.toIso8601String(),
                    'item': e.item.toJson(),
                  },
                )
                .toList(),
          };
          await file.writeAsString(jsonEncode(payload));
        } on Object {
          // Cache write failure should not block the screen.
        }
      });

  /// Messages without a signal. Rows that cannot be read are left out.
  Future<List<WaitingMessage>> readWaiting(String memberId) =>
      _inTurn(() async {
        try {
          final file = await _waitingFile(memberId);
          if (!file.existsSync()) {
            return const <WaitingMessage>[];
          }
          final raw = jsonDecode(await file.readAsString());
          final result = <WaitingMessage>[];
          for (final row in raw is List<Object?> ? raw : const <Object?>[]) {
            try {
              result.add(WaitingMessage.fromJson(row));
            } on FormatException {
              // Drop a malformed row.
            }
          }
          return result;
        } on Object {
          return const <WaitingMessage>[];
        }
      });

  Future<void> writeWaiting(String memberId, List<WaitingMessage> all) =>
      _inTurn(() async {
        try {
          final file = await _waitingFile(memberId);
          await file.writeAsString(
            jsonEncode(all.map((WaitingMessage one) => one.toJson()).toList()),
          );
        } on Object {
          // It still waits in the memory.
        }
      });

  Future<String?> readLastMemberId() => _inTurn(() async {
    try {
      final file = await _memberFile();
      if (!file.existsSync()) {
        return null;
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map<String, Object?>) {
        return null;
      }
      final id = raw['memberId'];
      return id is String && id.isNotEmpty ? id : null;
    } on Object {
      return null;
    }
  });

  Future<void> writeLastMemberId(String memberId) => _inTurn(() async {
    try {
      final file = await _memberFile();
      await file.writeAsString(
        jsonEncode(<String, Object?>{'memberId': memberId}),
      );
    } on Object {
      // Ignore cache write errors.
    }
  });

  Future<void> clearLastMemberId() => _inTurn(() async {
    try {
      final file = await _memberFile();
      if (file.existsSync()) {
        await file.delete();
      }
    } on Object {
      // Ignore missing or locked files.
    }
  });

  Future<void> clearForMember(String? memberId, {bool keepWaiting = false}) =>
      _inTurn(() async {
        try {
          final home = await _homeFile(memberId);
          if (home.existsSync()) {
            await home.delete();
          }
          final items = await _itemsFile(memberId);
          if (items.existsSync()) {
            await items.delete();
          }
          if (!keepWaiting) {
            final waiting = await _waitingFile(memberId);
            if (waiting.existsSync()) {
              await waiting.delete();
            }
          }
        } on Object {
          // Ignore missing or locked files on sign out.
        }
      });

  Future<List<CachedItem>> _readItemEntries(String? memberId) async {
    try {
      final file = await _itemsFile(memberId);
      if (!file.existsSync()) {
        return <CachedItem>[];
      }
      final raw = jsonDecode(await file.readAsString());
      if (raw is! Map<String, Object?>) {
        return <CachedItem>[];
      }
      final list = raw['entries'];
      if (list is! List<Object?>) {
        return <CachedItem>[];
      }
      final result = <CachedItem>[];
      for (final row in list) {
        if (row is! Map<String, Object?>) {
          continue;
        }
        final savedAt = DateTime.tryParse(row['savedAt'] as String? ?? '');
        if (savedAt == null) {
          continue;
        }
        try {
          result.add(
            CachedItem(
              savedAt: savedAt.toUtc(),
              item: Item.fromJson(row['item']),
            ),
          );
        } on FormatException {
          // Drop malformed cached row.
        }
      }
      return result;
    } on Object {
      return <CachedItem>[];
    }
  }

  Future<File> _homeFile(String? memberId) async {
    final dir = await _directoryProvider();
    final scope = _scope(memberId);
    return File(
      '${dir.path}${Platform.pathSeparator}passalong_home_$scope.json',
    );
  }

  Future<File> _itemsFile(String? memberId) async {
    final dir = await _directoryProvider();
    final scope = _scope(memberId);
    return File(
      '${dir.path}${Platform.pathSeparator}passalong_items_$scope.json',
    );
  }

  Future<File> _waitingFile(String? memberId) async {
    final dir = await _directoryProvider();
    return File(
      '${dir.path}${Platform.pathSeparator}'
      'passalong_waiting_${_scope(memberId)}.json',
    );
  }

  Future<File> _memberFile() async {
    final dir = await _directoryProvider();
    return File('${dir.path}${Platform.pathSeparator}passalong_member.json');
  }

  String _scope(String? memberId) {
    if (memberId == null || memberId.isEmpty) {
      return 'guest';
    }
    return memberId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }
}
