import 'package:checked_json/checked_json.dart';

import 'passage.dart';
import 'section.dart';
import 'xflow_ids.dart';

/// The book a margin message is written in: the import its block ids belong to, its
/// title, and its source file when xflow kept it (an EPUB imported before
/// books were recorded has none).
final class MessageBook {
  const MessageBook({this.book, required this.document, required this.title});

  factory MessageBook.fromJson(JsonObject json) => json.strictly(
    (r) => MessageBook(
      book: r.parsedOrNull(
        'book',
        BookId.parse,
        const WantedPhrase('a book id'),
      ),
      document: r.parsed(
        'document',
        DocumentId.parse,
        const WantedPhrase('a document id'),
      ),
      title: r.string('title'),
    ),
  );

  final BookId? book;
  final DocumentId document;
  final String title;

  JsonObject toJson() =>
      .of({'book': ?book?.value, 'document': document.value, 'title': title});
}

/// What the reader writes in a margin conversation about a passage, as the
/// iPad sends it to xflow's relay: a question, a request or a remark. It is
/// the one kind of delivery the relay takes.
final class MarginMessage {
  const MarginMessage._({
    required this.conversation,
    required this.id,
    required this.text,
    required this.passage,
    required this.book,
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
    required MessageBook book,
    required MessageSection section,
  }) => text.length > maxTextLength || passage.exact.length > maxPassageLength
      ? null
      : MarginMessage._(
          conversation: conversation,
          id: id,
          text: text,
          passage: passage,
          book: book,
          section: section,
        );

  factory MarginMessage.fromJson(JsonObject json) => json.strictly(
    (r) =>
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
          book: r.decoded('book', MessageBook.fromJson),
          section: r.decoded('section', MessageSection.fromJson),
        ) ??
        (throw JsonFieldException.at(
          r.path,
          const WantedPhrase(
            'text of at most 8000 code units, about a passage of at most 20000',
          ),
        )),
  );

  /// The margin conversation it is written in.
  final ConversationId conversation;

  /// This message, the same on every retry.
  final MessageId id;

  /// What the reader typed; empty when they sent the passage alone.
  final String text;
  final Passage passage;
  final MessageBook book;
  final MessageSection section;

  JsonObject toJson() => .of({
    'conversation': conversation.value,
    'id': id.value,
    'text': text,
    'passage': passage.toJson(),
    'book': book.toJson(),
    'section': section.toJson(),
  });
}
