import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';
import 'photo_picker.dart';
import 'photo_queue.dart';
import 'shop.dart';
import 'try_keys.dart';

export 'photo_queue.dart' show PhotoUpload;

enum SaveStatus { idle, saving, saved, retrying, failed, conflict }

class DraftController extends ChangeNotifier {
  DraftController({
    required this.shop,
    Item? initialItem,
    this.autosaveDelay = const Duration(milliseconds: 800),
    this.retryDelay = const Duration(seconds: 2),
  }) : _item = initialItem,
       _draft = initialItem == null
           ? const ItemDraft()
           : ItemDraft.fromItem(initialItem),
       _version = initialItem?.version ?? 0,
       _createKeys = TryKeys(shop.newIdempotencyKey) {
    _photoQueue = PhotoQueue(
      shop: shop,
      onChanged: _notify,
      onItemUpdated: _mergeItemFromPhotoChange,
      onProblem: setProblem,
      isDisposed: () => _disposed,
      runSerialized: _gate.run<Item?>,
    );
  }

  final Shop shop;
  final Duration autosaveDelay;
  final Duration retryDelay;

  late final PhotoQueue _photoQueue;
  final TryKeys _createKeys;

  /// The first text, as it was sent, while nobody knows if it arrived.
  ItemDraft? _unsure;
  final TurnGate _gate = TurnGate();
  Item? _item;
  ItemDraft _draft;
  int _version;
  SaveStatus _status = SaveStatus.idle;
  Map<String, String> _fieldErrors = const <String, String>{};
  ApiProblem? _lastProblem;
  Timer? _debounce;
  Timer? _retryTimer;
  Completer<void>? _saveLoopCompleter;
  bool _saving = false;
  bool _dirty = false;
  bool _inputInvalid = false;
  int _editSeq = 0;
  int _generation = 0;
  bool _disposed = false;

  Item? get item => _item;
  ItemDraft get draft => _draft;
  int get version => _version;
  SaveStatus get status => _status;
  Map<String, String> get fieldErrors => _fieldErrors;
  ApiProblem? get lastProblem => _lastProblem;
  List<Photo> get photos => _item?.photos ?? const <Photo>[];
  List<PhotoUpload> get uploads => _photoQueue.uploads;
  bool get hasActiveUploads => _photoQueue.hasActiveUploads;
  bool get hasDirtyChanges => _dirty;
  bool get isLive => _item?.state == ItemState.live;

  bool _isStale(int gen) => _disposed || gen != _generation;
  bool get _canContinue =>
      _status != SaveStatus.conflict && _status != SaveStatus.failed;

  static bool _shouldRetry(ApiProblem problem) =>
      problem.status == 0 || problem.status == 429 || problem.status >= 500;

  void setLocalInputBlocked(bool blocked) {
    if (_disposed || _inputInvalid == blocked) return;
    _inputInvalid = blocked;
    if (blocked) pauseTimers();
  }

  void setProblem(ApiProblem? problem) {
    if (_disposed) return;
    _lastProblem = problem;
    _notify();
  }

  void pauseTimers() {
    _debounce?.cancel();
    _retryTimer?.cancel();
  }

  Future<void> waitForActiveUploads() => _photoQueue.waitForActiveUploads();

  void updateDraft(ItemDraft next, {String? clearFieldError}) {
    if (_disposed) return;
    _draft = next;
    _dirty = true;
    _editSeq++;
    if (_status == SaveStatus.failed) {
      _status = SaveStatus.idle;
      _lastProblem = null;
    }
    if (clearFieldError != null && _fieldErrors.containsKey(clearFieldError)) {
      _fieldErrors = Map<String, String>.from(_fieldErrors)
        ..remove(clearFieldError);
    }
    pauseTimers();
    if (!_inputInvalid) {
      _debounce = Timer(autosaveDelay, () {
        if (!_disposed && !_inputInvalid) unawaited(flushSave());
      });
    }
    _notify();
  }

  Future<bool> flushSave() async {
    if (_disposed || _inputInvalid) return false;
    pauseTimers();
    if (!_dirty && _item != null) return _canContinue;
    if (!_dirty && _item == null && _status == SaveStatus.failed) return false;
    if (_saving) {
      await _saveLoopCompleter?.future;
      return !_dirty && _canContinue;
    }
    return _runSaveLoop();
  }

  Future<bool> _runSaveLoop() async {
    final gen = _generation;
    _saving = true;
    final done = Completer<void>();
    _saveLoopCompleter = done;
    var ok = true;
    try {
      while (!_isStale(gen) && !_inputInvalid && (_dirty || _item == null)) {
        final snapshot = _draft;
        final sentSeq = _editSeq;
        _dirty = false;
        _status = SaveStatus.saving;
        _lastProblem = null;
        _notify();
        try {
          final saved = await _gate.run<Item?>(() => _sendDraft(gen, snapshot));
          if (_isStale(gen) || saved == null) return false;
          _item = saved;
          _version = saved.version;
          if (_editSeq == sentSeq && !_dirty) _status = SaveStatus.saved;
          _notify();
        } on ApiProblem catch (problem) {
          if (_isStale(gen)) return false;
          ok = false;
          _handleSaveProblem(problem);
          break;
        }
      }
    } finally {
      if (identical(_saveLoopCompleter, done)) {
        _saving = false;
        _saveLoopCompleter = null;
      }
      if (!done.isCompleted) done.complete();
    }
    return ok && !_dirty;
  }

  Future<Item?> _sendDraft(int gen, ItemDraft snapshot) async {
    if (_isStale(gen)) return null;
    if (_item == null) return _create(gen, snapshot);
    return shop.changeItem(_item!.id, snapshot, version: _version);
  }

  /// After a lost answer the draft may be there already. So the same text is
  /// asked for once more with the same key, and only then comes the new one:
  /// another text with this key is refused, with another key it is a second
  /// draft.
  Future<Item?> _create(int gen, ItemDraft snapshot) async {
    final sent = _unsure ?? snapshot;
    final body = jsonEncode(sent.toCreateJson());
    final isOld = body != jsonEncode(snapshot.toCreateJson());
    try {
      final made = await shop.createDraft(
        sent,
        idempotencyKey: _createKeys.keyFor(body),
      );
      if (_isStale(gen)) return null;
      _createKeys.answered();
      _unsure = null;
      if (isOld) _dirty = true;
      return made;
    } on ApiProblem catch (problem) {
      if (_isStale(gen)) return null;
      _createKeys.answered(problem);
      _unsure = isUnsure(problem) ? sent : null;
      if (isOld && _unsure == null) return _create(gen, snapshot);
      rethrow;
    }
  }

  void _handleSaveProblem(ApiProblem problem) {
    _lastProblem = problem;
    if (problem.code == 'version_old') {
      _dirty = true;
      _status = SaveStatus.conflict;
    } else if (_shouldRetry(problem)) {
      _dirty = true;
      if (problem.fields.isNotEmpty) _fieldErrors = problem.fields;
      _status = SaveStatus.retrying;
      _scheduleRetry(problem);
    } else {
      _dirty = false;
      _fieldErrors = problem.fields;
      _status = SaveStatus.failed;
    }
    _notify();
  }

  /// Takes over what was changed somewhere else. What this person typed and
  /// could not save stays, and is saved with the next step.
  Future<bool> reloadVersion() async {
    final current = _item;
    if (_disposed || current == null) return false;
    final gen = _generation;
    try {
      final latest = await _gate.run<Item?>(
        () async => _isStale(gen) ? null : shop.getItem(current.id),
      );
      if (_isStale(gen) || latest == null) return false;
      _draft = _draft.over(
        ItemDraft.fromItem(latest),
        before: ItemDraft.fromItem(_item ?? current),
      );
      _item = latest;
      _version = latest.version;
      _status = SaveStatus.idle;
      _lastProblem = null;
      _notify();
      return true;
    } on ApiProblem catch (problem) {
      if (!_isStale(gen)) setProblem(problem);
      return false;
    }
  }

  Future<void> addPhotos(List<PickedPhoto> picked) async {
    if (_disposed || picked.isEmpty) return;
    final gen = _generation;
    final valid = _photoQueue.filterBySize(picked);
    if (valid.isEmpty) return;
    if (_item == null) {
      if (_inputInvalid) return;
      _dirty = true;
      if (!await flushSave() || _item == null || _isStale(gen)) return;
    }
    if (_fieldErrors.containsKey('photos')) {
      _fieldErrors = Map<String, String>.from(_fieldErrors)..remove('photos');
    }
    await _photoQueue.addBatch(_item!.id, photos.length, valid);
  }

  Future<void> retryPhoto(String uploadId) async {
    if (!_disposed && _item != null) {
      await _photoQueue.retry(_item!.id, uploadId);
    }
  }

  void discardUpload(String uploadId) {
    if (!_disposed) _photoQueue.discard(uploadId);
  }

  Future<void> reorderPhotos(int oldIndex, int newIndex) async {
    if (!_disposed && _item != null) {
      await _photoQueue.reorder(_item!, oldIndex, newIndex);
    }
  }

  Future<void> movePhotoTo(int fromIndex, int toIndex) =>
      reorderPhotos(fromIndex, toIndex > fromIndex ? toIndex + 1 : toIndex);

  Future<void> removePhoto(String photoId) async {
    if (!_disposed && _item != null) {
      await _photoQueue.remove(_item!.id, photoId);
    }
  }

  Future<Item?> publish() async {
    if (_disposed || _inputInvalid) return null;
    final gen = _generation;
    _fieldErrors = const <String, String>{};
    _lastProblem = null;
    await _photoQueue.waitForActiveUploads();
    if (_isStale(gen)) return null;
    _dirty = true;
    if (!await flushSave() || _item == null || _isStale(gen)) return null;
    try {
      final published = await _gate.run<Item?>(
        () async =>
            _isStale(gen) || _item == null ? null : shop.publishItem(_item!.id),
      );
      if (_isStale(gen) || published == null) return null;
      _item = published;
      _version = published.version;
      _fieldErrors = const <String, String>{};
      _status = SaveStatus.saved;
      _notify();
      return published;
    } on ApiProblem catch (problem) {
      if (_isStale(gen)) return null;
      _lastProblem = problem;
      if (problem.fields.isNotEmpty) {
        _fieldErrors = problem.fields;
        // The draft is kept, but "Saved" next to "Needed" reads as if all is
        // well.
        _status = SaveStatus.idle;
      }
      _notify();
      return null;
    }
  }

  void setFieldErrors(Map<String, String> errors) {
    if (_disposed) return;
    _fieldErrors = Map<String, String>.unmodifiable(errors);
    _notify();
  }

  void resetForNewDraft() {
    if (_disposed) return;
    _generation++;
    pauseTimers();
    _gate.reset();
    final oldDone = _saveLoopCompleter;
    _saving = false;
    _saveLoopCompleter = null;
    if (oldDone != null && !oldDone.isCompleted) oldDone.complete();
    _item = null;
    _draft = const ItemDraft();
    _version = 0;
    _createKeys.answered();
    _unsure = null;
    _status = SaveStatus.idle;
    _fieldErrors = const <String, String>{};
    _lastProblem = null;
    _photoQueue.clear();
    _dirty = false;
    _inputInvalid = false;
    _editSeq = 0;
    _notify();
  }

  void _mergeItemFromPhotoChange(Item updated) {
    final current = _item;
    if (current != null && current.id != updated.id) return;
    if (current == null || updated.version >= _version) {
      _item = updated;
      _version = updated.version;
    }
    _notify();
  }

  void _scheduleRetry(ApiProblem problem) {
    _retryTimer?.cancel();
    final delay = problem.retryAfter == null
        ? retryDelay
        : Duration(seconds: problem.retryAfter!);
    _retryTimer = Timer(delay, () {
      if (!_disposed &&
          !_inputInvalid &&
          _dirty &&
          _status == SaveStatus.retrying) {
        unawaited(flushSave());
      }
    });
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    pauseTimers();
    _photoQueue.clear();
    super.dispose();
  }
}
