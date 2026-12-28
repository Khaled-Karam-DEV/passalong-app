import 'dart:convert';
import 'dart:typed_data';

import 'problem.dart';

class Upload {
  const Upload(this.bytes);
  final Uint8List bytes;
}

/// One request to the shop.
class Call {
  const Call(
    this.method,
    this.path, {
    this.query = const {},
    this.token,
    this.key,
    this.body,
    this.upload,
  });

  factory Call.fromJson(Map<String, Object?> json) {
    final file = json['upload'] as String?;
    return Call(
      json['method']! as String,
      json['path']! as String,
      token: json['token'] as String?,
      key: json['key'] as String?,
      body: json['body'],
      upload: file == null ? null : Upload(base64Decode(file)),
    );
  }

  final String method;
  final String path;
  final Map<String, String> query;
  final String? token;
  final String? key;
  final Object? body;
  final Upload? upload;

  bool get changes => method != 'GET';

  Call withBody(Object? other) => Call(
    method,
    path,
    query: query,
    token: token,
    key: key,
    body: other,
    upload: upload,
  );

  Map<String, Object?> get fields {
    final value = body;
    if (value is Map<String, Object?>) {
      return value;
    }
    throw Problem.field('body', 'format');
  }

  /// Text that may be missing. Anything else than text is refused.
  String? text(String name) => _value<String>(name);
  int? number(String name) => _value<int>(name);

  T? _value<T>(String name) {
    final value = fields[name];
    if (value is T?) {
      return value;
    }
    throw Problem.field(name, 'format');
  }

  int amount(int highest) {
    final value = number('amount');
    if (value == null) {
      throw Problem.field('amount', 'missing');
    }
    if (value < 1 || value > highest) {
      throw Problem.field('amount', value < 1 ? 'too_small' : 'too_large');
    }
    return value;
  }

  Map<String, Object?> toJson() => {
    'method': method,
    'path': path,
    'token': ?token,
    'key': ?key,
    'body': ?body,
    if (upload case final Upload file) 'upload': base64Encode(file.bytes),
  };
}

class Answer {
  const Answer(this.status, [this.json]) : picture = null;
  const Answer.picture(this.picture) : status = 200, json = null;

  final int status;
  final Object? json;

  /// The bytes of a picture, or the name of one that comes with the app.
  final Object? picture;
}
