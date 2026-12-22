import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_relay/is_relay.dart';
import 'package:is_relayed_event_vocabulary/is_relayed_event_vocabulary.dart'
    show RelayedEventSource;
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';

import 'enrolled_devices.dart';
import 'xflow_question_translator.dart';

/// xflow, as its relay's deliveries are recorded: `xflow-event`.
final xflowSource = RelayedEventSource.parse('xflow')!;

/// The one path the relay takes questions at.
final xflowRelayPath = RelayPath.parse('/xflow/deliveries')!;

/// What a question's headers vouched for: the enrolled key that signed it,
/// when, and the signature still to check against the body.
final class XflowSignedHeaders {
  const XflowSignedHeaders._(this.key, this.timestampSeconds, this.signature);

  final DevicePublicKey key;
  final int timestampSeconds;
  final Uint8List signature;
}

/// The check of a question from xflow's iPad: signed by an enrolled
/// device's key, within [RequestSigning.maxClockSkew] of now, and a
/// question this vocabulary reads.
///
/// It records a projection, never the body: the question, and the id of the
/// key the check verified, which the translator names the author by. The
/// translator sees only what is recorded, so it can't read headers.
final class XflowDeliveryCheck
    implements ChecksAndProjectsDeliveries<XflowSignedHeaders> {
  const XflowDeliveryCheck(this.devices);

  final EnrolledDevices devices;

  @override
  RelayedEventSource get source => xflowSource;

  @override
  HeaderCheck<XflowSignedHeaders> checkHeaders(
    DeliveryHeaders headers,
    DateTime now,
  ) {
    HeadersRefused<XflowSignedHeaders> refuse(String why) =>
        HeadersRefused(RefusalStatus.unauthorized, why);

    final id = DeviceKeyId.parse(headers[RequestSigning.deviceHeader] ?? '');
    if (id == null) return refuse('no device key id');
    final key = devices[id];
    if (key == null) return refuse('a device that is not enrolled');
    final timestamp = int.tryParse(
      headers[RequestSigning.timestampHeader] ?? '',
    );
    if (timestamp == null) return refuse('no timestamp');
    final skew = now.difference(
      DateTime.fromMillisecondsSinceEpoch(timestamp * 1000, isUtc: true),
    );
    if (skew.abs() > RequestSigning.maxClockSkew) {
      return refuse('a timestamp too far from now');
    }
    final Uint8List signature;
    try {
      signature = base64.decode(headers[RequestSigning.signatureHeader] ?? '');
    } on FormatException catch (_) {
      return refuse('a signature that is not base64');
    }
    if (signature.length != 64) return refuse('a signature not 64 bytes');
    return HeadersVouch(XflowSignedHeaders._(key, timestamp, signature));
  }

  @override
  ProjectedVerdict checkBody(XflowSignedHeaders vouched, Uint8List body) {
    final signed = RequestSigning.textToSign(
      method: SignedMethod.post,
      path: SignedPath.parse(xflowRelayPath.value)!, // the same form, checked
      timestampSeconds: vouched.timestampSeconds,
      body: body,
    );
    if (!vouched.key.signed(signed, vouched.signature)) {
      return const Refuse(RefusalStatus.unauthorized, 'a bad signature');
    }
    final XflowQuestion question;
    try {
      question = XflowQuestion.fromJson(JsonObject.decode(utf8.decode(body)));
    } on JsonFieldException catch (_) {
      return const Refuse(RefusalStatus.badRequest, 'not a question');
    } on FormatException catch (_) {
      return const Refuse(RefusalStatus.badRequest, 'not a JSON object');
    }
    return RecordProjection(
      XflowProjection(device: vouched.key.id, question: question).toJson(),
      response: JsonObject.of({'question': question.question.value}),
    );
  }
}
