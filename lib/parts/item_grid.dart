import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'item_photo.dart';
import 'look.dart';
import 'stamp.dart';
import 'tag.dart';
import 'tokens.dart';

export 'status_rows.dart' show OfflineBar, RetryRow;

class HeroItemCard extends StatelessWidget {
  const HeroItemCard({
    super.key,
    required this.item,
    required this.shop,
    required this.onTap,
  });

  final ItemCard item;
  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);
    final priceText = money(item.price, shop.rules.currency);
    final ratio = (item.photo?.aspectRatio ?? 1.25).clamp(0.85, 1.5);

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Sizes.radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: ink.line),
                borderRadius: BorderRadius.circular(Sizes.radius),
              ),
              clipBehavior: Clip.antiAlias,
              child: AspectRatio(
                aspectRatio: ratio,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ItemPhoto(shop: shop, photo: item.photo, width: 800),
                    PositionedDirectional(
                      start: 8,
                      end: 8,
                      bottom: 10,
                      child: Align(
                        alignment: AlignmentDirectional.bottomEnd,
                        child: Tag(text: priceText, size: TagSize.small),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            if (item.town.isNotEmpty) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                item.town,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ItemCardTile extends StatelessWidget {
  const ItemCardTile({
    super.key,
    required this.item,
    required this.shop,
    required this.onTap,
  });

  final ItemCard item;
  final Shop shop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);
    final priceText = money(item.price, shop.rules.currency);
    final ratio = item.photo?.aspectRatio ?? 1.0;

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Sizes.radius),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: ink.line),
                borderRadius: BorderRadius.circular(Sizes.radius),
              ),
              clipBehavior: Clip.antiAlias,
              child: AspectRatio(
                aspectRatio: ratio,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    ItemPhoto(shop: shop, photo: item.photo, width: 320),
                    if (item.state == ItemState.sold)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: WordStamp(
                            text: Texts.of(context).stateSold,
                            isSold: true,
                          ),
                        ),
                      ),
                    PositionedDirectional(
                      start: 6,
                      end: 6,
                      bottom: 8,
                      child: Align(
                        alignment: AlignmentDirectional.bottomEnd,
                        child: Tag(text: priceText, size: TagSize.small),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            if (item.town.isNotEmpty) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                item.town,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ItemGrid extends StatelessWidget {
  const ItemGrid({
    super.key,
    required this.items,
    required this.shop,
    required this.onOpen,
  });

  final List<ItemCard> items;
  final Shop shop;
  final void Function(ItemCard item) onOpen;

  @override
  Widget build(BuildContext context) {
    final startColumn = <ItemCard>[];
    final endColumn = <ItemCard>[];
    var startHeight = 0.0;
    var endHeight = 0.0;

    for (final item in items) {
      final ratio = item.photo?.aspectRatio ?? 1.0;
      final weight = (1 / ratio) + 0.35;
      if (startHeight <= endHeight) {
        startColumn.add(item);
        startHeight += weight;
      } else {
        endColumn.add(item);
        endHeight += weight;
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(child: _column(startColumn)),
        const SizedBox(width: 12),
        Expanded(child: _column(endColumn)),
      ],
    );
  }

  Widget _column(List<ItemCard> columnItems) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var i = 0; i < columnItems.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 16),
          ItemCardTile(
            item: columnItems[i],
            shop: shop,
            onTap: () => onOpen(columnItems[i]),
          ),
        ],
      ],
    );
  }
}
