class UnknownEnumException extends FormatException {
  const UnknownEnumException(String value)
    : super('Unknown enum value: $value');
}

Map<String, Object?> asJsonMap(Object? value, String name) {
  if (value is! Map<String, Object?>) {
    throw FormatException('$name must be a JSON object.');
  }
  return value;
}

List<Object?> asJsonList(Object? value, String name) {
  if (value is! List<Object?>) {
    throw FormatException('$name must be a JSON list.');
  }
  return value;
}

String readString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

String? readOptionalString(Map<String, Object?> json, String key) {
  if (!json.containsKey(key) || json[key] == null) {
    return null;
  }
  final value = json[key];
  if (value is! String) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

int readInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

int? readOptionalInt(Map<String, Object?> json, String key) {
  if (!json.containsKey(key) || json[key] == null) {
    return null;
  }
  final value = json[key];
  if (value is! int) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

bool readBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

bool readOptionalBool(
  Map<String, Object?> json,
  String key, {
  bool fallback = false,
}) {
  if (!json.containsKey(key) || json[key] == null) {
    return fallback;
  }
  final value = json[key];
  if (value is! bool) {
    throw FormatException('Invalid $key.');
  }
  return value;
}

DateTime readDateTime(Map<String, Object?> json, String key) {
  final raw = readString(json, key);
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw FormatException('Invalid date in $key.');
  }
  return parsed.toUtc();
}

DateTime? readOptionalDateTime(Map<String, Object?> json, String key) {
  final raw = readOptionalString(json, key);
  if (raw == null) {
    return null;
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) {
    throw FormatException('Invalid date in $key.');
  }
  return parsed.toUtc();
}

Map<String, String> readStringMap(Map<String, Object?> json, String key) {
  final raw = asJsonMap(json[key], key);
  final result = <String, String>{};
  for (final entry in raw.entries) {
    final value = entry.value;
    if (value is! String) {
      throw FormatException('Invalid string in $key.${entry.key}.');
    }
    result[entry.key] = value;
  }
  return Map<String, String>.unmodifiable(result);
}

List<T> readLenientList<T>(
  Map<String, Object?> json,
  String key,
  T Function(Object? item) parse,
) {
  final raw = asJsonList(json[key], key);
  final result = <T>[];
  for (final entry in raw) {
    try {
      result.add(parse(entry));
    } on UnknownEnumException {
      // Skip rows whose enum value is newer than this client.
    }
  }
  return List<T>.unmodifiable(result);
}
