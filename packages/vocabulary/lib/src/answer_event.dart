import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart';

/// The model call a streamed event belongs to: the logbook id of the call's
/// proposal, which the flight director fills in from its own grant.
final class ModelCallId extends Sha256Name {
  ModelCallId._(super.digest);

  /// [s] as a call id; null unless it is a sha256 in lower-case hex.
  static ModelCallId? parse(String s) => switch (Sha256Name.digestOfHex(s)) {
    final d? => ModelCallId._(d),
    null => null,
  };
}

/// Where a streamed event falls: its call, and its number in that call's
/// stream, from 0 with no gaps.
final class StreamPosition {
  const StreamPosition._(this.call, this.seq);

  /// The [seq]th event of [call]'s stream; null when [seq] is negative.
  static StreamPosition? of(ModelCallId call, int seq) =>
      seq < 0 ? null : StreamPosition._(call, seq);

  factory StreamPosition.fromJson(JsonObject json) => json.strictly(
    (r) =>
        of(
          r.parsed(
            'call',
            ModelCallId.parse,
            const WantedPhrase('a sha256 in lower-case hex'),
          ),
          r.integer('seq'),
        ) ??
        (throw JsonFieldException.at(
          r.path.named('seq'),
          const WantedPhrase('a number of 0 or more'),
        )),
  );

  final ModelCallId call;
  final int seq;

  JsonObject toJson() => .of({'call': call.hex, 'seq': seq});
}

enum _AnswerEventKind { piece, retraction, end, answer }

/// What reaches xflow's server for a conversation, and what the server
/// hands the iPad in the same JSON: the body of each request the flight
/// director grants.
///
/// Pieces, retractions and ends make up one model call's stream, a preview.
/// An [AnswerPosted] is the agent's post, the authority: it replaces any
/// preview, and may follow several calls.
sealed class AnswerEvent {
  const AnswerEvent();

  factory AnswerEvent.fromJson(JsonObject json) => json.strictly(
    (r) => switch (r.oneOf('kind', _AnswerEventKind.values, (k) => k.name)) {
      _AnswerEventKind.piece => PieceStreamed(
        r.decoded('position', StreamPosition.fromJson),
        r.string('text'),
      ),
      _AnswerEventKind.retraction => StreamRetracted(
        r.decoded('position', StreamPosition.fromJson),
      ),
      _AnswerEventKind.end => StreamEnded(
        r.decoded('position', StreamPosition.fromJson),
      ),
      _AnswerEventKind.answer => AnswerPosted(r.string('text')),
    },
  );

  JsonObject toJson();
}

/// An event of one call's stream.
sealed class StreamEvent extends AnswerEvent {
  const StreamEvent(this.position);

  final StreamPosition position;
}

/// More text of the call's answer: append it to the call's preview.
final class PieceStreamed extends StreamEvent {
  const PieceStreamed(super.position, this.text);

  final String text;

  @override
  JsonObject toJson() => .of({
    'kind': _AnswerEventKind.piece.name,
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
    'kind': _AnswerEventKind.retraction.name,
    'position': position.toJson(),
  });
}

/// The call's stream is over: anything of the call that arrives after this
/// is dropped.
final class StreamEnded extends StreamEvent {
  const StreamEnded(super.position);

  @override
  JsonObject toJson() =>
      .of({'kind': _AnswerEventKind.end.name, 'position': position.toJson()});
}

/// The agent's answer, granted as a post: it replaces every preview.
final class AnswerPosted extends AnswerEvent {
  const AnswerPosted(this.text);

  final String text;

  @override
  JsonObject toJson() =>
      .of({'kind': _AnswerEventKind.answer.name, 'text': text});
}
