import 'dart:async';

import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/services.dart';

import '../data/api.dart';
import '../data/models.dart';
import '../data/outbox.dart' show newUuid;
import '../data/photo_picker.dart';
import '../data/photo_queue.dart' show PhotoUpload;
import '../data/trusts.dart';
import '../l10n/made/texts.dart';
import 'look.dart';
import 'photo_upload_row.dart';
import 'shop_picture.dart';
import 'small.dart';
import 'tokens.dart';

/// Uploaded problem photos and queued uploads with stable idempotency keys.
class TroublePhotos extends StatefulWidget {
  const TroublePhotos({
    super.key,
    required this.orderId,
    required this.trouble,
    required this.trusts,
    required this.photoPicker,
    required this.maxBytes,
    required this.busy,
    required this.onChanged,
  });

  final String orderId;
  final Trouble trouble;
  final Trusts trusts;
  final PhotoPicker photoPicker;
  final int maxBytes;
  final bool busy;
  final VoidCallback onChanged;

  @override
  State<TroublePhotos> createState() => _TroublePhotosState();
}

class _TroublePhotosState extends State<TroublePhotos> {
  final List<PhotoUpload> _uploads = <PhotoUpload>[];
  ApiProblem? _problem;

  @override
  void didUpdateWidget(covariant TroublePhotos oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.orderId != widget.orderId) {
      _uploads.clear();
      _problem = null;
    }
  }

  Future<void> _addPhoto() async {
    final room = 4 - widget.trouble.photos.length - _uploads.length;
    if (room <= 0) return;
    setState(() => _problem = null);
    final List<PickedPhoto> picked;
    try {
      picked = await widget.photoPicker.pickFromGallery(limit: room);
    } on PhotoPickException {
      if (mounted) {
        setState(() => _problem = ApiProblem(status: 0, code: 'photo_denied'));
      }
      return;
    } on PlatformException {
      if (mounted) {
        setState(() => _problem = ApiProblem(status: 0, code: 'photo_denied'));
      }
      return;
    }
    if (!mounted || picked.isEmpty) return;

    final batch = <PhotoUpload>[];
    var hadTooLarge = false;
    for (final photo in picked.take(room)) {
      if (photo.bytes.length > widget.maxBytes) {
        hadTooLarge = true;
        continue;
      }
      final upload = PhotoUpload(
        id: newUuid(),
        bytes: photo.bytes,
        filename: photo.filename,
        idempotencyKey: newUuid(),
      );
      _uploads.add(upload);
      batch.add(upload);
    }
    setState(() {
      if (hadTooLarge) {
        _problem = ApiProblem(status: 413, code: 'photo_too_large');
      }
    });

    var anyUploaded = false;
    for (final upload in batch) {
      if (!mounted) return;
      if (await _uploadOne(upload)) anyUploaded = true;
    }
    if (mounted && anyUploaded) widget.onChanged();
  }

  Future<bool> _uploadOne(PhotoUpload upload) async {
    if (!mounted) return false;
    setState(() {
      upload.failed = false;
      upload.error = null;
      upload.progress = 0;
    });
    try {
      await widget.trusts.addPhoto(
        widget.orderId,
        PickedPhoto(bytes: upload.bytes, filename: upload.filename),
        upload.idempotencyKey,
        onProgress: (double progress) {
          if (mounted) setState(() => upload.progress = progress);
        },
      );
      if (!mounted) return false;
      setState(() {
        _uploads.removeWhere((PhotoUpload u) => u.id == upload.id);
      });
      return true;
    } on ApiProblem catch (error) {
      if (!mounted) return false;
      setState(() {
        upload.failed = true;
        upload.error = error;
      });
      return false;
    }
  }

  Future<void> _retryUpload(PhotoUpload upload) async {
    if (await _uploadOne(upload) && mounted) widget.onChanged();
  }

  void _discardUpload(String id) {
    setState(() => _uploads.removeWhere((PhotoUpload u) => u.id == id));
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final quiet = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: ink.ink2);
    final trouble = widget.trouble;
    final uploading = _uploads.any((PhotoUpload u) => !u.failed);
    final hasRoom = trouble.photos.length + _uploads.length < 4;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (trouble.photos.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final (index, photo) in trouble.photos.indexed)
                ClipRRect(
                  borderRadius: BorderRadius.circular(Sizes.radius),
                  child: Image(
                    image: shopPicture(
                      widget.trusts.api,
                      widget.trusts.photoUrl(photo.id, 320),
                      width: 320,
                      headers: widget.trusts.photoHeaders,
                    ),
                    width: 80,
                    height: 80,
                    fit: BoxFit.cover,
                    semanticLabel: texts.troublePhoto(index + 1),
                    errorBuilder: (_, _, _) => Container(
                      width: 80,
                      height: 80,
                      color: ink.raised,
                      child: Icon(Icons.photo_outlined, color: ink.ink2),
                    ),
                  ),
                ),
            ],
          ),
        ],
        for (final upload in _uploads) ...<Widget>[
          const SizedBox(height: 8),
          PhotoUploadRow(
            upload: upload,
            onRetry: () => unawaited(_retryUpload(upload)),
            onDiscard: () => _discardUpload(upload.id),
          ),
        ],
        if (trouble.canAddPhotos) ...<Widget>[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: widget.busy || uploading || !hasRoom
                ? null
                : () => unawaited(_addPhoto()),
            child: Text(texts.troubleAddPhoto),
          ),
          const SizedBox(height: 4),
          Text(texts.troublePhotoHelp, style: quiet),
        ],
        ProblemLine(problem: _problem),
      ],
    );
  }
}
