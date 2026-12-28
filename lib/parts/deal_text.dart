import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../l10n/made/texts.dart';
import 'format.dart';

/// Only shown before the order begins. The order itself has the exact sum.
int feeFor(int price, Rules rules) =>
    (price * rules.feePercent + 50) ~/ 100 + rules.feeFixed;

int lowestOffer(int price, Rules rules) =>
    (price * rules.offerLowestPercent + 99) ~/ 100;

String nameOf(Person? person, Texts texts) {
  final name = person?.name.trim() ?? '';
  return name.isEmpty ? texts.formerMember : name;
}

/// The one sentence on top of an order: where it is, and whose turn it is.
String orderSentence(Order order, String currency, Texts texts, Locale locale) {
  final other = nameOf(order.other, texts);
  String when(DateTime? at) => formatMoment(at ?? order.payBy, locale);
  return switch (order.state) {
    OrderState.toPay =>
      order.buying
          ? texts.orderNowToPayBuying(when(order.payBy))
          : texts.orderNowToPaySelling(other),
    OrderState.held when order.handedOver =>
      order.buying
          ? texts.orderNowMeetBuying(other)
          : texts.orderNowMeetSelling(other, when(order.sendBy)),
    OrderState.held =>
      order.buying
          ? texts.orderNowHeldBuying(other)
          : texts.orderNowHeldSelling(other, when(order.sendBy)),
    OrderState.sent when order.handedOver =>
      order.buying ? texts.orderNowMetBuying : texts.orderNowMetSelling(other),
    OrderState.sent =>
      order.buying
          ? texts.orderNowSentBuying
          : texts.orderNowSentSelling(other),
    OrderState.problem =>
      order.buying ? texts.orderNowProblemBuying : texts.orderNowProblemSelling,
    OrderState.done =>
      order.buying
          ? texts.orderNowDoneBuying(other)
          : texts.orderNowDoneSelling(
              money(order.price + order.postage - order.refunded, currency),
            ),
    OrderState.refunded =>
      order.buying
          ? texts.orderNowRefundedBuying
          : texts.orderNowRefundedSelling(other),
    OrderState.cancelled =>
      order.paidAt == null
          ? texts.orderNowCancelled
          : order.buying
          ? texts.orderNowCancelledPaidBuying
          : texts.orderNowCancelledPaidSelling(other),
  };
}

String orderStateText(Order order, Texts texts) => switch (order.state) {
  OrderState.toPay => texts.orderStateToPay,
  OrderState.held => texts.orderStateHeld,
  OrderState.sent when order.handedOver => texts.orderStepHandedOver,
  OrderState.sent => texts.orderStateSent,
  OrderState.problem => texts.orderStateProblem,
  OrderState.done => texts.orderStateDone,
  OrderState.cancelled => texts.orderStateCancelled,
  OrderState.refunded => texts.orderStateRefunded,
};

String offerStateText(OfferState state, Texts texts) => switch (state) {
  OfferState.open => texts.offerStateOpen,
  OfferState.accepted => texts.offerStateAccepted,
  OfferState.declined => texts.offerStateDeclined,
  OfferState.withdrawn => texts.offerStateWithdrawn,
  OfferState.countered => texts.offerStateCountered,
  OfferState.expired => texts.offerStateExpired,
  OfferState.lapsed => texts.offerStateLapsed,
};

/// A kind that a newer server sends and we do not know has no line.
String? orderLine(String? kind, Texts texts) => switch (kind) {
  'began' => texts.talkLineBegan,
  'paid' => texts.talkLinePaid,
  'sent' => texts.talkLineSent,
  'done' => texts.talkLineDone,
  'problem' => texts.talkLineProblem,
  'settled_problem' => texts.talkLineSettled,
  'cancelled' => texts.talkLineCancelled,
  'refunded' => texts.talkLineRefunded,
  _ => null,
};

String? orderEventText(String kind, Order order, Texts texts) => switch (kind) {
  'began' => texts.orderEventBegan,
  'paid' => texts.orderEventPaid,
  'card_refused' => texts.orderEventCardRefused,
  'sent' when order.handedOver => texts.orderStepHandedOver,
  'sent' => texts.orderEventSent,
  'done' => texts.orderEventDone,
  'problem' => texts.orderEventProblem,
  'settled_problem' => texts.orderEventSettledProblem,
  'cancelled' => texts.orderEventCancelled,
  'refunded' => texts.orderEventRefunded,
  _ => null,
};

String newsText(News news, String currency, Texts texts) {
  final name = nameOf(news.person, texts);
  final item = news.item.title;
  final amount = money(news.amount ?? 0, currency);
  return switch (news.kind) {
    NewsKind.offerMade => texts.newsOfferMade(name, amount, item),
    NewsKind.offerAccepted => texts.newsOfferAccepted(name, amount, item),
    NewsKind.offerDeclined => texts.newsOfferDeclined(name, item),
    NewsKind.offerCountered => texts.newsOfferCountered(name, amount, item),
    NewsKind.orderBegan => texts.newsOrderBegan(name, item),
    NewsKind.orderPaid => texts.newsOrderPaid(item),
    NewsKind.orderSent => texts.newsOrderSent(item),
    NewsKind.orderDone => texts.newsOrderDone(item),
    NewsKind.orderCancelled => texts.newsOrderCancelled(item),
    NewsKind.orderProblem => texts.newsOrderProblem(item),
    NewsKind.orderRefunded => texts.newsOrderRefunded(item),
    NewsKind.reviewWritten => texts.newsReviewWritten(name, item),
    NewsKind.itemHidden => texts.newsItemHidden(item),
    NewsKind.priceDown => texts.newsPriceDown(
      item,
      money(news.amount ?? 0, currency),
    ),
  };
}

/// The last thing that was said, as one line under the item.
String lastLine(Talk talk, Texts texts) {
  final last = talk.last;
  return switch (last?.kind) {
    null => '',
    MessageKind.text => last!.mine ? texts.talkYouWrote(last.body) : last.body,
    MessageKind.offer => texts.talkLastOffer,
    MessageKind.order => texts.talkLastOrder,
  };
}
