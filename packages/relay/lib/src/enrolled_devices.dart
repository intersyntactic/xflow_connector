import 'dart:convert';
import 'dart:typed_data';

import 'package:checked_json/checked_json.dart';
import 'package:is_xflow_vocabulary/is_xflow_vocabulary.dart';
import 'package:pointycastle/export.dart';

/// A device's P-256 public key, which checks the signatures it makes.
final class DevicePublicKey {
  DevicePublicKey._(this.id, this._key);

  static final _curve = ECDomainParameters('secp256r1');

  /// The key [x963] spells (65 bytes: 0x04, x, y); null when it isn't a
  /// point on P-256.
  static DevicePublicKey? fromX963(Uint8List x963) {
    if (x963.length != 65 || x963[0] != 0x04) return null;
    final x = _unsigned(x963.sublist(1, 33));
    final y = _unsigned(x963.sublist(33));
    if (x >= _p || y >= _p) return null;
    // On the curve: y² = x³ − 3x + b (mod p). pointycastle doesn't check.
    final onCurve = (y * y - (x * x * x - BigInt.from(3) * x + _b)) % _p;
    if (onCurve != BigInt.zero) return null;
    return DevicePublicKey._(
      DeviceKeyId.of(x963),
      ECPublicKey(_curve.curve.createPoint(x, y), _curve),
    );
  }

  static final _p = BigInt.parse(
    'ffffffff00000001000000000000000000000000ffffffffffffffffffffffff',
    radix: 16,
  );
  static final _b = BigInt.parse(
    '5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b',
    radix: 16,
  );

  final DeviceKeyId id;
  final ECPublicKey _key;

  /// Whether [signature], r then s as 32 bytes each, is this key's ECDSA
  /// signature over the SHA-256 of [message].
  bool signed(Uint8List message, Uint8List signature) {
    if (signature.length != 64) return false;
    final r = _unsigned(signature.sublist(0, 32));
    final s = _unsigned(signature.sublist(32));
    if (r == BigInt.zero || s == BigInt.zero) return false;
    final verifier = ECDSASigner(SHA256Digest())
      ..init(false, PublicKeyParameter<ECPublicKey>(_key));
    return verifier.verifySignature(message, ECSignature(r, s));
  }

  static BigInt _unsigned(Uint8List bytes) =>
      bytes.fold(BigInt.zero, (n, b) => (n << 8) | BigInt.from(b));
}

/// The devices whose signatures the relay takes, by their key ids.
final class EnrolledDevices {
  EnrolledDevices._(this._byId);

  /// The devices [json] lists, `{"devices": ["<base64 of X9.63 key>", …]}`;
  /// a refusal names the first key that isn't a P-256 point.
  factory EnrolledDevices.fromJson(JsonObject json) => json.strictly((r) {
    final keys = r.strings('devices');
    final byId = <DeviceKeyId, DevicePublicKey>{};
    for (final (i, text) in keys.indexed) {
      final Uint8List bytes;
      try {
        bytes = base64.decode(text);
      } on FormatException catch (_) {
        throw JsonFieldException.at(
          r.path.named('devices').element(i),
          const WantedPhrase('base64'),
        );
      }
      final key =
          DevicePublicKey.fromX963(bytes) ??
          (throw JsonFieldException.at(
            r.path.named('devices').element(i),
            const WantedPhrase('a P-256 public key in X9.63 form'),
          ));
      byId[key.id] = key;
    }
    return EnrolledDevices._(byId);
  });

  final Map<DeviceKeyId, DevicePublicKey> _byId;

  /// The enrolled key [id] names; null when none is.
  DevicePublicKey? operator [](DeviceKeyId id) => _byId[id];
}
