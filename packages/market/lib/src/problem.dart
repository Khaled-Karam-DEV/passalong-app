/// A request that is refused. The code and the status are those of the contract.
class Problem implements Exception {
  Problem(this.code, {this.fields, this.retryAfter, this.kept = false})
    : status = _status[code]!;

  Problem.invalid(Map<String, String> fields) : this('invalid', fields: fields);

  Problem.field(String name, String reason) : this.invalid({name: reason});

  Problem.tooMany(int seconds)
    : this('too_many', retryAfter: seconds < 1 ? 1 : seconds);

  static const Map<String, int> _status = {
    'item_gone': 409,
    'wrong_state': 409,
    'offer_too_low': 422,
    'card_refused': 402,
    'too_little_money': 409,
    'wrong_password': 401,
    'own_item': 409,
    'open_orders': 409,
    'money_left': 409,
    'key_reused': 422,
    'version_old': 409,
    'not_signed_in': 401,
    'not_allowed': 403,
    'not_found': 404,
    'too_many': 429,
    'photo_bad': 422,
    'invalid': 400,
    'internal': 500,
  };

  final String code;
  final int status;
  final Map<String, String>? fields;
  final int? retryAfter;

  /// The answer belongs to the key of the request, like a success does. A card
  /// that was refused stays refused when the same request comes again.
  final bool kept;

  Map<String, Object?> toJson() => {
    'status': status,
    'code': code,
    'fields': ?fields,
    'retryAfter': ?retryAfter,
  };

  @override
  String toString() => 'Problem($status $code $fields)';
}
