import 'json_parse.dart';

class Health {
  const Health({required this.status});

  factory Health.fromJson(Object? json) {
    final map = asJsonMap(json, 'Health');
    final status = readString(map, 'status');
    if (status != 'here') {
      throw const FormatException('Health status must be here.');
    }
    return Health(status: status);
  }

  final String status;

  bool get isHere => status == 'here';

  @override
  bool operator ==(Object other) => other is Health && other.status == status;

  @override
  int get hashCode => status.hashCode;
}

class Rules {
  const Rules({
    required this.currency,
    required this.demo,
    required this.priceMin,
    required this.priceMax,
    required this.offerLowestPercent,
    required this.feePercent,
    required this.feeFixed,
    required this.photosMax,
    required this.photoBytesMax,
    required this.titleMax,
    required this.descriptionMax,
    required this.messageMax,
  });

  factory Rules.fromJson(Object? json) {
    final map = asJsonMap(json, 'Rules');
    final currency = readString(map, 'currency');
    if (!_currencyPattern.hasMatch(currency)) {
      throw const FormatException('Invalid currency.');
    }
    return Rules(
      currency: currency,
      demo: readBool(map, 'demo'),
      priceMin: readInt(map, 'priceMin'),
      priceMax: readInt(map, 'priceMax'),
      offerLowestPercent: readInt(map, 'offerLowestPercent'),
      feePercent: readInt(map, 'feePercent'),
      feeFixed: readInt(map, 'feeFixed'),
      photosMax: readInt(map, 'photosMax'),
      photoBytesMax: readInt(map, 'photoBytesMax'),
      titleMax: readInt(map, 'titleMax'),
      descriptionMax: readInt(map, 'descriptionMax'),
      messageMax: readInt(map, 'messageMax'),
    );
  }

  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');

  static const Rules fallback = Rules(
    currency: 'USD',
    demo: false,
    priceMin: 100,
    priceMax: 5000000,
    offerLowestPercent: 60,
    feePercent: 5,
    feeFixed: 50,
    photosMax: 8,
    photoBytesMax: 5242880,
    titleMax: 80,
    descriptionMax: 2000,
    messageMax: 1000,
  );

  final String currency;
  final bool demo;
  final int priceMin;
  final int priceMax;
  final int offerLowestPercent;
  final int feePercent;
  final int feeFixed;
  final int photosMax;
  final int photoBytesMax;
  final int titleMax;
  final int descriptionMax;
  final int messageMax;

  @override
  bool operator ==(Object other) {
    return other is Rules &&
        other.currency == currency &&
        other.demo == demo &&
        other.priceMin == priceMin &&
        other.priceMax == priceMax &&
        other.offerLowestPercent == offerLowestPercent &&
        other.feePercent == feePercent &&
        other.feeFixed == feeFixed &&
        other.photosMax == photosMax &&
        other.photoBytesMax == photoBytesMax &&
        other.titleMax == titleMax &&
        other.descriptionMax == descriptionMax &&
        other.messageMax == messageMax;
  }

  @override
  int get hashCode => Object.hash(
    currency,
    demo,
    priceMin,
    priceMax,
    offerLowestPercent,
    feePercent,
    feeFixed,
    photosMax,
    photoBytesMax,
    titleMax,
    descriptionMax,
    messageMax,
  );
}
