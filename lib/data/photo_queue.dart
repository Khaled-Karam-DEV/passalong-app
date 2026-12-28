import 'dart:async';
import 'dart:typed_data';

import 'api.dart';
import 'models.dart';
import 'photo_picker.dart';
import 'shop.dart';

class PhotoUpload {
  PhotoUpload({
    required this.id,
    required this.bytes,
    required this.filename,
    required this.idempotencyKey,
    this.progress = 0,
    this.failed = false,
    this.error,
  });

  final String id;
  final Uint8List bytes;
  final String filename;
  final String idempotencyKey;
  double progress;
  bool failed;
  ApiProblem? error;
}

class PhotoQueue {
  PhotoQueue({
    required this.shop,
    required this.onChanged,
    required this.onItemUpdated,
    required this.onProblem,
    required this.isDisposed,
    required this.runSerialized,
  });

  final Shop shop;
  final void Function() onChanged;
  final void Function(Item updated) onItemUpdated;
  final void Function(ApiProblem problem) onProblem;
  final bool Function() isDisposed;
  final Future<Item?> Function(Future<Item?> Function() step) runSerialized;

  final List<PhotoUpload> _uploads = <PhotoUpload>[];
  final List<Completer<void>> _active = <Completer<void>>[];
  int _generation = 0;

  List<PhotoUpload> get uploads => List<PhotoUpload>.unmodifiable(_uploads);
  bool get hasActiveUploads => _active.isNotEmpty;

  bool _stale(int gen) => isDisposed() || gen != _generation;

  Future<void> waitForActiveUploads() async {
    while (_active.isNotEmpty) {
      final pending = _active.map((Completer<void> c) => c.future).toList();
      await Future.wait(pending);
    }
  }

  List<PickedPhoto> filterBySize(List<PickedPhoto> picked) {
    final maxBytes = shop.rules.photoBytesMax;
    final valid = <PickedPhoto>[];
    var hadTooLarge = false;
    for (final photo in picked) {
      if (photo.bytes.length > maxBytes) {
        hadTooLarge = true;
      } else {
        valid.add(photo);
      }
    }
    if (hadTooLarge) {
      onProblem(ApiProblem(status: 413, code: 'photo_too_large'));
    }
    return valid;
  }

  void clear() {
    _generation++;
    _uploads.clear();
    for (final done in List<Completer<void>>.from(_active)) {
      if (!done.isCompleted) {
        done.complete();
      }
    }
    _active.clear();
  }

  Future<void> addBatch(
    String itemId,
    int currentPhotoCount,
    List<PickedPhoto> picked,
  ) async {
    final gen = _generation;
    final remaining =
        shop.rules.photosMax - currentPhotoCount - _uploads.length;
    if (remaining <= 0 || picked.isEmpty) {
      return;
    }
    final batch = picked.take(remaining).toList();
    final created = <PhotoUpload>[];
    for (final file in batch) {
      final upload = PhotoUpload(
        id: shop.newIdempotencyKey(),
        bytes: file.bytes,
        filename: file.filename,
        idempotencyKey: shop.newIdempotencyKey(),
      );
      _uploads.add(upload);
      created.add(upload);
    }
    onChanged();
    await _trackActive(() async {
      for (final upload in created) {
        if (_stale(gen)) {
          return;
        }
        await _uploadOne(itemId, upload, gen);
      }
    });
  }

  Future<void> retry(String itemId, String uploadId) async {
    final gen = _generation;
    for (final upload in _uploads) {
      if (upload.id == uploadId) {
        await _trackActive(() => _uploadOne(itemId, upload, gen));
        return;
      }
    }
  }

  void discard(String uploadId) {
    _uploads.removeWhere((PhotoUpload u) => u.id == uploadId);
    onChanged();
  }

  Future<void> reorder(Item current, int oldIndex, int newIndex) async {
    final gen = _generation;
    var target = newIndex;
    if (oldIndex < target) {
      target -= 1;
    }
    if (oldIndex == target ||
        oldIndex < 0 ||
        target < 0 ||
        oldIndex >= current.photos.length ||
        target >= current.photos.length) {
      return;
    }
    final ids = current.photos.map((Photo p) => p.id).toList();
    final moved = ids.removeAt(oldIndex);
    ids.insert(target, moved);
    try {
      await runSerialized(() async {
        if (_stale(gen)) {
          return null;
        }
        final updated = await shop.orderPhotos(current.id, ids);
        if (_stale(gen)) {
          return null;
        }
        onItemUpdated(updated);
        return updated;
      });
    } on ApiProblem catch (problem) {
      if (!_stale(gen)) {
        onProblem(problem);
      }
    }
  }

  Future<void> remove(String itemId, String photoId) async {
    final gen = _generation;
    try {
      await runSerialized(() async {
        if (_stale(gen)) {
          return null;
        }
        final updated = await shop.removePhoto(itemId, photoId);
        if (_stale(gen)) {
          return null;
        }
        onItemUpdated(updated);
        return updated;
      });
    } on ApiProblem catch (problem) {
      if (!_stale(gen)) {
        onProblem(problem);
      }
    }
  }

  Future<void> _trackActive(Future<void> Function() run) async {
    final done = Completer<void>();
    _active.add(done);
    try {
      await run();
    } finally {
      _active.remove(done);
      if (!done.isCompleted) {
        done.complete();
      }
    }
  }

  Future<void> _uploadOne(String itemId, PhotoUpload upload, int gen) async {
    if (_stale(gen)) {
      return;
    }
    upload.failed = false;
    upload.error = null;
    upload.progress = 0;
    onChanged();
    try {
      await runSerialized(() async {
        if (_stale(gen)) {
          return null;
        }
        final updated = await shop.addPhoto(
          itemId,
          bytes: upload.bytes,
          filename: upload.filename,
          idempotencyKey: upload.idempotencyKey,
          onProgress: (double progress) {
            if (!_stale(gen)) {
              upload.progress = progress;
              onChanged();
            }
          },
        );
        if (_stale(gen)) {
          return null;
        }
        _uploads.removeWhere((PhotoUpload u) => u.id == upload.id);
        onItemUpdated(updated);
        return updated;
      });
    } on ApiProblem catch (problem) {
      if (_stale(gen)) {
        return;
      }
      upload.failed = true;
      upload.error = problem;
      onChanged();
    }
  }
}
