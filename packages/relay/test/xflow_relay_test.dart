import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_relay/is_relay.dart';
import 'package:is_relayed_event_vocabulary/is_relayed_event_vocabulary.dart';
import 'package:is_xflow_relay/is_xflow_relay.dart';
import 'package:is_xflow_signed_request_check/is_xflow_signed_request_check.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

/// A device key the tests sign with, deterministically (RFC 6979).
final class _TestDevice {
  _TestDevice(int seed) {
    final curve = ECDomainParameters('secp256r1');
    final d = BigInt.from(seed) * BigInt.parse('1000000007') + BigInt.one;
    _private = ECPrivateKey(d, curve);
    final q = (curve.G * d)!;
    x963 = Uint8List.fromList(q.getEncoded(false));
  }

  late final ECPrivateKey _private;
  late final Uint8List x963;

  String get base64Key => base64.encode(x963);
  DeviceKeyId get id => DeviceKeyId.of(x963);

  Uint8List sign(Uint8List message) {
    final signer = ECDSASigner(SHA256Digest(), HMac(SHA256Digest(), 64))
      ..init(true, PrivateKeyParameter<ECPrivateKey>(_private));
    final s = signer.generateSignature(
      message,
    ) as ECSignature; // cast-ok: an ECDSASigner makes ECSignatures
    return Uint8List.fromList([..._bytes32(s.r), ..._bytes32(s.s)]);
  }

  static List<int> _bytes32(BigInt n) => [
    for (var i = 31; i >= 0; i--) ((n >> (8 * i)) & BigInt.from(0xff)).toInt(),
  ];
}

const _now = 1766380000;
final _clock = DateTime.fromMillisecondsSinceEpoch(_now * 1000, isUtc: true);
const _conversation = '0f8a4c2e-5b1d-4e7a-9c3f-2a6b8d0e1f43';
const _sectionText = 'Chapter one.\n\nIt was a bright cold day.';

Map<String, Object?> _message({required bool first}) => {
  'kind': 'message',
  'conversation': _conversation,
  'id': '7c1e9b3a-2d4f-4a8e-b6c0-5f1d3e9a7b25',
  'text': first ? 'Why cold?' : '',
  'passage': {
    'start': {'block': '0123456789abcdef', 'offset': 9},
    'end': {'block': '0123456789abcdef', 'offset': 20},
    'exact': 'bright cold',
    'prefix': 'It was a ',
    'suffix': ' day.',
  },
  'document': {'id': 'doc-0123456789abcdef0123', 'title': 'Nineteen'},
  'section': first
      ? {
          'sha256': SectionId.of(_sectionText).hex,
          'heading': {
            'block': 'fedcba9876543210',
            'level': 1,
            'text': 'Chapter one.',
          },
          'text': _sectionText,
        }
      : {'sha256': SectionId.of(_sectionText).hex},
};

final _trajectory = 'cd' * 32;

Map<String, Object?> _close() => {
  'kind': 'close',
  'conversation': _conversation,
  'document': 'doc-0123456789abcdef0123',
  'trajectory': _trajectory,
  'post': '3',
};

Uint8List _bytes(Object json) =>
    Uint8List.fromList(utf8.encode(jsonEncode(json)));

DeliveryHeaders _headers(_TestDevice device, Uint8List body, {int at = _now}) {
  final text = RequestSigning.textToSign(
    method: SignedMethod.post,
    path: SignedPath.parse('/xflow/deliveries')!,
    timestampSeconds: at,
    body: body,
  );
  return DeliveryHeaders({
    RequestSigning.deviceHeader: device.id.hex,
    RequestSigning.timestampHeader: '$at',
    RequestSigning.signatureHeader: base64.encode(device.sign(text)),
  });
}

EnrolledDevices _enrol(List<String> keys) =>
    EnrolledDevices.fromJson(JsonObject.parse({'devices': keys})!);

void main() {
  final ipad = _TestDevice(1);
  final stranger = _TestDevice(2);
  final check = XflowDeliveryCheck(_enrol([ipad.base64Key]));

  ProjectedVerdict send(Uint8List body, DeliveryHeaders headers) =>
      switch (check.checkHeaders(headers, _clock)) {
        HeadersVouch(:final vouched) => check.checkBody(vouched, body),
        HeadersRefused(:final status) => Refuse(status, 'headers'),
      };

  test("an enrolled device's message is recorded as a projection", () {
    final body = _bytes(_message(first: true));
    final verdict = send(body, _headers(ipad, body));
    expect(verdict, isA<RecordProjection>());
    final projection = XflowProjection.fromJson(
      (verdict as RecordProjection).projection, // cast-ok: checked above
    );
    expect(projection.device, ipad.id);
    expect(
      (projection.delivery as MarginMessage).text,
      'Why cold?',
    ); // cast-ok: a message was sent
    expect(verdict.response?.toJson(), {
      'message': '7c1e9b3a-2d4f-4a8e-b6c0-5f1d3e9a7b25',
    });
  });

  test(
    "an enrolled device's close is recorded, answered with its trajectory",
    () {
      final body = _bytes(_close());
      final verdict = send(body, _headers(ipad, body));
      expect(verdict, isA<RecordProjection>());
      final recorded = verdict as RecordProjection; // cast-ok: checked above
      expect(
        XflowProjection.fromJson(recorded.projection).delivery,
        isA<CloseRequest>(),
      );
      expect(recorded.response?.toJson(), {'close': _trajectory});
    },
  );

  test('a device that is not enrolled is refused at the headers', () {
    final body = _bytes(_message(first: true));
    expect(
      check.checkHeaders(_headers(stranger, body), _clock),
      isA<HeadersRefused<HeadersFromEnrolledKey>>(),
    );
  });

  test('a signature more than five minutes old is refused', () {
    final body = _bytes(_message(first: true));
    expect(
      check.checkHeaders(_headers(ipad, body, at: _now - 301), _clock),
      isA<HeadersRefused<HeadersFromEnrolledKey>>(),
    );
  });

  test('a body other than the one signed is refused', () {
    final body = _bytes(_message(first: true));
    final other = _bytes(_message(first: false));
    final verdict = send(other, _headers(ipad, body));
    expect(
      verdict,
      isA<Refuse>().having(
        (r) => r.status,
        'status',
        RefusalStatus.unauthorized,
      ),
    );
  });

  test('a signed body that is not a delivery is refused, not recorded', () {
    final body = _bytes({'hello': 'xflow'});
    expect(
      send(body, _headers(ipad, body)),
      isA<Refuse>().having((r) => r.status, 'status', RefusalStatus.badRequest),
    );
  });

  group('the translator', () {
    AddressedEvent translateAny(Map<String, Object?> delivery) {
      final projection = XflowProjection(
        device: ipad.id,
        delivery: ReaderDelivery.fromJson(JsonObject.parse(delivery)!),
      );
      final event = RelayedEvent(
        source: xflowSource,
        receivedAt: _clock,
        bytes: _bytes(projection.toJson().toJson()),
      );
      final items = const XflowDeliveryTranslator().translate(event).items;
      expect(items, hasLength(1));
      return (items.single as Translated) // cast-ok: checked by the test
          .event;
    }

    MessageSaid translate(Map<String, Object?> message) =>
        translateAny(message) as MessageSaid; // cast-ok: checked by the test

    test('makes a close the reader asking to close that trajectory', () {
      final said = translate(_message(first: true));
      final close = translateAny(
        _close(),
      ) as PersonAskedToCloseTrajectory; // cast-ok: checked by the test
      expect(close.trajectory.hex, _trajectory);
      expect(close.message.toString(), '3');
      expect(close.from.toString(), 'xflow:${ipad.id.hex}');
      expect(close.key.toString(), 'close:$_trajectory');
      expect(close.addressInExternalSystem, said.addressInExternalSystem);
      expect(close.containingAddress, said.containingAddress);
      expect(close.postEndpoint, said.postEndpoint);
    });

    test('makes a message something said to the agent in its thread', () {
      final said = translate(_message(first: true));
      expect(said.addressInExternalSystem.toString(), 'xflow:$_conversation');
      expect(said.postEndpoint!.platform, xflowPlatform);
      expect(said.from.toString(), 'xflow:${ipad.id.hex}');
      expect(
        said.forTheAgent,
        WhetherForTheAgent.everyMessageHereIsForTheAgent,
      );
    });

    test('gives the section on the first message and not after', () {
      final first = translate(_message(first: true)).node.text.text;
      final later = translate(_message(first: false)).node.text.text;
      expect(first, startsWith('Reading: Nineteen\n'));
      expect(first, contains('<section>\n$_sectionText\n</section>'));
      expect(first, contains('The reader wrote: Why cold?'));
      expect(later, isNot(contains('<section>')));
      expect(later, contains('<passage>bright cold</passage>'));
    });

    test('reads what it cannot parse as unreadable', () {
      final event = RelayedEvent(
        source: xflowSource,
        receivedAt: _clock,
        bytes: _bytes({'projection': 2}),
      );
      expect(
        const XflowDeliveryTranslator().translate(event).items.single,
        isA<Unreadable>(),
      );
    });
  });
}
