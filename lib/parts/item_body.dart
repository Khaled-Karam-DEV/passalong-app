import 'package:flutter/material.dart' hide Ink;

import '../data/api.dart';
import '../data/models.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'item_gallery.dart';
import 'item_grid.dart';
import 'look.dart';
import 'problems.dart';
import 'stamp.dart';
import 'tokens.dart';

class ItemBody extends StatelessWidget {
  const ItemBody({
    super.key,
    required this.item,
    required this.shop,
    required this.acting,
    required this.onRefresh,
    required this.onEdit,
    required this.onToggleLive,
    required this.onRemove,
    this.offlineSince,
    this.error,
    this.buyer,
    this.saver,
    this.onReviews,
    this.onReport,
  });

  final Item item;
  final Shop shop;
  final bool acting;
  final Future<void> Function() onRefresh;
  final VoidCallback onEdit;
  final void Function(bool publish) onToggleLive;
  final VoidCallback onRemove;
  final DateTime? offlineSince;
  final ApiProblem? error;

  /// What somebody who is not the seller can do.
  final Widget? buyer;
  final Widget? saver;
  final VoidCallback? onReviews;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final locale = Localizations.localeOf(context);
    final category = shop.categoryBySlug(item.category);
    // Without postage it is handed over, which stands beside it.
    final postageLabel = item.postage == 0
        ? null
        : texts.postageAmount(money(item.postage, shop.rules.currency));
    final sellerName = item.seller.name.trim().isEmpty
        ? texts.formerMember
        : item.seller.name.trim();
    final canEdit =
        item.mine &&
        (item.state == ItemState.draft || item.state == ItemState.live);

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          if (offlineSince != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 12),
              child: OfflineBar(savedAt: offlineSince!, onRetry: onRefresh),
            ),
          ItemGallery(item: item, shop: shop),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(item.title, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: <Widget>[
                    if (item.condition != null)
                      Text(
                        conditionLabel(item.condition!, texts),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (category != null)
                      Text(
                        category.names.forLocale(locale),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: ink.ink2,
                        ),
                      ),
                    if (item.seller.town.isNotEmpty)
                      Text(
                        texts.handOverIn(item.seller.town),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: ink.ink2,
                        ),
                      ),
                    if (postageLabel != null)
                      Text(
                        postageLabel,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: ink.ink2,
                        ),
                      ),
                  ],
                ),
                if (buyer != null) ...<Widget>[
                  const SizedBox(height: 20),
                  buyer!,
                ],
                if (saver != null) ...<Widget>[
                  const SizedBox(height: 12),
                  saver!,
                ],
                if (item.details.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(texts.detailsHeading, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  _DetailsList(
                    details: item.details,
                    category: category,
                    locale: locale,
                  ),
                ],
                if (item.description.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 16),
                  Text(own(item.description), style: theme.textTheme.bodyLarge),
                ],
                if (onReport != null) ...<Widget>[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: onReport,
                    child: Text(texts.reportStart),
                  ),
                ],
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsetsDirectional.all(12),
                  decoration: BoxDecoration(
                    color: ink.card,
                    border: Border.all(color: ink.line),
                    borderRadius: BorderRadius.circular(Sizes.radius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        texts.sellerHeading,
                        style: theme.textTheme.labelMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(sellerName, style: theme.textTheme.titleMedium),
                      if (item.seller.town.isNotEmpty)
                        Text(
                          item.seller.town,
                          style: theme.textTheme.bodySmall,
                        ),
                      if (onReviews != null)
                        TextButton(
                          onPressed: onReviews,
                          child: Text(texts.reviewsHeading),
                        ),
                    ],
                  ),
                ),
                if (item.owners.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 20),
                  Text(texts.ownersHeading, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: <Widget>[
                      for (var i = 0; i < item.owners.length; i++)
                        OwnerStamp(owner: item.owners[i], index: i),
                    ],
                  ),
                ],
                if (error != null && offlineSince == null) ...<Widget>[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      problemText(error!, texts),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: ink.bad,
                      ),
                    ),
                  ),
                ],
                if (canEdit) ...<Widget>[
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: <Widget>[
                      FilledButton(
                        onPressed: acting ? null : onEdit,
                        child: Text(texts.changeItem),
                      ),
                      if (item.state == ItemState.live)
                        OutlinedButton(
                          onPressed: acting ? null : () => onToggleLive(false),
                          child: Text(texts.takeDown),
                        )
                      else if (item.state == ItemState.draft)
                        OutlinedButton(
                          onPressed: acting ? null : () => onToggleLive(true),
                          child: Text(texts.putItUp),
                        ),
                      TextButton(
                        onPressed: acting ? null : onRemove,
                        child: Text(texts.removeItem),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DetailsList extends StatelessWidget {
  const _DetailsList({
    required this.details,
    required this.category,
    required this.locale,
  });

  final Map<String, String> details;
  final Category? category;
  final Locale locale;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);
    final entries = details.entries.toList();

    return Container(
      decoration: BoxDecoration(
        color: ink.card,
        border: Border.all(color: ink.line),
        borderRadius: BorderRadius.circular(Sizes.radius),
      ),
      child: Column(
        children: <Widget>[
          for (var i = 0; i < entries.length; i++) ...<Widget>[
            if (i > 0) Divider(color: ink.line, height: 1),
            Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Text(
                      _labelFor(entries[i].key),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _valueFor(entries[i].key, entries[i].value),
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _labelFor(String key) {
    final cat = category;
    if (cat != null) {
      for (final detail in cat.details) {
        if (detail.key == key) {
          return detail.names.forLocale(locale);
        }
      }
    }
    return key;
  }

  String _valueFor(String key, String raw) {
    final cat = category;
    if (cat != null) {
      for (final detail in cat.details) {
        if (detail.key == key) {
          for (final choice in detail.choices) {
            if (choice.key == raw) {
              return choice.names.forLocale(locale);
            }
          }
        }
      }
    }
    return raw;
  }
}
