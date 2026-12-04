import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// API Key 不进 SQLite，走 Android Keystore。
abstract class KeyStore {
  Future<String?> read();
  Future<void> write(String? value);
}

class SecureKeyStore implements KeyStore {
  static const _storageKey = 'ai_api_key';
  final FlutterSecureStorage _storage;

  SecureKeyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  @override
  Future<String?> read() async {
    try {
      final v = await _storage.read(key: _storageKey);
      final trimmed = v?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    } catch (_) {
      // 部分机型 Keystore 异常时按未配置处理，不影响本地记账。
      return null;
    }
  }

  @override
  Future<void> write(String? value) async {
    try {
      final v = value?.trim();
      if (v == null || v.isEmpty) {
        await _storage.delete(key: _storageKey);
      } else {
        await _storage.write(key: _storageKey, value: v);
      }
    } catch (_) {
      // 写入失败由设置页提示，不抛出到业务层。
    }
  }
}

/// 测试用。
class MemoryKeyStore implements KeyStore {
  String? value;
  MemoryKeyStore([this.value]);

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? v) async => value = v;
}
