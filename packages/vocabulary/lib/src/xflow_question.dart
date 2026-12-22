import 'package:checked_json/checked_json.dart';

import 'passage.dart';
import 'section.dart';
import 'xflow_ids.dart';

/// The book a question is asked in: the import its block ids belong to, its
/// title, and its source file when xflow kept it (an EPUB imported before
/// books were recorded has none).
final class BookOfQuestion {
  const BookOfQuestion({
    this.book,
    required this.document,
    required this.title,
  });

  factory BookOfQuestion.fromJson(JsonObject json) => json.strictly(
    (r) => BookOfQuestion(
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

/// A question about a passage, as the iPad sends it to xflow's relay: the
/// one kind of delivery the relay takes.
final class XflowQuestion {
  const XflowQuestion._({
    required this.conversation,
    required this.question,
    required this.asked,
    required this.passage,
    required this.book,
    required this.section,
  });

  /// The longest [asked] taken, in UTF-16 code units.
  static const maxAskedLength = 8000;

  /// A question; null when [asked] is longer than [maxAskedLength].
  static XflowQuestion? of({
    required ConversationId conversation,
    required QuestionId question,
    required String asked,
    required Passage passage,
    required BookOfQuestion book,
    required SectionOfQuestion section,
  }) => asked.length > maxAskedLength
      ? null
      : XflowQuestion._(
          conversation: conversation,
          question: question,
          asked: asked,
          passage: passage,
          book: book,
          section: section,
        );

  factory XflowQuestion.fromJson(JsonObject json) => json.strictly(
    (r) =>
        of(
          conversation: r.parsed(
            'conversation',
            ConversationId.parse,
            const WantedPhrase('a lower-case UUID'),
          ),
          question: r.parsed(
            'question',
            QuestionId.parse,
            const WantedPhrase('a lower-case UUID'),
          ),
          asked: r.string('asked'),
          passage: r.decoded('passage', Passage.fromJson),
          book: r.decoded('book', BookOfQuestion.fromJson),
          section: r.decoded('section', SectionOfQuestion.fromJson),
        ) ??
        (throw JsonFieldException.at(
          r.path.named('asked'),
          const WantedPhrase('at most 8000 code units'),
        )),
  );

  /// The margin thread it is asked in.
  final ConversationId conversation;

  /// This question, the same on every retry.
  final QuestionId question;

  /// What the person typed; empty when they asked about the passage alone.
  final String asked;
  final Passage passage;
  final BookOfQuestion book;
  final SectionOfQuestion section;

  JsonObject toJson() => .of({
    'conversation': conversation.value,
    'question': question.value,
    'asked': asked,
    'passage': passage.toJson(),
    'book': book.toJson(),
    'section': section.toJson(),
  });
}
