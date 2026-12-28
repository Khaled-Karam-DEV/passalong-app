import '../data/api.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';

String problemText(ApiProblem problem, Texts texts) {
  return switch (problem.code) {
    'unavailable' => texts.problemUnavailable,
    'wrong_password' => texts.problemWrongPassword,
    'too_many' => texts.problemTooMany(problem.retryAfter ?? 60),
    'not_signed_in' => texts.problemNotSignedIn,
    'not_allowed' => texts.problemNotAllowed,
    'not_found' => texts.problemNotFound,
    'item_gone' => texts.itemGone,
    'wrong_state' => texts.problemWrongState,
    'version_old' => texts.versionOldNotice,
    'photo_bad' => texts.problemPhotoBad,
    'photo_denied' => texts.problemPhotoDenied,
    'photo_too_large' => texts.problemPhotoTooLarge,
    'offer_too_low' => texts.problemOfferTooLow,
    'card_refused' => texts.problemCardRefused,
    'too_little_money' => texts.problemTooLittleMoney,
    'own_item' => texts.problemOwnItem,
    'open_orders' => texts.problemOpenOrders,
    'money_left' => texts.problemMoneyLeft,
    'invalid' => texts.problemInvalid,
    _ => texts.problemGeneric,
  };
}

String? fieldErrorText(String? code, Texts texts) {
  if (code == null || code.isEmpty) {
    return null;
  }
  return switch (code) {
    'missing' => texts.errMissing,
    'too_long' => texts.errTooLong,
    'too_short' => texts.errTooShort,
    'too_small' => texts.errTooSmall,
    'too_large' => texts.errTooLarge,
    'format' => texts.errFormat,
    'taken' => texts.errTaken,
    'unknown' => texts.errUnknown,
    _ => texts.errFormat,
  };
}

String conditionLabel(ItemCondition condition, Texts texts) {
  return switch (condition) {
    ItemCondition.brandNew => texts.conditionNew,
    ItemCondition.likeNew => texts.conditionLikeNew,
    ItemCondition.good => texts.conditionGood,
    ItemCondition.worn => texts.conditionWorn,
    ItemCondition.forParts => texts.conditionForParts,
  };
}

String stateLabel(ItemState state, Texts texts) {
  return switch (state) {
    ItemState.live => texts.stateLive,
    ItemState.draft => texts.stateDraft,
    ItemState.reserved => texts.stateReserved,
    ItemState.sold => texts.stateSold,
    ItemState.removed => texts.stateRemoved,
    ItemState.hidden => texts.stateHidden,
  };
}
