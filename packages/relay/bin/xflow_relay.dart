/// Runs xflow's relay: checks the device signature on each delivery, records it
/// in the logbook, and only then responds to the iPad.
///
/// Run behind a TLS proxy, which must time out header reads (dart:io doesn't)
/// and must log neither headers nor bodies.
///
///   XFLOW_DEVICES=/path       a JSON file of enrolled device keys,
///                             {"devices": ["<base64 X9.63 P-256 key>", …]};
///                             public keys, never a secret
///   LOGBOOK_SOCKET=/path      the logbook writer's socket, an absolute path;
///                             its sender table must let this user send
///                             `xflow-event`
///   PORT=8094                 optional; 8094 when unset
///   HOST=127.0.0.1            optional; loopback, for a proxy on this machine
///
/// The iPad posts to `https://<host>/xflow/deliveries`.
library;

import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:is_relay/is_relay.dart';
import 'package:is_xflow_relay/is_xflow_relay.dart';
import 'package:is_xflow_signed_request_check/is_xflow_signed_request_check.dart';

Future<void> main() async {
  final env = Platform.environment;
  void abort(String why) {
    stderr.writeln('abort: $why');
    exit(78);
  }

  final devicesPath = env['XFLOW_DEVICES'] ?? '';
  if (devicesPath.isEmpty) return abort('XFLOW_DEVICES is not set');
  final EnrolledDevices devices;
  try {
    devices = EnrolledDevices.fromJson(
      JsonObject.decode(await File(devicesPath).readAsString()),
    );
  } on FileSystemException catch (e) {
    return abort('XFLOW_DEVICES: ${e.message}');
  } on FormatException catch (e) {
    return abort('XFLOW_DEVICES: ${e.message}');
  }
  final logbook = LogbookSocket.parse(env['LOGBOOK_SOCKET'] ?? '');
  if (logbook == null) return abort('LOGBOOK_SOCKET is not an absolute path');
  final rawPort = env['PORT'] ?? '';
  final port = rawPort.isEmpty ? 8094 : int.tryParse(rawPort);
  if (port == null || port < 1 || port > 65535) {
    return abort('PORT "$rawPort" is not a port number');
  }
  final rawHost = env['HOST'] ?? '';
  final address = InternetAddress.tryParse(
    rawHost.isEmpty ? '127.0.0.1' : rawHost,
  );
  if (address == null) return abort('HOST "$rawHost" is not an IP address');

  final relay = RelayServer.projecting(
    check: XflowDeliveryCheck(devices),
    translator: const XflowDeliveryTranslator(),
    logbook: logbook,
    path: xflowRelayPath,
    budget: const Duration(seconds: 20),
    rate: WriteRateBound(perMinute: 60, burst: 10),
  );
  final server = await HttpServer.bind(address, port);
  stdout.writeln('xflow relay on ${address.address}:${server.port}');
  if (!address.isLoopback) {
    stderr.writeln(
      'warning: serving plain HTTP on ${address.address}, not loopback',
    );
  }
  await relay.serve(server);
}
