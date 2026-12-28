import 'package:flutter/material.dart' hide Ink;

import '../data/draft_controller.dart';
import '../l10n/made/texts.dart';
import 'look.dart';
import 'problems.dart';
import 'tokens.dart';

class PhotoUploadRow extends StatelessWidget {
  const PhotoUploadRow({
    super.key,
    required this.upload,
    required this.onRetry,
    required this.onDiscard,
  });

  final PhotoUpload upload;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);
    final percent = (upload.progress * 100).round().clamp(0, 100);

    return Container(
      padding: const EdgeInsetsDirectional.all(8),
      decoration: BoxDecoration(
        color: ink.raised,
        border: Border.all(color: upload.failed ? ink.bad : ink.line),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(Sizes.radius),
                child: SizedBox(
                  width: 48,
                  height: 48,
                  child: Image.memory(
                    upload.bytes,
                    fit: BoxFit.cover,
                    errorBuilder:
                        (
                          BuildContext context,
                          Object error,
                          StackTrace? stackTrace,
                        ) {
                          return ColoredBox(
                            color: ink.card,
                            child: Icon(Icons.photo_outlined, color: ink.ink2),
                          );
                        },
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      upload.filename,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 4),
                    if (!upload.failed) ...<Widget>[
                      LinearProgressIndicator(
                        value: upload.progress > 0 ? upload.progress : null,
                        color: ink.stamp,
                        backgroundColor: ink.card,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        texts.photoUploading(percent),
                        style: theme.textTheme.bodySmall,
                      ),
                    ] else
                      Text(
                        upload.error == null
                            ? texts.problemPhotoBad
                            : problemText(upload.error!, texts),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: ink.bad,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (upload.failed) ...<Widget>[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                OutlinedButton(onPressed: onRetry, child: Text(texts.tryAgain)),
                TextButton(onPressed: onDiscard, child: Text(texts.remove)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
