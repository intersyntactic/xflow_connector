import 'package:checked_json/checked_json.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:test/test.dart';

const _conversation = '0f8a4c2e-5b1d-4e7a-9c3f-2a6b8d0e1f43';
const _message = '7c1e9b3a-2d4f-4a8e-b6c0-5f1d3e9a7b25';
const _block = '0123456789abcdef';
const _sectionText = 'Chapter one.\n\nIt was a bright cold day.';

Map<String, Object?> _messageJson({Map<String, Object?>? section}) => {
  'kind': 'message',
  'conversation': _conversation,
  'id': _message,
  'text': 'Why cold?',
  'passage': {
    'start': {'block': _block, 'offset': 9},
    'end': {'block': '$_block.2', 'offset': 3},
    'exact': 'bright cold',
    'prefix': 'It was a ',
    'suffix': ' day.',
  },
  'document': {
    'source': 'source-0123456789abcdef0123',
    'id': 'doc-0123456789abcdef0123',
    'title': 'Nineteen',
  },
  'section':
      section ??
      {
        'sha256': SectionId.of(_sectionText).hex,
        'heading': {'block': _block, 'level': 1, 'text': 'Chapter one.'},
        'text': _sectionText,
      },
};

MarginMessage _read(Map<String, Object?> json) =>
    MarginMessage.fromJson(JsonObject.parse(json)!);

void main() {
  closeRequests();

  test('a first message round-trips with its section given whole', () {
    final q = _read(_messageJson());
    expect(q.section, isA<SectionGiven>());
    expect((q.section as SectionGiven).heading?.level, 1);
    expect(q.passage.end.block.value, '$_block.2');
    expect(MarginMessage.fromJson(q.toJson()).toJson(), q.toJson());
  });

  test('a follow-up names its section by sha256 alone', () {
    final named = {'sha256': SectionId.of(_sectionText).hex};
    final q = _read(_messageJson(section: named));
    expect(q.section, isA<SectionNamed>());
    expect(q.section.id, SectionId.of(_sectionText));
  });

  test("a section whose sha256 isn't its text's is refused", () {
    final wrong = {
      'sha256': SectionId.of('other text').hex,
      'heading': {'block': _block, 'level': 1, 'text': 'Chapter one.'},
      'text': _sectionText,
    };
    expect(
      () => _read(_messageJson(section: wrong)),
      throwsA(
        isA<JsonFieldException>().having(
          (e) => e.path.toString(),
          'path',
          'section.sha256',
        ),
      ),
    );
  });

  test('a heading outside levels 1 to 6 is refused', () {
    final bad = {
      'sha256': SectionId.of(_sectionText).hex,
      'heading': {'block': _block, 'level': 7, 'text': 'x'},
      'text': _sectionText,
    };
    expect(
      () => _read(_messageJson(section: bad)),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('a field nothing reads is refused', () {
    final json = _messageJson()..['extra'] = true;
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('context longer than 32 code units either side is refused', () {
    final json = _messageJson();
    (json['passage']! as Map<String, Object?>)['prefix'] =
        'x' * 33; // cast-ok: built above as a map
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('an empty passage is refused', () {
    final json = _messageJson();
    (json['passage']! as Map<String, Object?>)['exact'] =
        ''; // cast-ok: built above as a map
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('an id in the wrong form is refused', () {
    final json = _messageJson()..['conversation'] = 'not-a-uuid';
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('an empty message is taken: it sends the passage alone', () {
    final json = _messageJson()..['text'] = '';
    expect(_read(json).text, isEmpty);
  });

  test('a section with no heading of its own is taken', () {
    final noHeading = {
      'sha256': SectionId.of(_sectionText).hex,
      'text': _sectionText,
    };
    final q = _read(_messageJson(section: noHeading));
    expect((q.section as SectionGiven).heading, isNull);
    expect(q.section.toJson().has('heading'), isFalse);
  });

  test('a document with no source file is taken; one with no title is not', () {
    final json = _messageJson();
    final document =
        json['document']!
            as Map<String, Object?>; // cast-ok: built above as a map
    document.remove('source');
    expect(_read(json).document.source, isNull);
    document.remove('title');
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('a passage longer than a message carries is still a passage', () {
    final long = 'x' * (MarginMessage.maxPassageLength + 1);
    final json = _messageJson();
    final passage =
        json['passage']! as Map<String, Object?>; // cast-ok: built above
    passage['exact'] = long;
    expect(Passage.fromJson(JsonObject.parse(passage)!).exact, long);
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });

  test('text longer than 8000 code units is refused', () {
    final json = _messageJson()..['text'] = 'x' * 8001;
    expect(() => _read(json), throwsA(isA<JsonFieldException>()));
  });
}

Map<String, Object?> _closeJson({String post = '7'}) => {
  'kind': 'close',
  'conversation': _conversation,
  'document': 'doc-0123456789abcdef0123',
  'trajectory': 'cd' * 32,
  'post': post,
};

void closeRequests() {
  test('a close request round-trips', () {
    final c = CloseRequest.fromJson(JsonObject.parse(_closeJson())!);
    expect(c.post.value, '7');
    expect(c.trajectory.hex, 'cd' * 32);
    expect(CloseRequest.fromJson(c.toJson()).toJson(), c.toJson());
  });

  test('a delivery is read as the kind it names', () {
    ReaderDelivery read(Map<String, Object?> json) =>
        ReaderDelivery.fromJson(JsonObject.parse(json)!);
    expect(read(_messageJson()), isA<MarginMessage>());
    expect(read(_closeJson()), isA<CloseRequest>());
    expect(
      () => read({..._closeJson(), 'kind': 'shout'}),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('each kind refuses the other', () {
    expect(
      () => MarginMessage.fromJson(JsonObject.parse(_closeJson())!),
      throwsA(isA<JsonFieldException>()),
    );
    expect(
      () => CloseRequest.fromJson(JsonObject.parse(_messageJson())!),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('a post that is not a number from 1 is refused', () {
    for (final post in ['0', '07', '-1', '1.5', '', 'x']) {
      expect(
        () => CloseRequest.fromJson(JsonObject.parse(_closeJson(post: post))!),
        throwsA(isA<JsonFieldException>()),
        reason: post,
      );
    }
  });
}
