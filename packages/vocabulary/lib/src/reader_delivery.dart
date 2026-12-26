import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'passage.dart';
import 'section.dart';
import 'xflow_ids.dart';

/// The document a margin message is written in: the import its block ids
/// belong to, its title, and its source file when xflow kept it (an EPUB
/// imported before source files were recorded has none).
final class MessageDocument {
  const MessageDocument({this.source, required this.id, required this.title});

  factory MessageDocument.fromJson(JsonObject json) => json.strictly(
    (r) => MessageDocument(
      source: r.parsedOrNull(
        'source',
        SourceId.parse,
        const WantedPhrase('a source id'),
      ),
      id: r.parsed('id', DocumentId.parse, const WantedPhrase('a document id')),
      title: r.string('title'),
    ),
  );

  final SourceId? source;

  /// The import its block ids belong to.
  final DocumentId id;
  final String title;

  JsonObject toJson() =>
      .of({'source': ?source?.value, 'id': id.value, 'title': title});
}

enum _ReaderDeliveryKind { message, close }

/// What the iPad sends xflow's relay, its `kind` saying which: a
/// [MarginMessage] or a [CloseRequest].
sealed class ReaderDelivery {
  const ReaderDelivery();

  factory ReaderDelivery.fromJson(JsonObject json) => json.strictly(
    (r) => switch (_kind(r)) {
      _ReaderDeliveryKind.message => MarginMessage._read(r),
      _ReaderDeliveryKind.close => CloseRequest._read(r),
    },
  );

  static _ReaderDeliveryKind _kind(RecordingJsonReader r) =>
      r.oneOf('kind', _ReaderDeliveryKind.values, (k) => k.name);

  /// The margin conversation it belongs to.
  ConversationId get conversation;

  JsonObject toJson();
}

/// What the reader writes in a margin conversation about a passage: a
/// question, a request or a remark.
final class MarginMessage extends ReaderDelivery {
  const MarginMessage._({
    required this.conversation,
    required this.id,
    required this.text,
    required this.passage,
    required this.document,
    required this.section,
  });

  /// The longest [text] taken, in UTF-16 code units.
  static const maxTextLength = 8000;

  /// The longest passage a message carries, in UTF-16 code units of its
  /// `exact`. A longer highlight is still a passage; it just can't be sent.
  static const maxPassageLength = 20000;

  /// A message; null when [text] is longer than [maxTextLength] or
  /// [passage] longer than [maxPassageLength].
  static MarginMessage? of({
    required ConversationId conversation,
    required MessageId id,
    required String text,
    required Passage passage,
    required MessageDocument document,
    required MessageSection section,
  }) => text.length > maxTextLength || passage.exact.length > maxPassageLength
      ? null
      : MarginMessage._(
          conversation: conversation,
          id: id,
          text: text,
          passage: passage,
          document: document,
          section: section,
        );

  /// [json] as a margin message; it refuses any other delivery.
  factory MarginMessage.fromJson(JsonObject json) => json.strictly(
    (r) => switch (ReaderDelivery._kind(r)) {
      _ReaderDeliveryKind.message => _read(r),
      _ReaderDeliveryKind.close => throw JsonFieldException.at(
        r.path.named('kind'),
        const WantedPhrase('message'),
      ),
    },
  );

  static MarginMessage _read(RecordingJsonReader r) =>
      of(
        conversation: r.parsed(
          'conversation',
          ConversationId.parse,
          const WantedPhrase('a lower-case UUID'),
        ),
        id: r.parsed(
          'id',
          MessageId.parse,
          const WantedPhrase('a lower-case UUID'),
        ),
        text: r.string('text'),
        passage: r.decoded('passage', Passage.fromJson),
        document: r.decoded('document', MessageDocument.fromJson),
        section: r.decoded('section', MessageSection.fromJson),
      ) ??
      (throw JsonFieldException.at(
        r.path,
        const WantedPhrase(
          'text of at most 8000 code units, about a passage of at most 20000',
        ),
      ));

  /// The margin conversation it is written in.
  @override
  final ConversationId conversation;

  /// This message, the same on every retry.
  final MessageId id;

  /// What the reader typed; empty when they sent the passage alone.
  final String text;
  final Passage passage;
  final MessageDocument document;
  final MessageSection section;

  @override
  JsonObject toJson() => .of({
    'kind': _ReaderDeliveryKind.message.name,
    'conversation': conversation.value,
    'id': id.value,
    'text': text,
    'passage': passage.toJson(),
    'document': document.toJson(),
    'section': section.toJson(),
  });
}

/// The number xflow's server gave an event when it took it, counting from 1
/// in its conversation: the id the flight director keeps for a post.
final class EventNumber {
  const EventNumber._(this.value);

  /// [s] as an event number; null unless it is a whole number from 1, in
  /// decimal with no leading zero.
  static EventNumber? parse(String s) =>
      _pattern.hasMatch(s) ? EventNumber._(s) : null;

  static final _pattern = RegExp(r'^[1-9][0-9]{0,17}$');

  final String value;

  @override
  bool operator ==(Object other) =>
      other is EventNumber && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The reader closing a margin conversation's trajectory, pressed on one of
/// its posts. The next message there starts a new trajectory, which sees
/// nothing of this one.
///
/// [trajectory] is only the iPad's claim: the docking station closes it only
/// while it is the trajectory open in [conversation].
final class CloseRequest extends ReaderDelivery {
  const CloseRequest({
    required this.conversation,
    required this.document,
    required this.trajectory,
    required this.post,
  });

  /// [json] as a close request; it refuses any other delivery.
  factory CloseRequest.fromJson(JsonObject json) => json.strictly(
    (r) => switch (ReaderDelivery._kind(r)) {
      _ReaderDeliveryKind.close => _read(r),
      _ReaderDeliveryKind.message => throw JsonFieldException.at(
        r.path.named('kind'),
        const WantedPhrase('close'),
      ),
    },
  );

  static CloseRequest _read(RecordingJsonReader r) => CloseRequest(
    conversation: r.parsed(
      'conversation',
      ConversationId.parse,
      const WantedPhrase('a lower-case UUID'),
    ),
    document: r.parsed(
      'document',
      DocumentId.parse,
      const WantedPhrase('a document id'),
    ),
    trajectory: r.parsed(
      'trajectory',
      TrajectoryId.parse,
      const WantedPhrase('a sha256 in lower-case hex'),
    ),
    post: r.parsed(
      'post',
      EventNumber.parse,
      const WantedPhrase('a whole number from 1'),
    ),
  );

  @override
  final ConversationId conversation;

  /// The import the conversation's messages are about, as their document
  /// names it, so the close sits at the same addresses they did.
  final DocumentId document;

  /// The trajectory to close, as the post the reader pressed on named it.
  final TrajectoryId trajectory;

  /// The post the reader pressed close on.
  final EventNumber post;

  @override
  JsonObject toJson() => .of({
    'kind': _ReaderDeliveryKind.close.name,
    'conversation': conversation.value,
    'document': document.value,
    'trajectory': trajectory.hex,
    'post': post.value,
  });
}
