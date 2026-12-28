import 'json_parse.dart';

enum WaitingState {
  /// On its way right now.
  sending,

  /// No signal. It goes by itself as soon as there is one.
  waits,

  /// The server said no. The writer decides.
  refused,
}

/// Something the reader wrote that the server has not confirmed. The same
/// [clientId] twice is one message there, so trying again is always safe.
class WaitingMessage {
  const WaitingMessage({
    required this.clientId,
    required this.talkId,
    required this.body,
    required this.state,
  });

  factory WaitingMessage.fromJson(Object? json) {
    final map = asJsonMap(json, 'WaitingMessage');
    return WaitingMessage(
      clientId: readString(map, 'clientId'),
      talkId: readString(map, 'talkId'),
      body: readString(map, 'body'),
      state: readBool(map, 'refused')
          ? WaitingState.refused
          : WaitingState.waits,
    );
  }

  final String clientId;
  final String talkId;
  final String body;
  final WaitingState state;

  WaitingMessage withState(WaitingState next) => WaitingMessage(
    clientId: clientId,
    talkId: talkId,
    body: body,
    state: next,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'clientId': clientId,
    'talkId': talkId,
    'body': body,
    'refused': state == WaitingState.refused,
  };
}
