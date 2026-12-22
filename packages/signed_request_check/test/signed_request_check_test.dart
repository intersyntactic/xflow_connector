import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_xflow_signed_request_check/is_xflow_signed_request_check.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:pointycastle/export.dart';
import 'package:test/test.dart';

// Made by CryptoKit on macOS (P256.Signing), as the iPad signs: the public
// key's x963Representation and the signature's rawRepresentation, over
// textToSign(POST, /xflow/deliveries, 1766380000, '{"hello":"xflow"}').
const _cryptoKitKey =
    'BHn1ABjjOHUuMwO/D7tDZcQr+Wg/uAKWbJvecTBbBjTDfJRyEUzw4P/y6IKo3PUsAwbXfsaZF76MW3GnMK6Vtjw=';
const _cryptoKitSignature =
    '5FBqPUJo919zul3GW5uezqwfT5xbs3UlKCr8+EFQD3Hk9x1IGfQlamRqPNx1hb2ddVWsgowZ52L6lQ5dEXiqaw==';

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

SignedPath _path(String p) => SignedPath.parse(p)!;
final _deliveries = _path('/xflow/deliveries');
final _streamA = _path('/xflow/conversations/a/events');
final _streamB = _path('/xflow/conversations/b/events');

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

/// The headers [device] sends for a request, signed at [at].
String? Function(String) _signed(
  _TestDevice device, {
  required SignedMethod method,
  required SignedPath path,
  required Uint8List body,
  int at = _now,
}) {
  final text = RequestSigning.textToSign(
    method: method,
    path: path,
    timestampSeconds: at,
    body: body,
  );
  final headers = {
    RequestSigning.deviceHeader: device.id.hex,
    RequestSigning.timestampHeader: '$at',
    RequestSigning.signatureHeader: base64.encode(device.sign(text)),
  };
  return (name) => headers[name];
}

EnrolledDevices _enrol(List<String> keys) =>
    EnrolledDevices.fromJson(JsonObject.parse({'devices': keys})!);

void main() {
  final ipad = _TestDevice(1);
  final stranger = _TestDevice(2);
  final check = SignedRequestCheck(_enrol([ipad.base64Key]));
  final body = _utf8('{"hello":"xflow"}');

  SignedRequestRefusal? refusal(SignedRequestCheckResult r) => switch (r) {
    SignedByDevice() => null,
    SignedRequestRefused(:final refusal) => refusal,
  };

  group('a CryptoKit signature', () {
    final key = DevicePublicKey.fromX963(base64.decode(_cryptoKitKey))!;
    final text = RequestSigning.textToSign(
      method: SignedMethod.post,
      path: SignedPath.parse('/xflow/deliveries')!,
      timestampSeconds: _now,
      body: Uint8List.fromList(utf8.encode('{"hello":"xflow"}')),
    );

    test('checks out', () {
      expect(key.signed(text, base64.decode(_cryptoKitSignature)), isTrue);
    });

    test('fails once one byte of what it signed changes', () {
      final changed = Uint8List.fromList(text)..[text.length - 1] ^= 1;
      expect(key.signed(changed, base64.decode(_cryptoKitSignature)), isFalse);
    });
  });

  test('a key that is not on P-256 is refused at enrolment', () {
    final offCurve = Uint8List.fromList(ipad.x963)..[64] ^= 1;
    expect(
      () => _enrol([base64.encode(offCurve)]),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test("an enrolled device's request is signed by that device", () {
    final result = check.check(
      header: _signed(
        ipad,
        method: SignedMethod.post,
        path: _deliveries,
        body: body,
      ),
      method: SignedMethod.post,
      path: _deliveries,
      body: body,
      now: _clock,
    );
    expect(
      result,
      isA<SignedByDevice>().having((s) => s.device, 'device', ipad.id),
    );
  });

  test('a GET with no body checks against no bytes', () {
    final none = Uint8List(0);
    final result = check.check(
      header: _signed(
        ipad,
        method: SignedMethod.get,
        path: _streamA,
        body: none,
      ),
      method: SignedMethod.get,
      path: _streamA,
      body: none,
      now: _clock,
    );
    expect(result, isA<SignedByDevice>());
  });

  test("a signature for one conversation's stream can't open another's", () {
    final none = Uint8List(0);
    final result = check.check(
      header: _signed(
        ipad,
        method: SignedMethod.get,
        path: _streamA,
        body: none,
      ),
      method: SignedMethod.get,
      path: _streamB,
      body: none,
      now: _clock,
    );
    expect(refusal(result), SignedRequestRefusal.badSignature);
  });

  test('a signature for a GET does not pass as a POST', () {
    final result = check.check(
      header: _signed(
        ipad,
        method: SignedMethod.get,
        path: _deliveries,
        body: body,
      ),
      method: SignedMethod.post,
      path: _deliveries,
      body: body,
      now: _clock,
    );
    expect(refusal(result), SignedRequestRefusal.badSignature);
  });

  test('a body other than the one signed is refused', () {
    final result = check.check(
      header: _signed(
        ipad,
        method: SignedMethod.post,
        path: _deliveries,
        body: body,
      ),
      method: SignedMethod.post,
      path: _deliveries,
      body: _utf8('{"hello":"other"}'),
      now: _clock,
    );
    expect(refusal(result), SignedRequestRefusal.badSignature);
  });

  group('the headers are refused', () {
    SignedRequestRefusal? headers(Map<String, String> h) =>
        switch (check.checkHeaders((name) => h[name], _clock)) {
          HeadersFromEnrolledKey() => null,
          SignedRequestRefused(:final refusal) => refusal,
        };

    Map<String, String> good({int at = _now}) {
      final text = RequestSigning.textToSign(
        method: SignedMethod.post,
        path: _deliveries,
        timestampSeconds: at,
        body: body,
      );
      return {
        RequestSigning.deviceHeader: ipad.id.hex,
        RequestSigning.timestampHeader: '$at',
        RequestSigning.signatureHeader: base64.encode(ipad.sign(text)),
      };
    }

    test('with no device key id', () {
      expect(
        headers(good()..remove(RequestSigning.deviceHeader)),
        SignedRequestRefusal.noDeviceKeyId,
      );
    });

    test('from a device that is not enrolled', () {
      expect(
        headers(good()..[RequestSigning.deviceHeader] = stranger.id.hex),
        SignedRequestRefusal.deviceNotEnrolled,
      );
    });

    test('with no timestamp', () {
      expect(
        headers(good()..remove(RequestSigning.timestampHeader)),
        SignedRequestRefusal.noTimestamp,
      );
    });

    test('signed more than five minutes before now, or after', () {
      expect(
        headers(good(at: _now - 301)),
        SignedRequestRefusal.timestampFarFromNow,
      );
      expect(
        headers(good(at: _now + 301)),
        SignedRequestRefusal.timestampFarFromNow,
      );
      expect(headers(good(at: _now - 300)), isNull);
    });

    test('with a signature that is not base64', () {
      expect(
        headers(good()..[RequestSigning.signatureHeader] = 'not base64!'),
        SignedRequestRefusal.signatureNotBase64,
      );
    });

    test('with a signature that is not 64 bytes', () {
      expect(
        headers(
          good()
            ..[RequestSigning.signatureHeader] = base64.encode(
              List.filled(63, 1),
            ),
        ),
        SignedRequestRefusal.signatureNot64Bytes,
      );
    });
  });
}
