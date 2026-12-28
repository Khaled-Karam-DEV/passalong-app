import 'package:flutter/material.dart' hide Ink;

import '../data/models.dart';
import '../data/shop.dart';
import '../l10n/made/texts.dart';
import 'format.dart';
import 'item_photo.dart';
import 'look.dart';
import 'problems.dart';
import 'tokens.dart';

class MyItemRow extends StatelessWidget {
  const MyItemRow({
    super.key,
    required this.item,
    required this.shop,
    required this.locale,
    required this.onTap,
  });

  final Item item;
  final Shop shop;
  final Locale locale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final theme = Theme.of(context);
    final title = item.title.isEmpty
        ? stateLabel(item.state, texts)
        : item.title;
    final price = item.price == null
        ? texts.noPriceYet
        : money(item.price!, shop.rules.currency);

    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Sizes.radius),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsetsDirectional.all(8),
          decoration: BoxDecoration(
            color: ink.card,
            border: Border.all(color: ink.line),
            borderRadius: BorderRadius.circular(Sizes.radius),
          ),
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(Sizes.radius),
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: ItemPhoto(
                    shop: shop,
                    photo: item.photos.isEmpty ? null : item.photos.first,
                    width: 320,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(price, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
