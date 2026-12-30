import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Platform abstraction for storing sensitive credentials (such as saved DB
/// passwords) outside plaintext `SharedPreferences`.
abstract class SecretStore {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);

  static SecretStore create() {
    if (!kIsWeb && Platform.isAndroid) {
      return MethodChannelSecretStore();
    }
    return InMemorySecretStore();
  }
}

/// Android implementation backed by Android Keystore AES-256-GCM encryption
/// via `SecureCredentialStore.kt`.
class MethodChannelSecretStore implements SecretStore {
  static const MethodChannel _channel =
      MethodChannel('com.openpsg/secure_storage');

  @override
  Future<void> write(String key, String value) async {
    if (value.isEmpty) {
      await delete(key);
      return;
    }
    await _channel.invokeMethod<void>('write', {
      'key': key,
      'value': value,
    });
  }

  @override
  Future<String?> read(String key) async {
    return _channel.invokeMethod<String>('read', {'key': key});
  }

  @override
  Future<void> delete(String key) async {
    await _channel.invokeMethod<void>('delete', {'key': key});
  }
}

/// Ephemeral in-memory secret store used on desktop fallbacks and unit tests.
class InMemorySecretStore implements SecretStore {
  final Map<String, String> _values = {};

  @override
  Future<void> write(String key, String value) async {
    if (value.isEmpty) {
      _values.remove(key);
      return;
    }
    _values[key] = value;
  }

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}
