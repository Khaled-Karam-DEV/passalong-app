import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/draft_controller.dart';
import '../data/models.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'item_photo.dart';
import 'look.dart';
import 'photo_upload_row.dart';
import 'tokens.dart';

enum _PhotoAction { cover, up, down, remove }

class PhotoStrip extends StatelessWidget {
  const PhotoStrip({
    super.key,
    required this.shop,
    required this.controller,
    required this.onTakePhoto,
    required this.onPickGallery,
    this.errorText,
  });

  final Shop shop;
  final DraftController controller;
  final VoidCallback onTakePhoto;
  final VoidCallback onPickGallery;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final photos = controller.photos;
    final uploads = controller.uploads;
    final total = photos.length + uploads.length;
    final canAdd = total < shop.rules.photosMax;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: <Widget>[
            Text(texts.photosHeading, style: theme.textTheme.titleMedium),
            Text(texts.photoCount(total), style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: <Widget>[
            OutlinedButton.icon(
              onPressed: canAdd ? onTakePhoto : null,
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(texts.takePhoto),
            ),
            OutlinedButton.icon(
              onPressed: canAdd ? onPickGallery : null,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(texts.pickGallery),
            ),
          ],
        ),
        if (errorText != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            errorText!,
            style: theme.textTheme.bodySmall?.copyWith(color: ink.bad),
          ),
        ],
        if (photos.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: photos.length,
            onReorderItem: (int from, int to) =>
                unawaited(controller.movePhotoTo(from, to)),
            itemBuilder: (BuildContext context, int index) {
              final photo = photos[index];
              return _UploadedPhotoRow(
                key: ValueKey<String>(photo.id),
                index: index,
                total: photos.length,
                photo: photo,
                shop: shop,
                onAction: (_PhotoAction action) =>
                    _handleAction(action, index, photo.id),
              );
            },
          ),
        ],
        for (final upload in uploads) ...<Widget>[
          const SizedBox(height: 8),
          PhotoUploadRow(
            upload: upload,
            onRetry: () => unawaited(controller.retryPhoto(upload.id)),
            onDiscard: () => controller.discardUpload(upload.id),
          ),
        ],
      ],
    );
  }

  void _handleAction(_PhotoAction action, int index, String photoId) {
    switch (action) {
      case _PhotoAction.cover:
        unawaited(controller.movePhotoTo(index, 0));
      case _PhotoAction.up:
        unawaited(controller.movePhotoTo(index, index - 1));
      case _PhotoAction.down:
        unawaited(controller.movePhotoTo(index, index + 1));
      case _PhotoAction.remove:
        unawaited(controller.removePhoto(photoId));
    }
  }
}

class _UploadedPhotoRow extends StatelessWidget {
  const _UploadedPhotoRow({
    super.key,
    required this.index,
    required this.total,
    required this.photo,
    required this.shop,
    required this.onAction,
  });

  final int index;
  final int total;
  final Photo photo;
  final Shop shop;
  final void Function(_PhotoAction action) onAction;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);

    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      padding: const EdgeInsetsDirectional.all(8),
      decoration: BoxDecoration(
        color: ink.card,
        border: Border.all(color: ink.line),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Row(
        children: <Widget>[
          ReorderableDragStartListener(
            index: index,
            child: Semantics(
              label: texts.reorderPhoto,
              child: const SizedBox(
                width: 48,
                height: 48,
                child: Icon(Icons.drag_handle),
              ),
            ),
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(Sizes.radius),
            child: SizedBox(
              width: 56,
              height: 56,
              child: ItemPhoto(shop: shop, photo: photo, width: 320),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              index == 0
                  ? texts.coverPhoto
                  : texts.photoCounter(index + 1, total),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          PopupMenuButton<_PhotoAction>(
            tooltip: texts.photoOptions,
            onSelected: onAction,
            itemBuilder: (BuildContext context) =>
                <PopupMenuEntry<_PhotoAction>>[
                  if (index > 0)
                    PopupMenuItem<_PhotoAction>(
                      value: _PhotoAction.cover,
                      child: Text(texts.makeCover),
                    ),
                  if (index > 0)
                    PopupMenuItem<_PhotoAction>(
                      value: _PhotoAction.up,
                      child: Text(texts.moveUp),
                    ),
                  if (index < total - 1)
                    PopupMenuItem<_PhotoAction>(
                      value: _PhotoAction.down,
                      child: Text(texts.moveDown),
                    ),
                  PopupMenuItem<_PhotoAction>(
                    value: _PhotoAction.remove,
                    child: Text(texts.remove),
                  ),
                ],
          ),
        ],
      ),
    );
  }
}
