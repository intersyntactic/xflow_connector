import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart';

import 'xflow_ids.dart';

/// A section's name: the sha256 of its text in UTF-8.
final class SectionId extends Sha256Name {
  SectionId._(super.digest);

  /// The id of a section whose text is [text].
  factory SectionId.of(String text) =>
      SectionId._(sha256(Uint8List.fromList(utf8.encode(text))));

  /// [s] as a section id; null unless it is a sha256 in lower-case hex.
  static SectionId? parse(String s) => switch (Sha256Name.digestOfHex(s)) {
    final d? => SectionId._(d),
    null => null,
  };
}

/// The heading a section starts at.
final class SectionHeading {
  const SectionHeading._(this.block, this.level, this.text);

  /// A heading at [level], 1 for a top-level one, up to 6; null for any
  /// other level.
  static SectionHeading? of(BlockId block, int level, String text) =>
      level < 1 || level > 6 ? null : SectionHeading._(block, level, text);

  factory SectionHeading.fromJson(JsonObject json) => json.strictly(
    (r) =>
        of(
          r.parsed('block', BlockId.parse, const WantedPhrase('a block id')),
          r.integer('level'),
          r.string('text'),
        ) ??
        (throw JsonFieldException.at(
          r.path.named('level'),
          const WantedPhrase('a heading level from 1 to 6'),
        )),
  );

  final BlockId block;
  final int level;
  final String text;

  JsonObject toJson() =>
      .of({'block': block.value, 'level': level, 'text': text});
}

/// The section of a book a question's passage sits in: usually from a
/// heading to the next heading of the same or a higher level. A
/// conversation's first question gives its text, as [SectionGiven]; each later one names it, as
/// [SectionNamed], so the text reaches the model once per conversation.
sealed class SectionOfQuestion {
  const SectionOfQuestion();

  SectionId get id;

  /// Either form, told apart by whether `text` is there. A given section
  /// whose `sha256` isn't its text's is refused.
  factory SectionOfQuestion.fromJson(JsonObject json) => json.strictly((r) {
    final id = r.parsed(
      'sha256',
      SectionId.parse,
      const WantedPhrase('a sha256 in lower-case hex'),
    );
    if (!r.has('text')) return SectionNamed(id);
    final given = SectionGiven.of(
      r.decodedOrNull('heading', SectionHeading.fromJson),
      r.string('text'),
    );
    if (given.id != id) {
      throw JsonFieldException.at(
        r.path.named('sha256'),
        const WantedPhrase("the sha256 of the section's text in UTF-8"),
      );
    }
    return given;
  });

  JsonObject toJson();
}

/// A section given whole: its heading, when it has one, and its text. A
/// passage before a book's first heading, or one across two top-level
/// sections, sits in a stretch with no heading of its own.
final class SectionGiven extends SectionOfQuestion {
  SectionGiven._(this.id, this.heading, this.text);

  /// The section under [heading] whose text is [text], named by that text.
  factory SectionGiven.of(SectionHeading? heading, String text) =>
      SectionGiven._(SectionId.of(text), heading, text);

  @override
  final SectionId id;
  final SectionHeading? heading;
  final String text;

  @override
  JsonObject toJson() =>
      .of({'sha256': id.hex, 'heading': ?heading?.toJson(), 'text': text});
}

/// A section named by its id, given whole earlier in the conversation.
final class SectionNamed extends SectionOfQuestion {
  const SectionNamed(this.id);

  @override
  final SectionId id;

  @override
  JsonObject toJson() => .of({'sha256': id.hex});
}
