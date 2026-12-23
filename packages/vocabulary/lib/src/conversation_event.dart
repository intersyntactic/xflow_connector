import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart'
    show StreamPosition;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;

/// [json] as a stream position, `{"call": <hex>, "seq": <int>}`, as the
/// flight director fills a `StreamPositionNode`.
StreamPosition _streamPositionFromJson(JsonObject json) => json.strictly(
  (r) =>
      StreamPosition.of(
        r.parsed(
          'call',
          EntryId.parse,
          const WantedPhrase('a sha256 in lower-case hex'),
        ),
        r.integer('seq'),
      ) ??
      (throw JsonFieldException.at(
        r.path.named('seq'),
        const WantedPhrase('a number of 0 or more'),
      )),
);

enum _ConversationEventKind { piece, retraction, end, posted }

/// What reaches xflow's server for a conversation, and what the server
/// hands the iPad in the same JSON: the body of each request the flight
/// director grants.
///
/// Pieces, retractions and ends make up one model call's stream, a preview.
/// A [Posted] is the agent's post, the authority: it replaces any
/// preview, and may follow several calls.
sealed class ConversationEvent {
  const ConversationEvent();

  factory ConversationEvent.fromJson(JsonObject json) => json.strictly(
    (r) =>
        switch (r.oneOf('kind', _ConversationEventKind.values, (k) => k.name)) {
          _ConversationEventKind.piece => PieceStreamed(
            r.decoded('position', _streamPositionFromJson),
            r.string('text'),
          ),
          _ConversationEventKind.retraction => StreamRetracted(
            r.decoded('position', _streamPositionFromJson),
          ),
          _ConversationEventKind.end => StreamEnded(
            r.decoded('position', _streamPositionFromJson),
          ),
          _ConversationEventKind.posted => Posted(
            trajectory: r.parsed(
              'trajectory',
              TrajectoryId.parse,
              const WantedPhrase('a sha256 in lower-case hex'),
            ),
            text: r.string('text'),
          ),
        },
  );

  JsonObject toJson();
}

/// An event of one call's stream.
sealed class StreamEvent extends ConversationEvent {
  const StreamEvent(this.position);

  final StreamPosition position;
}

/// More text of the call's reply: append it to the call's preview.
final class PieceStreamed extends StreamEvent {
  const PieceStreamed(super.position, this.text);

  final String text;

  @override
  JsonObject toJson() => .of({
    'kind': _ConversationEventKind.piece.name,
    'position': position.toJson(),
    'text': text,
  });
}

/// All the call's text so far is withdrawn: clear its preview, and keep
/// appending the pieces after this one.
final class StreamRetracted extends StreamEvent {
  const StreamRetracted(super.position);

  @override
  JsonObject toJson() => .of({
    'kind': _ConversationEventKind.retraction.name,
    'position': position.toJson(),
  });
}

/// The call's stream is over: anything of the call that arrives after this
/// is dropped.
final class StreamEnded extends StreamEvent {
  const StreamEnded(super.position);

  @override
  JsonObject toJson() => .of({
    'kind': _ConversationEventKind.end.name,
    'position': position.toJson(),
  });
}

/// The agent's post, granted: it replaces every preview.
final class Posted extends ConversationEvent {
  const Posted({required this.trajectory, required this.text});

  /// The trajectory that posted it, which a `CloseRequest` names to close.
  final TrajectoryId trajectory;

  final String text;

  @override
  JsonObject toJson() => .of({
    'kind': _ConversationEventKind.posted.name,
    'trajectory': trajectory.hex,
    'text': text,
  });
}
