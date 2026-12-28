import 'problem.dart';

/// One move of money. The lines of a transfer always add up to zero.
class Transfer {
  Transfer(this.kind, this.at, this.orderId, Map<String, int> lines)
    : lines = Map.unmodifiable(lines) {
    if (lines.values.fold(0, (sum, amount) => sum + amount) != 0) {
      throw StateError('A transfer does not add up: $lines');
    }
  }

  final String kind;
  final DateTime at;
  final String? orderId;
  final Map<String, int> lines;
}

/// The books. Every cent is somewhere: outside, held for an order, in a wallet
/// or with the fees. A line is never changed, only new ones are added.
class Ledger {
  static const String outside = 'outside';
  static const String fees = 'fees';
  static String hold(String orderId) => 'hold:$orderId';
  static String wallet(String memberId) => 'wallet:$memberId';

  final List<Transfer> _transfers = [];
  final Map<String, int> _balances = {};

  List<Transfer> get transfers => List.unmodifiable(_transfers);
  Map<String, int> get balances => Map.unmodifiable(_balances);
  int balance(String account) => _balances[account] ?? 0;

  void pay(String orderId, int total, DateTime at) {
    _positive(total);
    _write('pay', at, orderId, {outside: -total, hold(orderId): total});
  }

  void settle(
    String orderId,
    String sellerId,
    DateTime at, {
    required int toSeller,
    required int fee,
    required int refund,
  }) {
    if (toSeller < 0 || fee < 0 || refund < 0) {
      throw StateError('A settlement cannot be below zero');
    }
    final total = toSeller + fee + refund;
    _isHeld(orderId, total);
    _write('settle', at, orderId, {
      hold(orderId): -total,
      if (toSeller > 0) wallet(sellerId): toSeller,
      if (fee > 0) fees: fee,
      if (refund > 0) outside: refund,
    });
  }

  void refund(String orderId, int total, DateTime at) {
    _isHeld(orderId, total);
    _write('refund', at, orderId, {hold(orderId): -total, outside: total});
  }

  void payOut(String memberId, int amount, DateTime at) {
    _positive(amount);
    if (balance(wallet(memberId)) < amount) {
      throw Problem('too_little_money');
    }
    _write('payout', at, null, {wallet(memberId): -amount, outside: amount});
  }

  void _positive(int amount) {
    if (amount <= 0) {
      throw StateError('An amount must be above zero');
    }
  }

  void _isHeld(String orderId, int total) {
    _positive(total);
    final held = balance(hold(orderId));
    if (held != total) {
      throw StateError('Order $orderId holds $held, not $total');
    }
  }

  void _write(String kind, DateTime at, String? orderId, Map<String, int> of) {
    final transfer = Transfer(kind, at, orderId, of);
    _transfers.add(transfer);
    for (final MapEntry(key: account, value: amount) in of.entries) {
      _balances[account] = balance(account) + amount;
    }
  }
}
