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

class ItemGallery extends StatefulWidget {
  const ItemGallery({super.key, required this.item, required this.shop});

  final Item item;
  final Shop shop;

  @override
  State<ItemGallery> createState() => _ItemGalleryState();
}

class _ItemGalleryState extends State<ItemGallery> {
  final PageController _pages = PageController();
  int _current = 0;

  @override
  void didUpdateWidget(covariant ItemGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    final count = widget.item.photos.length;
    if (count == 0) {
      _current = 0;
    } else if (_current >= count) {
      _current = count - 1;
      if (_pages.hasClients) {
        _pages.jumpToPage(_current);
      }
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;
    final photos = widget.item.photos;
    final priceText = widget.item.price == null
        ? texts.noPriceYet
        : money(widget.item.price!, widget.shop.rules.currency);
    final isReserved = widget.item.state == ItemState.reserved;
    final isSold = widget.item.state == ItemState.sold;
    final ratio = photos.isEmpty
        ? 4 / 3
        : photos.first.aspectRatio.clamp(0.85, 1.5);
    final shownIndex = photos.isEmpty
        ? 0
        : _current.clamp(0, photos.length - 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Stack(
          clipBehavior: Clip.none,
          children: <Widget>[
            Container(
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: ink.line)),
                color: ink.raised,
              ),
              child: AspectRatio(
                aspectRatio: ratio,
                child: photos.isEmpty
                    ? Center(
                        child: Icon(
                          Icons.photo_outlined,
                          size: 40,
                          color: ink.ink2,
                        ),
                      )
                    : PageView.builder(
                        controller: _pages,
                        itemCount: photos.length,
                        onPageChanged: (int index) =>
                            setState(() => _current = index),
                        itemBuilder: (BuildContext context, int index) {
                          final label = widget.item.title.trim().isEmpty
                              ? texts.photoCounter(index + 1, photos.length)
                              : texts.itemPhotoLabel(
                                  widget.item.title,
                                  index + 1,
                                  photos.length,
                                );
                          return ItemPhoto(
                            shop: widget.shop,
                            photo: photos[index],
                            width: 1600,
                            semanticLabel: label,
                          );
                        },
                      ),
              ),
            ),
            if (isReserved || isSold)
              Positioned.fill(
                child: Center(
                  child: WordStamp(
                    text: isSold ? texts.stateSold : texts.stateReserved,
                    isSold: isSold,
                  ),
                ),
              ),
            if (photos.isNotEmpty)
              PositionedDirectional(
                start: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: ink.card,
                    border: Border.all(color: ink.line),
                    borderRadius: BorderRadius.circular(Sizes.radius),
                  ),
                  child: Text(
                    texts.photoCounter(shownIndex + 1, photos.length),
                    style: Theme.of(
                      context,
                    ).textTheme.labelMedium?.copyWith(color: ink.ink),
                  ),
                ),
              ),
          ],
        ),
        Transform.translate(
          offset: const Offset(0, -14),
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 16),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Tag(
                text: priceText,
                size: TagSize.large,
                owners: widget.item.owners,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
