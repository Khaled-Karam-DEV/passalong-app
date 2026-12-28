import 'json_parse.dart';

enum Language {
  en('en'),
  ar('ar');

  const Language(this.wire);

  final String wire;

  static Language parse(String value) {
    return switch (value) {
      'en' => Language.en,
      'ar' => Language.ar,
      _ => throw UnknownEnumException(value),
    };
  }
}

enum MemberRole {
  member('member'),
  staff('staff');

  const MemberRole(this.wire);

  final String wire;

  static MemberRole parse(String value) {
    return switch (value) {
      'member' => MemberRole.member,
      'staff' => MemberRole.staff,
      _ => throw UnknownEnumException(value),
    };
  }
}

enum DemoPersonKind {
  buyer('buyer'),
  seller('seller'),
  staff('staff');

  const DemoPersonKind(this.wire);

  final String wire;

  static DemoPersonKind parse(String value) {
    return switch (value) {
      'buyer' => DemoPersonKind.buyer,
      'seller' => DemoPersonKind.seller,
      'staff' => DemoPersonKind.staff,
      _ => throw UnknownEnumException(value),
    };
  }
}

class Me {
  const Me({
    required this.id,
    required this.email,
    required this.name,
    required this.town,
    required this.language,
    required this.role,
  });

  factory Me.fromJson(Object? json) {
    final map = asJsonMap(json, 'Me');
    return Me(
      id: readString(map, 'id'),
      email: readString(map, 'email'),
      name: readString(map, 'name'),
      town: readString(map, 'town'),
      language: Language.parse(readString(map, 'language')),
      role: MemberRole.parse(readString(map, 'role')),
    );
  }

  final String id;
  final String email;
  final String name;
  final String town;
  final Language language;
  final MemberRole role;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'email': email,
    'name': name,
    'town': town,
    'language': language.wire,
    'role': role.wire,
  };

  @override
  bool operator ==(Object other) {
    return other is Me &&
        other.id == id &&
        other.email == email &&
        other.name == name &&
        other.town == town &&
        other.language == language &&
        other.role == role;
  }

  @override
  int get hashCode => Object.hash(id, email, name, town, language, role);
}

class AuthSession {
  const AuthSession({required this.member, this.token});

  factory AuthSession.fromJson(Object? json) {
    final map = asJsonMap(json, 'Session');
    return AuthSession(
      token: readOptionalString(map, 'token'),
      member: Me.fromJson(map['member']),
    );
  }

  final String? token;
  final Me member;
}

class Person {
  const Person({required this.id, required this.name, required this.town});

  factory Person.fromJson(Object? json) {
    final map = asJsonMap(json, 'Person');
    return Person(
      id: readString(map, 'id'),
      name: readString(map, 'name'),
      town: readString(map, 'town'),
    );
  }

  final String id;
  final String name;
  final String town;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'town': town,
  };

  @override
  bool operator ==(Object other) {
    return other is Person &&
        other.id == id &&
        other.name == name &&
        other.town == town;
  }

  @override
  int get hashCode => Object.hash(id, name, town);
}

class Owner {
  const Owner({required this.name, required this.town, required this.since});

  factory Owner.fromJson(Object? json) {
    final map = asJsonMap(json, 'Owner');
    return Owner(
      name: readString(map, 'name'),
      town: readString(map, 'town'),
      since: readDateTime(map, 'since'),
    );
  }

  final String name;
  final String town;
  final DateTime since;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'town': town,
    'since': since.toIso8601String(),
  };

  @override
  bool operator ==(Object other) {
    return other is Owner &&
        other.name == name &&
        other.town == town &&
        other.since == since;
  }

  @override
  int get hashCode => Object.hash(name, town, since);
}

class Profile {
  const Profile({
    required this.id,
    required this.name,
    required this.town,
    required this.since,
    required this.sold,
  });

  factory Profile.fromJson(Object? json) {
    final map = asJsonMap(json, 'Profile');
    return Profile(
      id: readString(map, 'id'),
      name: readString(map, 'name'),
      town: readString(map, 'town'),
      since: readDateTime(map, 'since'),
      sold: readInt(map, 'sold'),
    );
  }

  final String id;
  final String name;
  final String town;
  final DateTime since;
  final int sold;
}

class DemoPerson {
  const DemoPerson({
    required this.person,
    required this.name,
    required this.town,
  });

  factory DemoPerson.fromJson(Object? json) {
    final map = asJsonMap(json, 'DemoPerson');
    return DemoPerson(
      person: DemoPersonKind.parse(readString(map, 'person')),
      name: readString(map, 'name'),
      town: readString(map, 'town'),
    );
  }

  final DemoPersonKind person;
  final String name;
  final String town;
}

class DemoPeople {
  const DemoPeople({required this.people});

  factory DemoPeople.fromJson(Object? json) {
    final map = asJsonMap(json, 'DemoPeople');
    return DemoPeople(
      people: readLenientList(map, 'people', DemoPerson.fromJson),
    );
  }

  final List<DemoPerson> people;
}
