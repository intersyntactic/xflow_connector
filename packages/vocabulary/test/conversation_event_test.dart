import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:test/test.dart';

final _call = 'ab' * 32;

ConversationEvent _read(Map<String, Object?> json) =>
    ConversationEvent.fromJson(JsonObject.parse(json)!);

void main() {
  test('each kind round-trips', () {
    final position = {'call': _call, 'seq': 3};
    for (final json in [
      {'kind': 'piece', 'position': position, 'text': 'It was '},
      {'kind': 'retraction', 'position': position},
      {'kind': 'end', 'position': position},
      {
        'kind': 'posted',
        'trajectory': 'cd' * 32,
        'text': 'It was cold because…',
      },
    ]) {
      expect(_read(json).toJson(), JsonObject.parse(json));
    }
  });

  test('a piece carries its call and place', () {
    final piece = _read({
      'kind': 'piece',
      'position': {'call': _call, 'seq': 0},
      'text': 'x',
    });
    expect(piece, isA<PieceStreamed>());
    expect((piece as PieceStreamed).position.call.hex, _call);
  });

  test('an unknown kind or a negative place is refused', () {
    expect(
      () => _read({'kind': 'shout', 'text': 'x'}),
      throwsA(isA<JsonFieldException>()),
    );
    expect(
      () => _read({
        'kind': 'end',
        'position': {'call': _call, 'seq': -1},
      }),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('a retraction with text is refused: it withdraws, it says nothing', () {
    expect(
      () => _read({
        'kind': 'retraction',
        'position': {'call': _call, 'seq': 1},
        'text': 'x',
      }),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('the signed text covers method, path, time and body', () {
    final text = RequestSigning.textToSign(
      method: SignedMethod.post,
      path: SignedPath.parse('/xflow/deliveries')!,
      timestampSeconds: 1766380000,
      body: Uint8List.fromList(utf8.encode('{}')),
    );
    expect(
      utf8.decode(text),
      'xflow-request-1\nPOST\n/xflow/deliveries\n1766380000\n'
      '44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a',
    );
  });

  test('a path with a query or a space is not a signed path', () {
    expect(SignedPath.parse('/a?b'), isNull);
    expect(SignedPath.parse('/a b'), isNull);
    expect(SignedPath.parse('a'), isNull);
    expect(SignedPath.parse('/xflow/conversations/x/events'), isNotNull);
  });
}
