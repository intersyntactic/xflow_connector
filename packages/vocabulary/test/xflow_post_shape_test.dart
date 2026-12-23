import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart';
import 'package:is_node_vocabulary/testing.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:test/test.dart';

final _conversation = ConversationId.parse(
  '0f8a4c2e-5b1d-4e7a-9c3f-2a6b8d0e1f43',
)!;
final _trajectory = TrajectoryId.startedBy(fixtureEntryId('trajectory'));
final _position = StreamPosition.of(fixtureEntryId('call'), 4)!;

JsonObject? _draw(XflowPostShape s, String text) => drawFromShape(
  shape: s.shape,
  to: xflowPostEndpoint(_conversation),
  trajectory: _trajectory,
  text: PostText.parse(text)!,
  streamPosition: s == XflowPostShape.posted ? null : _position,
);

void main() {
  test('every shape is one the flight director reads', () {
    for (final s in XflowPostShape.values) {
      expect(XflowPostShape.of(s.shape), s);
      expect(s.shape.platform, xflowPlatform);
    }
  });

  test('every shape admits a conversation endpoint', () {
    for (final s in XflowPostShape.values) {
      expect(
        s.shape.admitsPins(xflowPostEndpoint(_conversation).pinMap),
        isTrue,
      );
    }
  });

  test("what each shape draws is what the server reads as that kind", () {
    final drawn = {
      for (final s in XflowPostShape.values) s: _draw(s, 'It was cold <&> "x"'),
    };
    for (final MapEntry(key: s, value: body) in drawn.entries) {
      expect(body, isNotNull, reason: '${s.name} draws');
    }
    final events = {
      for (final MapEntry(key: s, value: body) in drawn.entries)
        s: ConversationEvent.fromJson(body!),
    };
    final piece =
        events[XflowPostShape.piece]!
            as PieceStreamed; // cast-ok: checked by the line after
    expect(piece.text, 'It was cold <&> "x"');
    expect(piece.position, _position);
    expect(events[XflowPostShape.retraction], isA<StreamRetracted>());
    expect(events[XflowPostShape.end], isA<StreamEnded>());
    final posted =
        events[XflowPostShape.posted]!
            as Posted; // cast-ok: kind checked by the shape
    expect(posted.text, 'It was cold <&> "x"');
    expect(posted.trajectory, _trajectory);
  });
}
