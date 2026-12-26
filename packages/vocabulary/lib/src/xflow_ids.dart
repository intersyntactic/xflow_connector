import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:is_content_id/is_content_id.dart';

final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// A new v4 UUID in lower case, its 122 random bits drawn from [random].
String _freshUuid(Random random) {
  final b = [for (var i = 0; i < 16; i++) random.nextInt(256)];
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final hex = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

/// The first [digits] lower-case hex digits of [bytes]' sha256.
String _sha256Hex(List<int> bytes, int digits) =>
    ObjectId.of(Uint8List.fromList(bytes)).hex.substring(0, digits);

/// One margin conversation on the iPad: the messages about one passage, in
/// order. The iPad mints it as a lower-case UUID when the conversation
/// starts.
final class ConversationId {
  const ConversationId._(this.value);

  /// A new conversation id, random from [random] (secure by default).
  factory ConversationId.fresh([Random? random]) =>
      ConversationId._(_freshUuid(random ?? Random.secure()));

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

/// One message in a margin conversation. The iPad mints it as a lower-case
/// UUID and sends it again unchanged when it retries, so a retry is one
/// message.
final class MessageId {
  const MessageId._(this.value);

  /// A new message id, random from [random] (secure by default).
  factory MessageId.fresh([Random? random]) =>
      MessageId._(_freshUuid(random ?? Random.secure()));

  /// [s] as a message id; null unless it is a lower-case UUID.
  static MessageId? parse(String s) =>
      _uuid.hasMatch(s) ? MessageId._(s) : null;

  final String value;

  @override
  bool operator ==(Object other) => other is MessageId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// An imported source file in xflow (a book, a paper), whichever importer
/// reads it: `source-` and 20 lower-case hex digits. The changes made to it
/// belong to it, so they carry over to every document a new importer
/// version makes of it.
final class SourceId {
  const SourceId._(this.value);

  /// The id of the source file that holds [bytes].
  factory SourceId.ofBytes(List<int> bytes) =>
      SourceId._('source-${_sha256Hex(bytes, 20)}');

  /// [s] as a source id; null unless it is one.
  static SourceId? parse(String s) =>
      _pattern.hasMatch(s) ? SourceId._(s) : null;

  static final _pattern = RegExp(r'^source-[0-9a-f]{20}$');

  final String value;

  @override
  bool operator ==(Object other) => other is SourceId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The kinds of source xflow's importers read.
enum SourceFormat { epub, pdf }

/// One import of a source file in xflow, which its block ids belong to: `doc-` and
/// 20 lower-case hex digits.
final class DocumentId {
  const DocumentId._(this.value);

  /// The id of the document the [importerVersion] of the [format] importer
  /// makes from [sourceBytes].
  ///
  /// It depends on nothing else, never the device, the time or where the
  /// file came from, so every device importing one file with one importer
  /// names the document alike; a new importer version, whose output may
  /// differ, names a new document.
  factory DocumentId.ofImport({
    required List<int> sourceBytes,
    required SourceFormat format,
    required int importerVersion,
  }) => DocumentId._(
    'doc-${_sha256Hex([...utf8.encode('${format.name}/$importerVersion\u0000'), ...sourceBytes], 20)}',
  );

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

/// One block of an xflow document, from its import on, through every edit
/// to its content: 16 lower-case hex digits, then `.` and the occurrence
/// when it is past the first.
final class BlockId {
  const BlockId._(this.value);

  /// The id an importer gives the [occurrence]th block (from 1) with this
  /// [kindTag] and [text], so two devices importing one source agree on it.
  factory BlockId.forImportedBlock({
    required String kindTag,
    required String text,
    required int occurrence,
  }) {
    final hash = _sha256Hex(utf8.encode('$kindTag\u0000$text'), 16);
    return BlockId._(occurrence == 1 ? hash : '$hash.$occurrence');
  }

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
