import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'acting.dart';
import 'deal_text.dart';
import 'format.dart';
import 'look.dart';
import 'price_form.dart';
import 'small.dart';
import 'tag.dart';

/// An offer inside a talk: a small tag, how it stands, what the reader can do.
class OfferCard extends StatefulWidget {
  const OfferCard({
    super.key,
    required this.deals,
    required this.offer,
    required this.onChanged,
  });

  final Deals deals;
  final Offer offer;
  final Future<void> Function() onChanged;

  @override
  State<OfferCard> createState() => _OfferCardState();
}

class _OfferCardState extends State<OfferCard> with Acting<OfferCard> {
  bool _saying = false;

  @override
  void onOldView() => unawaited(widget.onChanged());

  Future<void> _answer(String answer) async {
    final id = widget.offer.id;
    await act('$answer $id', (String key) async {
      await widget.deals.answerOffer(id, answer, key);
      // The buttons stay closed until the new state is on the page.
      if (mounted) {
        await widget.onChanged();
      }
    });
  }

  Future<void> _counter(int amount) async {
    final id = widget.offer.id;
    final done = await act('counter $id $amount', (String key) async {
      await widget.deals.counterOffer(id, amount, key);
      if (mounted) {
        await widget.onChanged();
      }
    });
    if (done && mounted) {
      setState(() => _saying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final offer = widget.offer;
    final rules = widget.deals.shop.rules;
    final amount = money(offer.amount, rules.currency);
    final open = offer.state == OfferState.open;

    Widget quiet(String label, VoidCallback onPressed) =>
        OutlinedButton(onPressed: busy ? null : onPressed, child: Text(label));

    return Sheet(
      padding: const EdgeInsetsDirectional.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: <Widget>[
              Text(
                offer.mine
                    ? texts.offerYours(amount)
                    : texts.offerTheirs(nameOf(offer.maker, texts), amount),
                style: theme.textTheme.bodyMedium,
              ),
              ExcludeSemantics(
                child: Opacity(
                  opacity: open ? 1 : 0.6,
                  child: Tag(text: amount),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            open
                ? texts.offerUntil(
                    formatMoment(
                      offer.expiresAt,
                      Localizations.localeOf(context),
                    ),
                  )
                : offerStateText(offer.state, texts),
            style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
          ),
          if (_saying && offer.can.contains('counter')) ...<Widget>[
            const SizedBox(height: 12),
            PriceForm(
              full: offer.item.price ?? rules.priceMax,
              rules: rules,
              busy: busy,
              onPrice: (int price) => unawaited(_counter(price)),
              onLeave: () => setState(() => _saying = false),
            ),
          ] else if (offer.can.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                if (offer.can.contains('accept'))
                  FilledButton(
                    onPressed: busy ? null : () => unawaited(_answer('accept')),
                    child: Text(texts.offerTake),
                  ),
                if (offer.can.contains('counter'))
                  quiet(
                    texts.offerAnother,
                    () => setState(() => _saying = true),
                  ),
                if (offer.can.contains('decline'))
                  quiet(
                    texts.offerNoThanks,
                    () => unawaited(_answer('decline')),
                  ),
                if (offer.can.contains('withdraw'))
                  quiet(texts.offerBack, () => unawaited(_answer('withdraw'))),
              ],
            ),
          ],
          ProblemLine(problem: problem),
        ],
      ),
    );
  }
}
