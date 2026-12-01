import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import 'local_ledger.dart';

/// The permanent ledger is independent of the disposable API cache. Writes
/// serialize, encrypt to a sibling file, flush, then atomically replace it.
/// A failed mutation/write never publishes its candidate state.
class LocalStore {
  LocalStore({required this.file, required this.key});
  final Future<File> Function() file;
  final Future<SecretKey> Function(bool exists) key;
  Future<void> _pending = Future.value();

  Future<T> transaction<T>(
    T Function(Map<String, dynamic>) action, {
    bool write = true,
    bool replaceUnreadable = false,
  }) {
    final next = _pending.then((_) async {
      final target = await file();
      final exists = await target.exists();
      SecretKey secret;
      Map<String, dynamic> state;
      try {
        secret = await key(exists);
        state = exists
            ? await LedgerCipher.open(
                await target.readAsString(),
                secret,
                context: 'apsara-device-v1',
              )
            : LocalLedger.empty();
        LocalLedger.validate(state);
      } catch (_) {
        if (!replaceUnreadable) rethrow;
        // Only an explicit, validated backup restore may recover a broken
        // file/key. Normal opens must never silently reset a ledger.
        secret = await key(false);
        state = LocalLedger.empty();
      }
      final result = action(state);
      if (write) {
        LocalLedger.validate(state);
        final encoded = await LedgerCipher.seal(
          state,
          secret,
          context: 'apsara-device-v1',
        );
        if (encoded.length > 25 * 1024 * 1024) {
          throw const FormatException('Ledger too large');
        }
        await target.parent.create(recursive: true);
        final temp = File('${target.path}.pending');
        await temp.writeAsString(encoded, flush: true);
        await temp.rename(target.path);
      }
      return result;
    });
    _pending = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<Map<String, dynamic>> snapshot() => transaction(
    (s) => jsonDecode(jsonEncode(s)) as Map<String, dynamic>,
    write: false,
  );

  Future<void> restore(Map<String, dynamic> imported) {
    final copy = jsonDecode(jsonEncode(imported)) as Map<String, dynamic>;
    LocalLedger.validate(copy);
    return transaction((state) {
      copy['profile'] = state['profile'];
      state
        ..clear()
        ..addAll(copy);
    }, replaceUnreadable: true);
  }

  Future<void> reset() => transaction((s) {
    s
      ..clear()
      ..addAll(LocalLedger.empty());
  });
}

class LedgerCipher {
  static final _aes = AesGcm.with256bits();
  static Future<String> seal(
    Map<String, dynamic> state,
    SecretKey key, {
    required String context,
  }) async {
    final box = await _aes.encrypt(
      utf8.encode(jsonEncode(state)),
      secretKey: key,
      aad: utf8.encode(context),
    );
    return jsonEncode({
      'version': 1,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  static Future<Map<String, dynamic>> open(
    String encoded,
    SecretKey key, {
    required String context,
  }) async {
    if (encoded.length > 25 * 1024 * 1024) {
      throw const FormatException('File too large');
    }
    final envelope = jsonDecode(encoded) as Map<String, dynamic>;
    if (envelope['version'] != 1) {
      throw const FormatException('Unsupported file');
    }
    final nonce = base64Decode(envelope['nonce'] as String);
    final mac = base64Decode(envelope['mac'] as String);
    if (nonce.length != 12 || mac.length != 16) {
      throw const FormatException('Invalid file');
    }
    final bytes = await _aes.decrypt(
      SecretBox(
        base64Decode(envelope['ciphertext'] as String),
        nonce: nonce,
        mac: Mac(mac),
      ),
      secretKey: key,
      aad: utf8.encode(context),
    );
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }
}

/// Portable backups use a separate passphrase-derived key; the device key
/// never leaves secure storage. KDF work runs away from the UI isolate.
class LocalBackup {
  static const iterations = 600000;
  static Future<SecretKey> _derive(String password, List<int> salt) => Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

  static Future<String> encode(Map<String, dynamic> state, String password) {
    if (password.length < 12) {
      throw const FormatException('Use at least 12 characters');
    }
    return Isolate.run(() async {
      LocalLedger.validate(state);
      final salt = SecretKeyData.random(length: 16).bytes;
      final payload = await LedgerCipher.seal(
        state,
        await _derive(password, salt),
        context: 'apsara-backup-v1',
      );
      final encoded = jsonEncode({
        'format': 'apsara-wallet-backup',
        'version': 1,
        'iterations': iterations,
        'salt': base64Encode(salt),
        'payload': payload,
      });
      if (encoded.length > 25 * 1024 * 1024) {
        throw const FormatException('Backup too large');
      }
      return encoded;
    });
  }

  static Future<Map<String, dynamic>> decode(String encoded, String password) =>
      Isolate.run(() async {
        if (encoded.length > 25 * 1024 * 1024) {
          throw const FormatException('File too large');
        }
        final b = jsonDecode(encoded) as Map<String, dynamic>;
        if (b['format'] != 'apsara-wallet-backup' ||
            b['version'] != 1 ||
            b['iterations'] != iterations) {
          throw const FormatException('Unsupported backup');
        }
        final salt = base64Decode(b['salt'] as String);
        if (salt.length != 16) throw const FormatException('Invalid salt');
        final state = await LedgerCipher.open(
          b['payload'] as String,
          await _derive(password, salt),
          context: 'apsara-backup-v1',
        );
        LocalLedger.validate(state);
        return state;
      });
}

final localStoreProvider = Provider<LocalStore>((ref) {
  const secure = FlutterSecureStorage();
  return LocalStore(
    file: () async => File(
      '${(await getApplicationSupportDirectory()).path}/device-ledger.v1.enc',
    ),
    key: (exists) async {
      var raw = await secure.read(key: 'device_ledger_key_v1');
      if (raw == null) {
        // Never silently overwrite an existing ledger whose key was lost.
        if (exists) {
          throw StateError('Device key missing. Restore an exported backup.');
        }
        raw = base64Encode(
          await (await AesGcm.with256bits().newSecretKey()).extractBytes(),
        );
        await secure.write(key: 'device_ledger_key_v1', value: raw);
      }
      return SecretKey(base64Decode(raw));
    },
  );
});
