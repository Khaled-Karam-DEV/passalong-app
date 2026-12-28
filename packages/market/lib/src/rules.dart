/// The numbers of the shop. Money is in cents.
class Rules {
  const Rules();

  int get priceMin => 100;
  int get priceMax => 5000000;
  int get postageMax => 100000;
  int get offerLowestPercent => 50;
  int get feePercent => 5;
  int get feeFixed => 70;
  int get photosMax => 8;
  int get photoBytesMax => 10 * 1024 * 1024;
  int get titleMax => 80;
  int get descriptionMax => 2000;
  int get messageMax => 1000;

  Duration get buyNowPayWindow => const Duration(minutes: 30);
  Duration get offerPayWindow => const Duration(hours: 24);
  Duration get sendWindow => const Duration(days: 5);
  Duration get settleWindow => const Duration(days: 7);
  Duration get offerLives => const Duration(hours: 48);
  Duration get reviewWindow => const Duration(days: 14);

  int feeFor(int price) => (price * feePercent + 50) ~/ 100 + feeFixed;

  int lowestOffer(int price) => (price * offerLowestPercent + 99) ~/ 100;

  Map<String, Object?> toJson() => {
    'currency': 'USD',
    'demo': true,
    'priceMin': priceMin,
    'priceMax': priceMax,
    'offerLowestPercent': offerLowestPercent,
    'feePercent': feePercent,
    'feeFixed': feeFixed,
    'photosMax': photosMax,
    'photoBytesMax': photoBytesMax,
    'titleMax': titleMax,
    'descriptionMax': descriptionMax,
    'messageMax': messageMax,
  };
}
