import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../data/talk_controller.dart';
import '../data/waiting_message.dart';
import '../l10n/made/texts.dart';
import 'deal_text.dart';
import 'format.dart';
import 'look.dart';
import 'offer_card.dart';
import 'tokens.dart';

/// What was said, the newest at the bottom. New lines keep the place of
/// somebody who reads older ones.
class TalkLines extends StatelessWidget {
  const TalkLines({
    super.key,
    required this.deals,
    required this.controller,
    required this.onOrder,
  });

  final Deals deals;
  final TalkController controller;
  final void Function(String orderId) onOrder;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final messages = controller.messages;
    final waiting = controller.waiting;
    if (messages.isEmpty && waiting.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(24),
          child: SingleChildScrollView(
            child: Text(
              texts.talkEmpty,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Look.of(context).ink.ink2,
              ),
            ),
          ),
        ),
      );
    }

    final count = messages.length + waiting.length;
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsetsDirectional.all(16),
      itemCount: count + (controller.hasOlder ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index == count) {
          return Center(
            child: TextButton(
              onPressed: controller.loadingOlder
                  ? null
                  : () => unawaited(controller.older()),
              child: Text(
                controller.loadingOlder ? texts.loading : texts.talkOlder,
              ),
            ),
          );
        }
        final at = count - 1 - index;
        return Padding(
          padding: const EdgeInsetsDirectional.only(bottom: 8),
          child: at < messages.length
              ? _line(context, messages[at])
              : _WaitingLine(
                  key: ValueKey<String>(waiting[at - messages.length].clientId),
                  deals: deals,
                  one: waiting[at - messages.length],
                ),
        );
      },
    );
  }

  Widget _line(BuildContext context, Message message) {
    final offer = message.offer;
    if (offer != null) {
      return _Side(
        key: ValueKey<String>(message.id),
        mine: offer.mine,
        child: OfferCard(
          deals: deals,
          offer: offer,
          onChanged: () => unawaited(controller.reload()),
        ),
      );
    }
    if (message.kind == MessageKind.offer) {
      return const SizedBox.shrink();
    }
    if (message.kind == MessageKind.order) {
      final text = orderLine(message.orderKind, Texts.of(context));
      final orderId = message.orderId;
      return text == null || orderId == null
          ? const SizedBox.shrink()
          : Center(
              child: TextButton(
                onPressed: () => onOrder(orderId),
                child: Text(text, textAlign: TextAlign.center),
              ),
            );
    }
    return _Bubble(
      mine: message.mine,
      body: message.body,
      under: formatMoment(message.at, Localizations.localeOf(context)),
    );
  }
}

class _Side extends StatelessWidget {
  const _Side({super.key, required this.mine, required this.child});

  final bool mine;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.84,
        ),
        child: child,
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.mine, required this.body, required this.under});

  final bool mine;
  final String body;
  final String under;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    return _Side(
      mine: mine,
      child: Container(
        padding: const EdgeInsetsDirectional.symmetric(
          horizontal: 12,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: mine ? ink.raised : ink.card,
          border: Border.all(color: ink.line),
          borderRadius: BorderRadius.circular(Sizes.radius),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(own(body), style: theme.textTheme.bodyLarge),
            const SizedBox(height: 2),
            Text(
              under,
              style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitingLine extends StatelessWidget {
  const _WaitingLine({super.key, required this.deals, required this.one});

  final Deals deals;
  final WaitingMessage one;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final refused = one.state == WaitingState.refused;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        _Bubble(
          mine: true,
          body: one.body,
          under: switch (one.state) {
            WaitingState.sending => texts.talkSending,
            WaitingState.waits => texts.talkWaits,
            WaitingState.refused => texts.talkNotSent,
          },
        ),
        if (one.state != WaitingState.sending)
          Wrap(
            alignment: WrapAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => deals.outbox.tryAgain(one.clientId),
                child: Text(texts.tryAgain),
              ),
              if (refused)
                TextButton(
                  onPressed: () => deals.outbox.letGo(one.clientId),
                  child: Text(texts.talkLetGo),
                ),
            ],
          ),
      ],
    );
  }
}
