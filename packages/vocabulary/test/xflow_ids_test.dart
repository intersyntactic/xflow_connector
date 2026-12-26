import 'dart:convert';
import 'dart:math';

import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:test/test.dart';

// The expected ids were computed with Python's hashlib, apart from this
// package, by the rules xflow's importers have always named things by.
void main() {
  final sourceBytes = [
    ...latin1.encode('PK'),
    3,
    4,
    ...utf8.encode(' an epub'),
  ];

  test('a document is named by its importer and its source bytes', () {
    final id = DocumentId.ofImport(
      sourceBytes: sourceBytes,
      format: SourceFormat.epub,
      importerVersion: 3,
    );
    expect(id.value, 'doc-8b55f5bb06536642fafa');
    expect(DocumentId.parse(id.value), id);
    final next = DocumentId.ofImport(
      sourceBytes: sourceBytes,
      format: SourceFormat.epub,
      importerVersion: 4,
    );
    expect(next, isNot(id));
  });

  test('a source file is named by its bytes alone', () {
    expect(SourceId.ofBytes(sourceBytes).value, 'source-e1c44b11855ab9615037');
  });

  test('a block is named by its kind and text, then its occurrence', () {
    BlockId block(String tag, String text, int n) =>
        BlockId.forImportedBlock(kindTag: tag, text: text, occurrence: n);
    expect(
      block('p', 'It was a bright cold day.', 1).value,
      'd0f13013889202ae',
    );
    expect(
      block('p', 'It was a bright cold day.', 2).value,
      'd0f13013889202ae.2',
    );
    expect(block('h1', 'Café — “one”', 1).value, 'fcb6ef52cea319b0');
  });

  test('a fresh conversation or message id is a lower-case v4 UUID', () {
    final v4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    final c = ConversationId.fresh();
    final m = MessageId.fresh(Random(7));
    expect(c.value, matches(v4));
    expect(m.value, matches(v4));
    expect(ConversationId.parse(c.value), c);
    expect(MessageId.parse(m.value), m);
    expect(MessageId.fresh(Random(7)), m);
    expect(ConversationId.fresh(), isNot(c));
  });

  test('a document point equals another at the same place', () {
    final block = BlockId.parse('0123456789abcdef')!;
    expect(DocumentPoint.at(block, 3), DocumentPoint.at(block, 3));
    expect(DocumentPoint.at(block, 3), isNot(DocumentPoint.at(block, 4)));
    expect(DocumentPoint.at(block, -1), isNull);
  });
}
