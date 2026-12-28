import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../data/photo_picker.dart';
import '../data/trusts.dart';
import '../l10n/made/texts.dart';
import '../pages/reason_page.dart';
import 'acting.dart';
import 'deal_text.dart';
import 'format.dart';
import 'look.dart';
import 'own_direction.dart';
import 'small.dart';
import 'stars.dart';
import 'trouble_photos.dart';

/// On the page of an order: what went wrong, and what the two say about each
/// other.
class OrderTrust extends StatefulWidget {
  const OrderTrust({
    super.key,
    required this.deals,
    required this.order,
    required this.trust,
    required this.photoPicker,
    required this.onChanged,
  });

  final Deals deals;
  final Order order;
  final Trust trust;
  final PhotoPicker photoPicker;

  /// Loads the order and all of this again.
  final Future<void> Function() onChanged;

  @override
  State<OrderTrust> createState() => _OrderTrustState();
}

class _OrderTrustState extends State<OrderTrust> with Acting<OrderTrust> {
  final TextEditingController _words = TextEditingController();
  int _stars = 0;

  Trusts get _trusts => Trusts(widget.deals.api);

  @override
  void onOldView() => unawaited(widget.onChanged());

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final texts = Texts.of(context);
    final sent = await openPage<bool>(
      context,
      ReasonPage(
        title: texts.troubleStart,
        help: texts.troubleStartHelp,
        question: texts.troubleQuestion,
        reasons: <String, String>{
          for (final reason in troubleReasons)
            reason: troubleReasonText(reason, texts),
        },
        wordsLabel: texts.troubleWords,
        wordsNeeded: true,
        onSend: (String reason, String words, String key) =>
            _trusts.open(widget.order.id, reason, words, key),
      ),
    );
    if (sent == true && mounted) await widget.onChanged();
  }

  Future<void> _review() async {
    final words = _words.text.trim();
    await act('review $_stars $words', (String key) async {
      await _trusts.review(widget.order.id, _stars, words, key);
      // The form stays closed until the review stands in its place.
      if (mounted) await widget.onChanged();
    });
  }

  @override
  Widget build(BuildContext context) {
    final trouble = widget.trust.trouble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (trouble != null)
          ..._buildTrouble(context, trouble)
        else if (widget.order.can.contains('problem'))
          Padding(
            padding: const EdgeInsetsDirectional.only(top: 8),
            child: OutlinedButton(
              onPressed: () => unawaited(_open()),
              child: Text(Texts.of(context).troubleStart),
            ),
          ),
        ..._buildReviews(context),
        ProblemLine(problem: problem),
      ],
    );
  }

  List<Widget> _buildTrouble(BuildContext context, Trouble trouble) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: ink.ink2);
    final currency = widget.deals.shop.rules.currency;
    final ended = switch (trouble.decision) {
      'pay' => texts.decidedPay,
      'part' => texts.decidedPart(money(trouble.refund, currency)),
      'all' => texts.decidedAll,
      _ => trouble.state == 'withdrawn' ? texts.troubleWithdrawn : null,
    };
    return <Widget>[
      const SizedBox(height: 8),
      Text(texts.troubleHeading, style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      Text(
        troubleReasonText(trouble.reason, texts),
        style: theme.textTheme.bodyLarge,
      ),
      if (trouble.words.isNotEmpty)
        Text(own(trouble.words), style: theme.textTheme.bodyLarge),
      Text(
        formatMoment(trouble.at, Localizations.localeOf(context)),
        style: quiet,
      ),
      TroublePhotos(
        orderId: widget.order.id,
        trouble: trouble,
        trusts: _trusts,
        photoPicker: widget.photoPicker,
        maxBytes: widget.deals.shop.rules.photoBytesMax,
        busy: busy,
        onChanged: widget.onChanged,
      ),
      if (ended != null) ...<Widget>[
        const SizedBox(height: 12),
        Text(ended, style: theme.textTheme.titleSmall),
      ],
      if (trouble.note.isNotEmpty)
        Text(own(trouble.note), style: theme.textTheme.bodyLarge),
    ];
  }

  List<Widget> _buildReviews(BuildContext context) {
    final trust = widget.trust;
    final mine = trust.mine;
    final theirs = trust.theirs;
    if (mine == null && theirs == null && !trust.canReview) {
      return const <Widget>[];
    }
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: Look.of(context).ink.ink2,
    );
    final name = nameOf(widget.order.other, texts);
    final until = trust.reviewUntil;
    final when = until == null
        ? ''
        : formatMoment(until, Localizations.localeOf(context));
    return <Widget>[
      const SizedBox(height: 24),
      Text(texts.reviewHeading(name), style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      if (trust.canReview) ...<Widget>[
        StarInput(
          stars: _stars,
          onStars: (int stars) => setState(() => _stars = stars),
        ),
        const SizedBox(height: 8),
        OwnDirection(
          controller: _words,
          builder: (direction, align) => TextField(
            controller: _words,
            scrollPadding: aboveKeyboard,
            textDirection: direction,
            textAlign: align,
            minLines: 2,
            maxLines: 6,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: texts.reviewWords,
              helperText: texts.reviewBlind(name, when),
              helperMaxLines: 6,
              counterText: '',
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy || _stars == 0 ? null : () => unawaited(_review()),
          child: Text(texts.reviewSend),
        ),
      ],
      if (mine != null) ..._said(context, texts.reviewMine, mine),
      if (mine != null && theirs == null && until != null)
        Text(texts.reviewWaiting(name, when), style: quiet),
      if (theirs != null) ...<Widget>[
        const SizedBox(height: 12),
        ..._said(context, texts.reviewTheirs(name), theirs),
      ],
    ];
  }

  List<Widget> _said(BuildContext context, String label, Review review) {
    final theme = Theme.of(context);
    return <Widget>[
      Wrap(
        spacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          Text(label, style: theme.textTheme.bodyMedium),
          Stars(stars: review.stars),
        ],
      ),
      if (review.words.isNotEmpty)
        Text(own(review.words), style: theme.textTheme.bodyLarge),
    ];
  }
}

const List<String> troubleReasons = <String>[
  'not_received',
  'not_as_described',
  'damaged',
  'fake',
];

String troubleReasonText(String reason, Texts texts) => switch (reason) {
  'not_received' => texts.troubleNotReceived,
  'not_as_described' => texts.troubleNotAsDescribed,
  'damaged' => texts.troubleDamaged,
  'fake' => texts.reasonFake,
  _ => texts.troubleStart,
};
