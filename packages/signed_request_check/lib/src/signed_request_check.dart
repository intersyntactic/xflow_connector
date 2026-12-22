import 'dart:convert';
import 'dart:typed_data';

import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';

import 'enrolled_devices.dart';

/// Why a request was refused as not signed by an enrolled device.
enum SignedRequestRefusal {
  noDeviceKeyId('no device key id'),
  deviceNotEnrolled('a device that is not enrolled'),
  noTimestamp('no timestamp'),
  timestampFarFromNow('a timestamp too far from now'),
  signatureNotBase64('a signature that is not base64'),
  signatureNot64Bytes('a signature not 64 bytes'),
  badSignature('a bad signature');

  const SignedRequestRefusal(this.why);

  /// The refusal in words, for a log or a 401's body.
  final String why;
}

/// What a request's headers came to: signed by an enrolled key, so far, or
/// refused.
sealed class SignedHeadersCheck {}

/// What a whole request came to: signed by an enrolled device, or refused.
sealed class SignedRequestCheckResult {}

/// Headers naming an enrolled key, with a fresh timestamp and a signature
/// of the right form, which [checkBody] has still to verify.
final class HeadersFromEnrolledKey implements SignedHeadersCheck {
  HeadersFromEnrolledKey._(this._key, this._timestampSeconds, this._signature);

  final DevicePublicKey _key;
  final int _timestampSeconds;
  final Uint8List _signature;

  /// Whether the headers' signature is over this request, rebuilt from what
  /// actually arrived.
  SignedRequestCheckResult checkBody({
    required SignedMethod method,
    required SignedPath path,
    required Uint8List body,
  }) {
    final signed = RequestSigning.textToSign(
      method: method,
      path: path,
      timestampSeconds: _timestampSeconds,
      body: body,
    );
    return _key.signed(signed, _signature)
        ? SignedByDevice._(_key.id)
        : const SignedRequestRefused._(SignedRequestRefusal.badSignature);
  }
}

/// A request an enrolled device signed.
final class SignedByDevice implements SignedRequestCheckResult {
  const SignedByDevice._(this.device);

  final DeviceKeyId device;
}

/// A request refused, at its headers or its body.
final class SignedRequestRefused
    implements SignedHeadersCheck, SignedRequestCheckResult {
  const SignedRequestRefused._(this.refusal);

  final SignedRequestRefusal refusal;
}

/// The check that a request came from an enrolled device, as
/// [RequestSigning] describes: the relay's on each margin message, and xflow's
/// server's on each stream the iPad opens.
///
/// It runs in two steps so that a receiver can refuse at the headers before
/// reading a body; [check] runs both for a request already whole.
final class SignedRequestCheck {
  const SignedRequestCheck(this.devices);

  final EnrolledDevices devices;

  /// The headers [header] reads, by name, checked at [now].
  SignedHeadersCheck checkHeaders(
    String? Function(String name) header,
    DateTime now,
  ) {
    SignedRequestRefused refuse(SignedRequestRefusal r) =>
        SignedRequestRefused._(r);

    final id = DeviceKeyId.parse(header(RequestSigning.deviceHeader) ?? '');
    if (id == null) return refuse(SignedRequestRefusal.noDeviceKeyId);
    final key = devices[id];
    if (key == null) return refuse(SignedRequestRefusal.deviceNotEnrolled);
    final timestamp = int.tryParse(
      header(RequestSigning.timestampHeader) ?? '',
    );
    if (timestamp == null) return refuse(SignedRequestRefusal.noTimestamp);
    final skew = now.difference(
      DateTime.fromMillisecondsSinceEpoch(timestamp * 1000, isUtc: true),
    );
    if (skew.abs() > RequestSigning.maxClockSkew) {
      return refuse(SignedRequestRefusal.timestampFarFromNow);
    }
    final Uint8List signature;
    try {
      signature = base64.decode(header(RequestSigning.signatureHeader) ?? '');
    } on FormatException catch (_) {
      return refuse(SignedRequestRefusal.signatureNotBase64);
    }
    if (signature.length != 64) {
      return refuse(SignedRequestRefusal.signatureNot64Bytes);
    }
    return HeadersFromEnrolledKey._(key, timestamp, signature);
  }

  /// A whole request checked at [now]: its headers, then its signature over
  /// [method], [path] and [body] (no bytes for a GET).
  SignedRequestCheckResult check({
    required String? Function(String name) header,
    required SignedMethod method,
    required SignedPath path,
    required Uint8List body,
    required DateTime now,
  }) => switch (checkHeaders(header, now)) {
    final HeadersFromEnrolledKey headers => headers.checkBody(
      method: method,
      path: path,
      body: body,
    ),
    final SignedRequestRefused refused => refused,
  };
}
