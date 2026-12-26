import 'package:checked_json/checked_json.dart';

import 'xflow_ids.dart';

/// A place between two characters of one block: [offset] UTF-16 code units
/// from the start of [block]'s text.
final class DocumentPoint {
  const DocumentPoint._(this.block, this.offset);

  /// The point [offset] code units into [block]; null when [offset] is
  /// negative.
  static DocumentPoint? at(BlockId block, int offset) =>
      offset < 0 ? null : DocumentPoint._(block, offset);

  factory DocumentPoint.fromJson(JsonObject json) => json.strictly((r) {
    final block = r.parsed(
      'block',
      BlockId.parse,
      const WantedPhrase('a block id'),
    );
    final offset = r.integer('offset');
    return at(block, offset) ??
        (throw JsonFieldException.at(
          r.path.named('offset'),
          const WantedPhrase('an offset of 0 or more'),
        ));
  });

  final BlockId block;
  final int offset;

  JsonObject toJson() => .of({'block': block.value, 'offset': offset});

  @override
  bool operator ==(Object other) =>
      other is DocumentPoint && other.block == block && other.offset == offset;

  @override
  int get hashCode => Object.hash(block, offset);

  @override
  String toString() => '$block@$offset';
}

/// A span of a document's text, held the way xflow anchors a highlight
/// (a W3C Web Annotation text-quote selector with positions): where they
/// start and end, the words themselves, and up to [contextLength] code units
/// either side, so they can be found again after a re-import.
final class Passage {
  const Passage._({
    required this.start,
    required this.end,
    required this.exact,
    required this.prefix,
    required this.suffix,
  });

  /// How many UTF-16 code units of context xflow keeps either side.
  static const contextLength = 32;

  /// A passage; null when [exact] is empty, or [prefix] or [suffix] is
  /// longer than [contextLength].
  static Passage? of({
    required DocumentPoint start,
    required DocumentPoint end,
    required String exact,
    required String prefix,
    required String suffix,
  }) =>
      exact.isEmpty ||
          prefix.length > contextLength ||
          suffix.length > contextLength
      ? null
      : Passage._(
          start: start,
          end: end,
          exact: exact,
          prefix: prefix,
          suffix: suffix,
        );

  factory Passage.fromJson(JsonObject json) => json.strictly(
    (r) =>
        of(
          start: r.decoded('start', DocumentPoint.fromJson),
          end: r.decoded('end', DocumentPoint.fromJson),
          exact: r.string('exact'),
          prefix: r.string('prefix'),
          suffix: r.string('suffix'),
        ) ??
        (throw JsonFieldException.at(
          r.path.named('exact'),
          const WantedPhrase(
            'a passage of 1 code unit or more, with up to 32 either side',
          ),
        )),
  );

  final DocumentPoint start;
  final DocumentPoint end;

  /// The selected words.
  final String exact;

  /// The words just before [exact].
  final String prefix;

  /// The words just after [exact].
  final String suffix;

  JsonObject toJson() => .of({
    'start': start.toJson(),
    'end': end.toJson(),
    'exact': exact,
    'prefix': prefix,
    'suffix': suffix,
  });
}
