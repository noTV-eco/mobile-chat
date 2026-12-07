import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class E2eeKeyStore {
  Future<String?> readKey(String chatKey);
  Future<void> writeKey(String chatKey, String passphrase);
  Future<void> deleteKey(String chatKey);
}

class SecureE2eeKeyStore implements E2eeKeyStore {
  SecureE2eeKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  String _storageKey(String chatKey) => 'noemt_chat_e2ee_$chatKey';

  @override
  Future<String?> readKey(String chatKey) =>
      _storage.read(key: _storageKey(chatKey));

  @override
  Future<void> writeKey(String chatKey, String passphrase) =>
      _storage.write(key: _storageKey(chatKey), value: passphrase);

  @override
  Future<void> deleteKey(String chatKey) =>
      _storage.delete(key: _storageKey(chatKey));
}

class MemoryE2eeKeyStore implements E2eeKeyStore {
  final Map<String, String> _keys = {};

  @override
  Future<String?> readKey(String chatKey) async => _keys[chatKey];

  @override
  Future<void> writeKey(String chatKey, String passphrase) async =>
      _keys[chatKey] = passphrase;

  @override
  Future<void> deleteKey(String chatKey) async => _keys.remove(chatKey);
}

/// Optional per-chat AES-256-GCM end-to-end encryption compatible with
/// `chat` web's `🔒 [noemt-e2ee:v1:...]` envelope format.
class ChatE2eeService {
  ChatE2eeService({E2eeKeyStore? store})
    : _store = store ?? SecureE2eeKeyStore();

  static const String prefix = '🔒 [noemt-e2ee:v1:';
  static const String suffix = ']';
  static const int _saltLen = 16;
  static const int _ivLen = 12;
  static const int _macLen = 16;
  static const int _pbkdf2Iterations = 100000;

  final E2eeKeyStore _store;
  final AesGcm _aesGcm = AesGcm.with256bits();
  final Pbkdf2 _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _pbkdf2Iterations,
    bits: 256,
  );
  final Random _rng = Random.secure();

  final Map<String, String> _unlockedKeys = {};

  static bool isEncryptedText(String text) {
    final trimmed = text.trim();
    return trimmed.startsWith(prefix) && trimmed.endsWith(suffix);
  }

  bool isUnlocked(String chatKey) => (_unlockedKeys[chatKey] ?? '').isNotEmpty;

  String? activePassphrase(String chatKey) => _unlockedKeys[chatKey];

  Future<bool> loadChatKey(String chatKey) async {
    if (isUnlocked(chatKey)) return true;
    final stored = await _store.readKey(chatKey);
    if (stored != null && stored.isNotEmpty) {
      _unlockedKeys[chatKey] = stored;
      return true;
    }
    return false;
  }

  Future<void> unlockChat(
    String chatKey,
    String passphrase, {
    bool persist = true,
  }) async {
    final clean = passphrase.trim();
    if (clean.isEmpty) return;
    _unlockedKeys[chatKey] = clean;
    if (persist) await _store.writeKey(chatKey, clean);
  }

  /// Temporarily locks the chat in memory without deleting the saved passphrase.
  void lockChatInMemory(String chatKey) {
    _unlockedKeys.remove(chatKey);
  }

  /// Disables E2EE and deletes the persisted passphrase for [chatKey].
  Future<void> clearChatKey(String chatKey) async {
    _unlockedKeys.remove(chatKey);
    await _store.deleteKey(chatKey);
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) {
    return _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  Uint8List _randomBytes(int length) {
    final out = Uint8List(length);
    for (var i = 0; i < length; i++) {
      out[i] = _rng.nextInt(256);
    }
    return out;
  }

  /// Encrypts [plaintext] into `🔒 [noemt-e2ee:v1:<saltB64>:<ivB64>:<cipher+tagB64>]`.
  Future<String> encrypt(String plaintext, String passphrase) async {
    final salt = _randomBytes(_saltLen);
    final iv = _randomBytes(_ivLen);
    final key = await _deriveKey(passphrase, salt);
    final box = await _aesGcm.encrypt(
      utf8.encode(plaintext),
      secretKey: key,
      nonce: iv,
    );
    final combined = Uint8List(box.cipherText.length + box.mac.bytes.length)
      ..setAll(0, box.cipherText)
      ..setAll(box.cipherText.length, box.mac.bytes);
    return '$prefix${base64Encode(salt)}:${base64Encode(iv)}:${base64Encode(combined)}$suffix';
  }

  /// Decrypts `🔒 [noemt-e2ee:v1:...]` envelopes.
  /// Supports colon-delimited `salt:iv:ct+tag`, packed single-base64 `salt(16)||iv(12)||ct||tag(16)`,
  /// and base64-encoded JSON `{s/salt, iv/nonce, ct/data}` formats for web compatibility.
  Future<String?> decrypt(String envelope, String passphrase) async {
    final trimmed = envelope.trim();
    if (!isEncryptedText(trimmed) || passphrase.isEmpty) return null;
    final payload = trimmed
        .substring(prefix.length, trimmed.length - suffix.length)
        .trim();
    if (payload.isEmpty) return null;

    try {
      Uint8List salt;
      Uint8List iv;
      Uint8List cipherAndTag;

      if (payload.contains(':')) {
        final parts = payload.split(':');
        if (parts.length != 3) return null;
        salt = Uint8List.fromList(base64Decode(_padBase64(parts[0])));
        iv = Uint8List.fromList(base64Decode(_padBase64(parts[1])));
        cipherAndTag = Uint8List.fromList(base64Decode(_padBase64(parts[2])));
      } else {
        final rawBytes = Uint8List.fromList(base64Decode(_padBase64(payload)));
        // Check if JSON envelope inside base64
        if (rawBytes.isNotEmpty && rawBytes.first == 0x7B) {
          final obj = jsonDecode(utf8.decode(rawBytes)) as Map<String, dynamic>;
          final sB64 = (obj['s'] ?? obj['salt'] ?? '').toString();
          final ivB64 = (obj['iv'] ?? obj['nonce'] ?? '').toString();
          final ctB64 = (obj['ct'] ?? obj['c'] ?? obj['data'] ?? '').toString();
          salt = Uint8List.fromList(base64Decode(_padBase64(sB64)));
          iv = Uint8List.fromList(base64Decode(_padBase64(ivB64)));
          cipherAndTag = Uint8List.fromList(base64Decode(_padBase64(ctB64)));
        } else {
          if (rawBytes.length <= _saltLen + _ivLen + _macLen) return null;
          salt = rawBytes.sublist(0, _saltLen);
          iv = rawBytes.sublist(_saltLen, _saltLen + _ivLen);
          cipherAndTag = rawBytes.sublist(_saltLen + _ivLen);
        }
      }

      if (cipherAndTag.length < _macLen) return null;
      final split = cipherAndTag.length - _macLen;
      final cipherText = cipherAndTag.sublist(0, split);
      final mac = Mac(cipherAndTag.sublist(split));
      final key = await _deriveKey(passphrase, salt);
      final clear = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: iv, mac: mac),
        secretKey: key,
      );
      return utf8.decode(clear);
    } catch (_) {
      return null;
    }
  }

  String _padBase64(String input) {
    final normalized = input.replaceAll('-', '+').replaceAll('_', '/');
    final mod = normalized.length % 4;
    if (mod == 0) return normalized;
    return normalized.padRight(normalized.length + (4 - mod), '=');
  }
}
