import 'dart:convert';
import 'dart:typed_data';

import 'package:is_content_id/is_content_id.dart';

/// How the iPad proves a request is its own, to the relay and to xflow's
/// server alike.
///
/// The iPad holds a P-256 key in its Secure Enclave, and the box knows only
/// its public half, so nothing on the box can sign. Each request carries:
/// - [deviceHeader]: the [DeviceKeyId] of the key that signed it;
/// - [timestampHeader]: when it was signed, in whole seconds since the Unix
///   epoch, refused when more than [maxClockSkew] from the box's clock;
/// - [signatureHeader]: the ECDSA P-256 SHA-256 signature of
///   [textToSign], as the 64 bytes of r then s, in standard base64.
abstract final class RequestSigning {
  static const deviceHeader = 'X-Xflow-Device';
  static const timestampHeader = 'X-Xflow-Timestamp';
  static const signatureHeader = 'X-Xflow-Signature';

  static const maxClockSkew = Duration(minutes: 5);

  /// The bytes signed for a request: a version line, the method, the path,
  /// the timestamp and the sha256 of the body (of no bytes for a GET), each
  /// on its own line. The path is signed so that a signature for one
  /// conversation's stream can't open another's.
  static Uint8List textToSign({
    required SignedMethod method,
    required SignedPath path,
    required int timestampSeconds,
    required Uint8List body,
  }) => Uint8List.fromList(
    utf8.encode(
      'xflow-request-1\n'
      '${method.wireName}\n'
      '${path.value}\n'
      '$timestampSeconds\n'
      '${ObjectId.of(body).hex}',
    ),
  );
}

/// The methods a signed request may use.
enum SignedMethod {
  get('GET'),
  post('POST');

  const SignedMethod(this.wireName);

  /// The method as HTTP writes it.
  final String wireName;
}

/// A request's path as signed: starts with `/`, then printable ASCII with
/// no space, `?` or `#`.
final class SignedPath {
  const SignedPath._(this.value);

  /// [s] as a path; null unless it is one.
  static SignedPath? parse(String s) =>
      _form.hasMatch(s) ? SignedPath._(s) : null;

  static final _form = RegExp(r'^/[!-"$-/0-9:-=@-~]*$');

  final String value;

  @override
  String toString() => value;
}

/// A device's key, named by the sha256 of its public key in X9.63 form
/// (65 bytes: 0x04, x, y), as CryptoKit's `x963Representation` gives it.
final class DeviceKeyId extends Sha256Name {
  DeviceKeyId._(super.digest);

  /// The id of the public key [x963].
  factory DeviceKeyId.of(Uint8List x963) => DeviceKeyId._(sha256(x963));

  /// [s] as a device key id; null unless it is a sha256 in lower-case hex.
  static DeviceKeyId? parse(String s) => switch (Sha256Name.digestOfHex(s)) {
    final d? => DeviceKeyId._(d),
    null => null,
  };
}
