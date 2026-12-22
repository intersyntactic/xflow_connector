import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_relay/is_relay.dart';
import 'package:is_relayed_event_vocabulary/is_relayed_event_vocabulary.dart'
    show RelayedEventSource;
import 'package:is_xflow_signed_request_check/is_xflow_signed_request_check.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';

import 'xflow_question_translator.dart';

/// xflow, as its relay's deliveries are recorded: `xflow-event`.
final xflowSource = RelayedEventSource.parse('xflow')!;

/// The one path the relay takes questions at.
final xflowRelayPath = RelayPath.parse('/xflow/deliveries')!;

/// The check of a question from xflow's iPad: signed by an enrolled
/// device's key, within [RequestSigning.maxClockSkew] of now, and a
/// question this vocabulary reads.
///
/// It records a projection, never the body: the question, and the id of the
/// key the check verified, which the translator names the author by. The
/// translator sees only what is recorded, so it can't read headers.
final class XflowDeliveryCheck
    implements ChecksAndProjectsDeliveries<HeadersFromEnrolledKey> {
  const XflowDeliveryCheck(this.devices);

  final EnrolledDevices devices;

  @override
  RelayedEventSource get source => xflowSource;

  @override
  HeaderCheck<HeadersFromEnrolledKey> checkHeaders(
    DeliveryHeaders headers,
    DateTime now,
  ) =>
      switch (SignedRequestCheck(devices)
          .checkHeaders((name) => headers[name], now)) {
        final HeadersFromEnrolledKey vouched => HeadersVouch(vouched),
        SignedRequestRefused(:final refusal) => HeadersRefused(
          RefusalStatus.unauthorized,
          refusal.why,
        ),
      };

  @override
  ProjectedVerdict checkBody(HeadersFromEnrolledKey vouched, Uint8List body) {
    final DeviceKeyId device;
    switch (vouched.checkBody(
      method: SignedMethod.post,
      path: _signedPath,
      body: body,
    )) {
      case SignedByDevice(device: final d):
        device = d;
      case SignedRequestRefused(:final refusal):
        return Refuse(RefusalStatus.unauthorized, refusal.why);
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
      XflowProjection(device: device, question: question).toJson(),
      response: JsonObject.of({'question': question.question.value}),
    );
  }

  static final _signedPath = SignedPath.parse(
    xflowRelayPath.value,
  )!; // the same form, checked
}
