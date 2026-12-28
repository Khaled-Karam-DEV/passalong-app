import 'api.dart';
import 'photo_picker.dart';
import 'trust_models.dart';

/// Problems, reviews, reports and the end of an account.
class Trusts {
  const Trusts(this.api);

  final Api api;

  Future<Trust> ofOrder(String orderId) async =>
      _parse(await api.get('/api/orders/$orderId/trust'), Trust.fromJson);

  Future<Trust> open(
    String orderId,
    String reason,
    String words,
    String key,
  ) async => _parse(
    await api.post(
      '/api/orders/$orderId/problem',
      body: <String, Object?>{'reason': reason, 'words': words},
      idempotencyKey: key,
    ),
    Trust.fromJson,
  );

  Future<Trust> addPhoto(
    String orderId,
    PickedPhoto photo,
    String key, {
    void Function(double progress)? onProgress,
  }) async => _parse(
    await api.uploadMultipart(
      '/api/orders/$orderId/problem/photos',
      fieldName: 'photo',
      bytes: photo.bytes,
      filename: photo.filename,
      idempotencyKey: key,
      onProgress: onProgress,
    ),
    Trust.fromJson,
  );

  Future<Trust> review(
    String orderId,
    int stars,
    String words,
    String key,
  ) async => _parse(
    await api.post(
      '/api/orders/$orderId/review',
      body: <String, Object?>{'stars': stars, 'words': words},
      idempotencyKey: key,
    ),
    Trust.fromJson,
  );

  Future<ReviewList> reviewsAbout(String memberId, {String? cursor}) async =>
      _parse(
        await api.get(
          '/api/members/$memberId/reviews',
          query: <String, String>{'cursor': ?cursor},
        ),
        ReviewList.fromJson,
      );

  Future<void> report(String itemId, String reason, String words) => api.post(
    '/api/items/$itemId/reports',
    body: <String, Object?>{'reason': reason, 'words': words},
  );

  /// A wrong password answers 401 too, and that must not end the session.
  Future<void> closeAccount(String password) => api.post(
    '/api/me/close',
    body: <String, Object?>{'password': password},
    notifyUnauthorized: false,
  );

  /// These pictures are private. The request carries the session.
  String photoUrl(String photoId, int width) =>
      '${api.baseUrl}/api/trouble-photos/$photoId/$width';

  Map<String, String> get photoHeaders => <String, String>{
    if (api.token case final String token) 'Authorization': 'Bearer $token',
  };

  static T _parse<T>(Object? raw, T Function(Object?) parse) {
    try {
      return parse(raw);
    } on FormatException {
      throw ApiProblem(status: 200, code: 'unavailable');
    }
  }
}
