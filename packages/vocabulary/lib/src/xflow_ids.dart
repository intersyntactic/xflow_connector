final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// One margin thread on the iPad: the questions asked about one passage, in
/// order. The iPad mints it as a lower-case UUID when the thread starts.
final class ConversationId {
  const ConversationId._(this.value);

  /// [s] as a conversation id; null unless it is a lower-case UUID.
  static ConversationId? parse(String s) =>
      _uuid.hasMatch(s) ? ConversationId._(s) : null;

  final String value;

  @override
  bool operator ==(Object other) =>
      other is ConversationId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// One question in a conversation. The iPad mints it as a lower-case UUID
/// and sends it again unchanged when it retries, so a retry is one question.
final class QuestionId {
  const QuestionId._(this.value);

  /// [s] as a question id; null unless it is a lower-case UUID.
  static QuestionId? parse(String s) =>
      _uuid.hasMatch(s) ? QuestionId._(s) : null;

  final String value;

  @override
  bool operator ==(Object other) => other is QuestionId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// A book's source file in xflow, which keeps its id across re-imports:
/// `book-` and 20 lower-case hex digits.
final class BookId {
  const BookId._(this.value);

  /// [s] as a book id; null unless it is one.
  static BookId? parse(String s) => _pattern.hasMatch(s) ? BookId._(s) : null;

  static final _pattern = RegExp(r'^book-[0-9a-f]{20}$');

  final String value;

  @override
  bool operator ==(Object other) => other is BookId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// One import of a book in xflow, which its block ids belong to: `doc-` and
/// 20 lower-case hex digits.
final class DocumentId {
  const DocumentId._(this.value);

  /// [s] as a document id; null unless it is one.
  static DocumentId? parse(String s) =>
      _pattern.hasMatch(s) ? DocumentId._(s) : null;

  static final _pattern = RegExp(r'^doc-[0-9a-f]{20}$');

  final String value;

  @override
  bool operator ==(Object other) => other is DocumentId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// One block of an xflow document: 16 lower-case hex digits, then `.` and
/// the occurrence when it is past the first.
final class BlockId {
  const BlockId._(this.value);

  /// [s] as a block id; null unless it is one.
  static BlockId? parse(String s) => _pattern.hasMatch(s) ? BlockId._(s) : null;

  static final _pattern = RegExp(r'^[0-9a-f]{16}(\.[0-9]+)?$');

  final String value;

  @override
  bool operator ==(Object other) => other is BlockId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
